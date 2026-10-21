import Foundation

/// Eventos por chamada no session-store.db; shutdowns e data.db reconciliam
/// historico sem eventos detalhados, sem repetir cache ou raciocinio.
enum CopilotLoader {
    /// 1: grava o `client_name` do workspace.yaml da sessao (origem: autopilot, via Hermes).
    static let readerVersion = 1

    struct Record {
        let session: String
        let event: TokenEvent
        let start: Date?
    }

    static func load(
        directory: URL = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".copilot"),
        historicalEvents: [TokenEvent] = []
    ) throws -> (events: [TokenEvent], detail: String) {
        try load(roots: [directory], historicalEvents: historicalEvents)
    }

    static func load(database: URL, historicalEvents: [TokenEvent] = []) throws -> (
        events: [TokenEvent], detail: String
    ) {
        try load(roots: [database], historicalEvents: historicalEvents)
    }

    static func load(
        roots: [URL], historicalEvents: [TokenEvent] = []
    ) throws -> (events: [TokenEvent], detail: String) {
        let files = try sourceFiles(roots: roots)
        guard !files.isEmpty else { return ([], "Fontes do Copilot ausentes.") }
        var calls: [Record] = []
        var legacy: [Record] = []
        var snapshots: [String: Record] = [:]
        var seen: [String: TokenEvent] = [:]
        var warnings: [String] = []
        for file in files where file.pathExtension == "db" {
            try SQLite.withSnapshot(of: file) { snapshot in
                let modernColumns = Set(
                    try SQLite.query(snapshot, sql: "PRAGMA table_info(assistant_usage_events)")
                        .compactMap { $0["name"] })
                let legacyColumns = Set(
                    try SQLite.query(snapshot, sql: "PRAGMA table_info(sessions)")
                        .compactMap { $0["name"] })
                let hasLegacyUsage = legacyColumns.isSuperset(of: [
                    "created_at", "total_input_tokens", "total_output_tokens"
                ])
                guard !modernColumns.isEmpty || hasLegacyUsage else {
                    throw LoaderError.message("Copilot: schema de consumo nao suportado em \(file.lastPathComponent).")
                }
                if !modernColumns.isEmpty {
                    calls += try readCalls(
                        snapshot, columns: modernColumns, seen: &seen, warnings: &warnings,
                        clients: clientNames(
                            sessionState: file.deletingLastPathComponent().appendingPathComponent("session-state")))
                }
                if hasLegacyUsage {
                    legacy += try readLegacy(snapshot, columns: legacyColumns, seen: &seen, warnings: &warnings)
                }
            }
        }
        for file in files where file.pathExtension == "jsonl" {
            for (key, snapshot) in try readShutdowns(file, warnings: &warnings)
            where snapshots[key].map({ $0.event.date > snapshot.event.date }) != true {
                snapshots[key] = snapshot
            }
        }
        let events = try reconciled(
            calls: calls, legacy: legacy, snapshots: snapshots, historicalEvents: historicalEvents, warnings: &warnings)
        let detail =
            "Copilot: chamadas detalhadas e historico reconciliado por sessao/segmento."
            + (warnings.isEmpty ? "" : " \(warnings.count) aviso(s): \(Set(warnings).sorted().joined(separator: " "))")
        if !warnings.isEmpty { AppLog.loader.error("\(detail, privacy: .public)") }
        return (events, detail)
    }

    private static func sourceFiles(roots: [URL]) throws -> [URL] {
        var files: Set<URL> = []
        for root in roots {
            guard FileManager.default.fileExists(atPath: root.path) else { continue }
            if ["db", "jsonl"].contains(root.pathExtension.lowercased()) {
                if UsageSources.accepts(root, tool: .copilot, in: root) {
                    files.insert(root.resolvingSymlinksInPath())
                }
            } else {
                for file in try FileWalker.filesChecked(in: root, extensions: ["db", "jsonl"])
                where UsageSources.accepts(file, tool: .copilot, in: root) {
                    files.insert(file.resolvingSymlinksInPath())
                }
            }
        }
        return files.sorted { $0.path < $1.path }
    }

    private static func readCalls(
        _ database: SQLite.ReadSession, columns modernColumns: Set<String>, seen: inout [String: TokenEvent],
        warnings: inout [String], clients: [String: String] = [:]
    ) throws -> [Record] {
        var calls: [Record] = []
        guard
            modernColumns.isSuperset(of: [
                "id", "session_id", "model", "created_at", "input_tokens", "output_tokens"
            ])
        else {
            throw LoaderError.message("Copilot: schema de assistant_usage_events nao suportado.")
        }
        let sql = "SELECT * FROM assistant_usage_events ORDER BY created_at, id"
        try SQLite.forEachRow(database, sql: sql) { row in
            guard let id = row["id"], let session = row["session_id"], !session.isEmpty,
                let date = JSONValue.date(row["created_at"])
            else {
                warnings.append("Chamada detalhada sem identidade ou data legivel.")
                return
            }
            guard let input = Int(row["input_tokens"] ?? ""),
                let output = Int(row["output_tokens"] ?? ""),
                let cacheRead = Int(row["cache_read_tokens"] ?? "0"),
                let cacheWrite = Int(row["cache_write_tokens"] ?? "0")
            else {
                throw LoaderError.message("Copilot: contador detalhado invalido ou fora do limite numerico.")
            }
            guard cacheRead >= 0, cacheWrite >= 0 else {
                throw LoaderError.message("Copilot: componente de cache negativo.")
            }
            if var event = try event(
                date: date, model: row["model"] ?? "",
                input: input, output: output, cache: sum(cacheRead, cacheWrite)) {
                event.sourceEventID = "call:\(session):\(id)"
                event.metadata = try UsageMetadataCapture.capture(
                    usage: row.filter { !["id", "session_id", "model", "created_at"].contains($0.key) },
                    record: row.merging(clients[session].map { ["client_name": $0] } ?? [:]) { atual, _ in atual },
                    model: event.model, dateField: "created_at")
                event.metadata?.sessionID = session
                event.metadata?.sourcePath = database.sourceURL.path
                let key = "call:\(session):\(id)"
                if let earlier = seen[key] {
                    _ = try ExtraJSONLLoader.uniqueEvents([earlier, event])
                } else {
                    seen[key] = event; calls.append(Record(session: session, event: event, start: nil))
                }
            }
        }
        return calls
    }

    private static func readLegacy(
        _ database: SQLite.ReadSession, columns legacyColumns: Set<String>, seen: inout [String: TokenEvent],
        warnings: inout [String]
    ) throws -> [Record] {
        var legacy: [Record] = []
        guard legacyColumns.isSuperset(of: ["created_at", "total_input_tokens", "total_output_tokens"]) else {
            throw LoaderError.message("Copilot: schema de sessions nao suportado.")
        }
        let fields = [
            "id", "model", "created_at", "updated_at", "total_input_tokens", "total_output_tokens",
            "total_cached_tokens", "total_reasoning_tokens", "cost", "currency", "duration_ms", "requested_model",
            "effective_model"
        ]
        let selection = fields.map { legacyColumns.contains($0) ? $0 : "NULL AS \($0)" }.joined(separator: ",")
        try SQLite.forEachRow(database, sql: "SELECT \(selection) FROM sessions") { row in
            guard let date = JSONValue.date(row["created_at"]) ?? JSONValue.date(row["updated_at"]) else {
                warnings.append("Sessao legada sem data legivel.")
                return
            }
            let session = row["id"] ?? "legacy:\(date.timeIntervalSince1970):\(row["model"] ?? "")"
            let cache = try counter(row["total_cached_tokens"])
            let input = try sum(counter(row["total_input_tokens"]), cache)
            let output = try sum(counter(row["total_output_tokens"]), counter(row["total_reasoning_tokens"]))
            if var event = try event(
                date: date, model: row["model"] ?? "", input: input, output: output, cache: cache) {
                event.sourceEventID = "legacy:\(session)"
                event.metadata = try UsageMetadataCapture.capture(
                    usage: row.filter { $0.key.hasPrefix("total_") }, record: row, model: event.model,
                    precision: "session",
                    dateField: JSONValue.date(row["created_at"]) == nil ? "updated_at" : "created_at")
                event.metadata?.sessionID = session
                event.metadata?.sourcePath = database.sourceURL.path
                event.metadata?.reasoningTokens = try row["total_reasoning_tokens"].map { try counter($0) }
                let key = "legacy:\(session)"
                if let earlier = seen[key] {
                    _ = try ExtraJSONLLoader.uniqueEvents([earlier, event])
                } else {
                    seen[key] = event; legacy.append(Record(session: session, event: event, start: nil))
                }
            }
        }
        return legacy
    }

    static func counter(_ value: Any?) throws -> Int {
        guard let value, !(value is NSNull) else { return 0 }
        let parsed: Int?
        if let text = value as? String {
            parsed = Int(text)
        } else if let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() {
            parsed = Int(number.stringValue) ?? Int(exactly: number.doubleValue)
        } else {
            parsed = nil
        }
        guard let parsed, parsed >= 0 else {
            throw LoaderError.message("Copilot: contador invalido ou fora do limite numerico.")
        }
        return parsed
    }

    static func event(date: Date, model: String, input: Int, output: Int, cache: Int) throws -> TokenEvent? {
        guard input >= 0, output >= 0, cache >= 0, cache <= input else {
            throw LoaderError.message("Copilot: contadores negativos ou cache maior que IN.")
        }
        let total = try sum(input, output)
        return total > 0
            ? TokenEvent(
                date: date, tool: .copilot, model: model,
                input: input, output: output, cache: cache, total: total) : nil
    }

    static func sum(_ lhs: Int, _ rhs: Int) throws -> Int {
        let result = lhs.addingReportingOverflow(rhs)
        guard !result.overflow else { throw LoaderError.message("Copilot: contador excede limite numerico.") }
        return result.partialValue
    }

    static func residual(
        _ aggregate: TokenEvent, covered: [TokenEvent], warnings: inout [String]
    ) throws -> TokenEvent? {
        var input = 0, output = 0, cache = 0
        for event in covered {
            input = try sum(input, event.input)
            output = try sum(output, event.output)
            cache = try sum(cache, event.cache)
        }
        guard aggregate.input >= input, aggregate.output >= output else {
            warnings.append("Acumulado menor que chamadas detalhadas; consumo detalhado preservado.")
            return nil
        }
        let remainingInput = aggregate.input - input
        let remainingOutput = aggregate.output - output
        let remainingCache = aggregate.cache - cache
        if remainingCache < 0 || remainingCache > remainingInput {
            warnings.append("Cache acumulado incoerente com chamadas detalhadas.")
        }
        guard
            var remainder = try event(
                date: aggregate.date, model: aggregate.model, input: remainingInput,
                output: remainingOutput, cache: min(remainingInput, max(0, remainingCache)))
        else { return nil }
        remainder.sourceEventID = aggregate.sourceEventID
        remainder.metadata = aggregate.metadata
        if !covered.isEmpty, remainingCache >= 0, remainingCache <= remainingInput {
            remainder.metadata?.supersededLegacyFingerprints = [try UsageIdentity.fingerprint(aggregate)]
            remainder.metadata?.reconciledResidual = true
        }
        for field in [\UsageMetadata.reasoningTokens, \UsageMetadata.cacheReadTokens, \UsageMetadata.cacheWriteTokens] {
            if let value = aggregate.metadata?[keyPath: field] {
                let measured = try DatabaseUsage.sum(covered.compactMap { $0.metadata?[keyPath: field] })
                remainder.metadata?[keyPath: field] = value >= measured ? value - measured : nil
            }
        }
        return remainder
    }
}
