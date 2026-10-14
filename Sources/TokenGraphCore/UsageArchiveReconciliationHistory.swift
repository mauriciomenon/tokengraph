import Foundation
import SQLite3

/// Historico das ferramentas que reconciliam com o banco (`UsageRefresh.reconciledTools`), com os
/// metadados completos, lido de forma incremental pelo `change_seq` como o historico das telas.
/// Antes era relido inteiro a cada recarga (~41 mil eventos, cerca de 2,4 s).
extension UsageArchive {
    static func reconciliationChanges(
        at url: URL, since: Int64?, tools: Set<ToolID> = UsageRefresh.reconciledTools
    ) throws -> DisplayDelta {
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw Failure.sqlite("Arquivo historico ausente")
        }
        let selected = tools.map(\.rawValue).sorted()
        let filter = "tool IN (\(Array(repeating: "?", count: selected.count).joined(separator: ",")))"
        return try withDatabase(url, writing: false) { database, deadline in
            try execute(database, "BEGIN")
            defer { rollback(database) }
            let seq = try tableExists(database, "usage_change_state") ? try changeSeq(database) : nil
            let columns = "\(eventColumns),event_key,superseded_by IS NULL"
            if let since, let seq, seq >= since {
                let rows = try reconciliationRows(
                    database, sql: "SELECT \(columns) FROM usage_events WHERE change_seq>? AND \(filter)",
                    since: since, bindings: selected, deadline: deadline)
                let removed = try removedKeys(database, since: since)
                return DisplayDelta(full: false, rows: rows, removed: removed, seq: seq)
            }
            let rows = try reconciliationRows(
                database,
                sql: """
                    SELECT \(columns) FROM usage_events WHERE superseded_by IS NULL AND \(filter)
                    ORDER BY tool,event_date,event_key
                    """,
                since: nil, bindings: selected, deadline: deadline)
            return DisplayDelta(full: true, rows: rows, removed: [], seq: seq)
        }
    }

    private static func reconciliationRows(
        _ database: OpaquePointer, sql: String, since: Int64?, bindings: [String], deadline: ContinuousClock.Instant
    ) throws -> [UsageDisplayHistory.Row] {
        let statement = try prepare(database, sql)
        defer { sqlite3_finalize(statement) }
        var position: Int32 = 1
        if let since {
            sqlite3_bind_int64(statement, position, since)
            position += 1
        }
        for value in bindings {
            bindText(statement, position, value)
            position += 1
        }
        let decoder = JSONDecoder()
        var rows: [UsageDisplayHistory.Row] = []
        while true {
            try Task.checkCancellation()
            guard ContinuousClock.now < deadline else { throw Failure.timeout("Tempo limite ao ler historico") }
            let result = sqlite3_step(statement)
            if result == SQLITE_DONE { return rows }
            guard result == SQLITE_ROW else { throw databaseError(database) }
            guard let key = text(statement, 13), let tool = text(statement, 1) else { throw Failure.invalidEvent }
            let event = try readEvent(statement, decoder: decoder)
            rows.append(.init(
                key: .init(tool: tool, date: sqlite3_column_double(statement, 12), eventKey: key),
                event: event, active: sqlite3_column_int(statement, 14) != 0))
        }
    }

}
