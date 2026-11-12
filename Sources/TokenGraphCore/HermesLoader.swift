import Foundation
import CryptoKit

// Hermes armazena contadores acumulados, sem horarios de consumo por chamada.
enum HermesLoader {
    /// 1: grava a origem da sessao (`session_source`; oneshot = Hermes sem a pessoa na tela).
    static let readerVersion = 1

    /// Contexto tecnico da sessao levado a cada evento (sem titulo nem prompt).
    static let sessionContextColumns = [
        "cwd", "git_branch", "end_reason", "message_count", "tool_call_count", "parent_session_id",
        "profile_name", "transport_profile"
    ]

    static func load(
        database: URL = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".hermes/state.db"),
        historicalEvents: [TokenEvent] = []
    ) throws -> (events: [TokenEvent], detail: String) {
        guard FileManager.default.fileExists(atPath: database.path) else { return ([], "Banco Hermes ausente.") }
        // No proprio banco, numa transacao de leitura; copia integral so como reserva.
        let (sessions, modelRows) = try SQLite.withSnapshot(of: database, onlyWAL: true) { snapshot in
            (try readSessions(snapshot), try readModelRows(snapshot))
        }
        return try reconcile(sessions, modelRows: modelRows, source: database, historicalEvents: historicalEvents)
    }

    private static func readSessions(_ snapshot: SQLite.ReadSession) throws -> [[String: String]] {
        let columns = try DatabaseUsage.columns(snapshot, table: "sessions")
        guard columns.isSuperset(of: ["id", "started_at", "input_tokens", "output_tokens"]) else {
            throw LoaderError.message("Hermes: schema de sessions nao suportado.")
        }
        let names = [
            "id", "model", "started_at", "ended_at", "input_tokens", "output_tokens", "cache_read_tokens",
            "cache_write_tokens", "reasoning_tokens", "cost", "currency", "api_call_count",
            "estimated_cost_usd", "actual_cost_usd", "cost_status", "cost_source", "pricing_version",
            "billing_provider", "billing_base_url", "billing_mode", "source"
        ] + sessionContextColumns
        let selection = names.map { columns.contains($0) ? $0 : "NULL AS \($0)" }.joined(separator: ",")
        return try SQLite.query(snapshot, sql: "SELECT \(selection) FROM sessions")
    }

    private static func readModelRows(_ snapshot: SQLite.ReadSession) throws -> [String: [[String: String]]] {
        let modelColumns = try DatabaseUsage.columns(snapshot, table: "session_model_usage")
        var modelRows: [String: [[String: String]]] = [:]
        if !modelColumns.isEmpty {
            guard modelColumns.isSuperset(of: ["session_id", "model", "input_tokens", "output_tokens"]) else {
                throw LoaderError.message("Hermes: schema de session_model_usage nao suportado.")
            }
            let fields = [
                "session_id", "model", "task", "input_tokens", "output_tokens", "cache_read_tokens",
                "cache_write_tokens", "reasoning_tokens", "cost", "currency", "billing_provider",
                "billing_base_url", "billing_mode", "estimated_cost_usd", "actual_cost_usd", "cost_status",
                "cost_source", "api_call_count", "first_seen", "last_seen", "pricing_version"
            ]
            let select = fields.map { modelColumns.contains($0) ? $0 : "NULL AS \($0)" }.joined(separator: ",")
            for row in try SQLite.query(snapshot, sql: "SELECT \(select) FROM session_model_usage") {
                modelRows[row["session_id"] ?? "", default: []].append(row)
            }
        }
        return modelRows
    }

    private static func reconcile(
        _ sessions: [[String: String]], modelRows: [String: [[String: String]]], source: URL,
        historicalEvents: [TokenEvent]
    ) throws -> (events: [TokenEvent], detail: String) {
        var events: [TokenEvent] = []
        var open = 0
        var undated = 0
        var excess = 0
        let sessionIDs = Set(sessions.compactMap { $0["id"] })
        let orphaned = modelRows.keys.filter { !sessionIDs.contains($0) }.count
        guard orphaned == 0 else {
            throw LoaderError.message("Hermes: agregados sem sessao correspondente; importacao incompleta.")
        }
        // O historico traz todas as ferramentas: filtra-lo inteiro a cada sessao era sessoes x eventos.
        // Particao uma vez por sessao; o filtro fino continua em `sessionEvents`.
        let historyBySession = Dictionary(
            grouping: historicalEvents.filter { $0.tool == .hermes }, by: { $0.metadata?.sessionID ?? "" })
        for session in sessions {
            let ended = DatabaseUsage.date(session["ended_at"])
            let started = DatabaseUsage.date(session["started_at"])
            if ended == nil { open += 1 }
            guard let date = ended ?? started else { undated += 1; continue }
            let loaded = try sessionEvents(
                session, date: date, modelRows: modelRows, source: source,
                historicalEvents: historyBySession[session["id"] ?? ""] ?? [])
            events.append(contentsOf: loaded.events)
            excess += loaded.excess
        }
        let detail =
            "Totais por sessao, atribuidos ao encerramento; horarios de chamadas indisponiveis. "
            + "Sem encerramento, usado o inicio: \(open)/\(sessions.count) sessoes (podem estar ativas). "
            + "Sem data valida: \(undated) sessoes omitidas. Agregados multidiarios ficam concentrados nesta data. "
            + "Ocorrencias de contadores por modelo acima do saldo principal: \(excess); "
            + "valores da fonte preservados, sem criar delta para o excesso."
        return (events, detail)
    }

    private static func sessionEvents(
        _ session: [String: String], date: Date, modelRows: [String: [[String: String]]],
        source: URL, historicalEvents: [TokenEvent]
    ) throws -> (events: [TokenEvent], excess: Int) {
        var events: [TokenEvent] = []
        var remaining = try counters(session)
        var sessionExcess = 0
        let original = try makeEvent(
            remaining, date: date, row: session, session: session, source: source)
        let firstIndex = events.count
        var currentDetails: [TokenEvent] = []
        for row in modelRows[session["id"] ?? ""] ?? [] {
            if let event = try makeEvent(
                counters(row), date: date, row: row, session: session, source: source) {
                events.append(event)
                if (row["task"] ?? "").isEmpty { currentDetails.append(event) }
            }
        }
        let measured = UsageMetadataCapture.reconciliationEvents(
            current: currentDetails,
            historical: historicalEvents.filter {
                $0.tool == .hermes && $0.metadata?.sessionID == session["id"]
                    && $0.metadata?.timePrecision == "session" && $0.sourceEventID?.hasSuffix(":") == true
                    && $0.date <= date
            })
        sessionExcess = try subtract(measured, from: &remaining)
        if var event = try makeEvent(
            remaining, date: date, row: session, session: session, source: source) {
            if let original, event.total != original.total {
                event.metadata?.supersededLegacyFingerprints = [try UsageIdentity.fingerprint(original)]
                event.metadata?.reconciledResidual = !measured.isEmpty
            }
            events.append(event)
        } else if events.count > firstIndex, remaining.allSatisfy({ $0 == 0 }) {
            events[firstIndex].metadata?.supersededSourceEventIDs = ["\(session["id"] ?? ""):residual"]
            if let original {
                events[firstIndex].metadata?.supersededLegacyFingerprints = [
                    try UsageIdentity.fingerprint(original)
                ]
            }
        }
        return (events, sessionExcess)
    }

    private static func subtract(_ measured: [TokenEvent], from remaining: inout [Int]) throws -> Int {
        var excess = 0
        for event in measured {
            let cacheRead = event.metadata?.cacheReadTokens ?? 0
            let cacheWrite = event.metadata?.cacheWriteTokens ?? 0
            guard try DatabaseUsage.sum([cacheRead, cacheWrite]) == event.cache else {
                throw LoaderError.message("Hermes: historico sem divisao de cache comprovada.")
            }
            let values = [event.input - event.cache, event.output, cacheRead, cacheWrite]
            for index in remaining.indices {
                if values[index] > remaining[index] { excess += 1 }
                remaining[index] = max(0, remaining[index] - values[index])
            }
        }
        return excess
    }

    private static func counters(_ row: [String: String]) throws -> [Int] {
        try ["input_tokens", "output_tokens", "cache_read_tokens", "cache_write_tokens"].map {
            try DatabaseUsage.count(row[$0])
        }
    }

    private static func makeEvent(
        _ values: [Int], date: Date, row: [String: String], session: [String: String], source: URL
    ) throws -> TokenEvent? {
        let model = row["model"] ?? ""
        let cache = try DatabaseUsage.sum([values[2], values[3]])
        let input = try DatabaseUsage.sum([values[0], cache])
        let total = try DatabaseUsage.sum([input, values[1]])
        guard total > 0 else { return nil }
        let fromSession = Set(["started_at", "ended_at"] + sessionContextColumns)
        var context = row.merging(session.filter { fromSession.contains($0.key) }) { left, _ in left }
        context["session_model"] = session["model"]
        // Origem da sessao (cli, tui, oneshot...): `oneshot` e a execucao sem a pessoa na tela.
        context["session_source"] = session["source"]
        context["session_pricing_version"] = session["pricing_version"]
        var metadata = try UsageMetadataCapture.capture(
            usage: row.filter {
                $0.key.contains("tokens") || $0.key.contains("cost")
                    || ["currency", "api_call_count", "task", "pricing_version", "billing_provider",
                        "billing_base_url", "billing_mode"].contains($0.key)
            },
            record: context,
            model: model, origin: row["session_id"] == nil ? "selected" : "reported", source: source,
            precision: "session", dateField: DatabaseUsage.date(session["ended_at"]) != nil ? "ended_at" : "started_at")
        metadata.sessionID = session["id"]
        metadata.sessionModel = JSONValue.string(session["model"])
        metadata.cacheReadTokens = values[2]
        metadata.cacheWriteTokens = values[3]
        if let start = DatabaseUsage.date(session["started_at"]), let end = DatabaseUsage.date(session["ended_at"]),
            end >= start {
            metadata.durationMilliseconds = end.timeIntervalSince(start) * 1000
        }
        let billing = ["billing_provider", "billing_base_url", "billing_mode"].map { row[$0] ?? "" }
        let route =
            billing.allSatisfy(\.isEmpty)
            ? ""
            : ":"
                + SHA256.hash(data: try JSONEncoder().encode(billing))
                .map { String(format: "%02x", $0) }.joined()
        let identity = row["session_id"] == nil ? "residual" : "\(model)\(route):\(row["task"] ?? "")"
        return TokenEvent(
            date: date, tool: .hermes, model: model, input: input,
            output: values[1], cache: cache, total: total,
            sourceEventID: "\(session["id"] ?? ""):\(identity)", metadata: metadata)
    }
}
