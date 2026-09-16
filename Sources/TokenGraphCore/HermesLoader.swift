import Foundation

// Hermes armazena contadores acumulados, sem horarios de consumo por chamada.
enum HermesLoader {
    static func load(database: URL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent(".hermes/state.db")) throws -> (events: [TokenEvent], detail: String) {
        guard FileManager.default.fileExists(atPath: database.path) else { return ([], "Banco Hermes ausente.") }
        let snapshot = try SQLite.onlineBackup(of: database)
        defer {
            do { try FileManager.default.removeItem(at: snapshot.deletingLastPathComponent()) } catch {
                AppLog.loader.notice("Hermes: falha ao remover snapshot temporario.")
            }
        }
        let columns = try DatabaseUsage.columns(snapshot, table: "sessions")
        guard columns.isSuperset(of: ["id", "started_at", "input_tokens", "output_tokens"]) else {
            throw LoaderError.message("Hermes: schema de sessions nao suportado.")
        }
        let names = [
            "id", "model", "started_at", "ended_at", "input_tokens", "output_tokens", "cache_read_tokens",
            "cache_write_tokens"
        ]
        let selection = names.map { columns.contains($0) ? $0 : "NULL AS \($0)" }.joined(separator: ",")
        let sessions = try SQLite.query(snapshot, sql: "SELECT \(selection) FROM sessions")
        let modelRows = try readModelRows(snapshot)
        return try reconcile(sessions, modelRows: modelRows)
    }

    private static func readModelRows(_ snapshot: URL) throws -> [String: [[String: String]]] {
        let modelColumns = try DatabaseUsage.columns(snapshot, table: "session_model_usage")
        var modelRows: [String: [[String: String]]] = [:]
        if !modelColumns.isEmpty {
            guard modelColumns.isSuperset(of: ["session_id", "model", "input_tokens", "output_tokens"]) else {
                throw LoaderError.message("Hermes: schema de session_model_usage nao suportado.")
            }
            let fields = [
                "session_id", "model", "task", "input_tokens", "output_tokens", "cache_read_tokens",
                "cache_write_tokens"
            ]
            let select = fields.map { modelColumns.contains($0) ? $0 : "NULL AS \($0)" }.joined(separator: ",")
            for row in try SQLite.query(snapshot, sql: "SELECT \(select) FROM session_model_usage") {
                modelRows[row["session_id"] ?? "", default: []].append(row)
            }
        }
        return modelRows
    }

    private static func reconcile(
        _ sessions: [[String: String]], modelRows: [String: [[String: String]]]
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
        for session in sessions {
            let ended = DatabaseUsage.date(session["ended_at"])
            let started = DatabaseUsage.date(session["started_at"])
            if ended == nil { open += 1 }
            guard let date = ended ?? started else { undated += 1; continue }
            var remaining = try counters(session)
            for row in modelRows[session["id"] ?? ""] ?? [] {
                let values = try counters(row)
                if (row["task"] ?? "").isEmpty {
                    for index in remaining.indices {
                        if values[index] > remaining[index] { excess += 1 }
                        remaining[index] = max(0, remaining[index] - values[index])
                    }
                }
                if let event = try makeEvent(values, date: date, model: row["model"] ?? "") { events.append(event) }
            }
            if let event = try makeEvent(remaining, date: date, model: session["model"] ?? "") { events.append(event) }
        }
        let detail = "Totais por sessao, atribuidos ao encerramento; horarios de chamadas indisponiveis. "
            + "Sem encerramento, usado o inicio: \(open)/\(sessions.count) sessoes (podem estar ativas). "
            + "Sem data valida: \(undated) sessoes omitidas. Agregados multidiarios ficam concentrados nesta data. "
            + "Ocorrencias de contadores por modelo acima do saldo principal: \(excess); "
            + "valores da fonte preservados, sem criar delta para o excesso."
        return (events, detail)
    }

    private static func counters(_ row: [String: String]) throws -> [Int] {
        try ["input_tokens", "output_tokens", "cache_read_tokens", "cache_write_tokens"].map {
            try DatabaseUsage.count(row[$0])
        }
    }

    private static func makeEvent(_ values: [Int], date: Date, model: String) throws -> TokenEvent? {
        let cache = try DatabaseUsage.sum([values[2], values[3]])
        let input = try DatabaseUsage.sum([values[0], cache])
        let total = try DatabaseUsage.sum([input, values[1]])
        guard total > 0 else { return nil }
        return TokenEvent(date: date, tool: .hermes, model: model, input: input,
                          output: values[1], cache: cache, total: total)
    }
}
