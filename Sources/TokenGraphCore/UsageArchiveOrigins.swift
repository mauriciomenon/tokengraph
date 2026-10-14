import Foundation
import SQLite3

/// Anota `usageOrigin` (uso direto, automacao, proxy) nas linhas do historico
/// com a evidencia que ja esta gravada nelas: nada e relido das fontes. O
/// primeiro passe por regra percorre os candidatos todos; os seguintes, so as
/// linhas alteradas depois do ultimo passe (`change_seq`).
extension UsageArchive {
    static func annotateUsageOrigins(at url: URL) throws -> Bool {
        try Task.checkCancellation()
        guard FileManager.default.fileExists(atPath: url.path) else { return false }
        return try withDatabase(url, writing: true) { database, deadline in
            try execute(database, "BEGIN IMMEDIATE")
            var committed = false
            defer { if !committed { rollback(database) } }
            let changed = try annotateUsageOrigins(database, deadline: deadline)
            try Task.checkCancellation()
            try execute(database, "COMMIT")
            committed = true
            return changed
        }
    }

    /// Linhas que podem ter origem diferente de uso direto, ou que ja tem uma
    /// anotada (regra nova pode desfazer). O restante e uso direto por definicao.
    static let originCandidates = """
        tool IN ('cursor','grok','opencodex') OR provider IS NOT NULL OR usage_origin IS NOT NULL
        OR (tool='claude' AND instr(metadata_json,'sdk-')>0)
        OR (tool='codex' AND (instr(metadata_json,'codex_exec')>0
          OR COALESCE(json_extract(json_extract(metadata_json,'$.rawUsageJSON'),
            '$.recordMetadata.model_provider'),'openai')<>'openai'))
        """

    static func annotateUsageOrigins(_ database: OpaquePointer, deadline: ContinuousClock.Instant) throws -> Bool {
        let (rule, lastSeq) = try originState(database)
        let fullPass = rule != Int64(UsageOrigin.ruleVersion)
        let selection = try prepare(database, """
            SELECT \(eventColumns),event_key FROM usage_events
            WHERE (\(originCandidates))\(fullPass ? "" : " AND change_seq>?1")
            """)
        defer { sqlite3_finalize(selection) }
        if !fullPass { sqlite3_bind_int64(selection, 1, lastSeq) }
        let decoder = JSONDecoder()
        var updates: [(key: String, origin: String?)] = []
        while true {
            try Task.checkCancellation()
            guard ContinuousClock.now < deadline else {
                throw Failure.timeout("Tempo limite ao anotar a origem do uso")
            }
            let result = sqlite3_step(selection)
            if result == SQLITE_DONE { break }
            guard result == SQLITE_ROW else { throw databaseError(database) }
            let event = try readEvent(selection, decoder: decoder)
            let origin = UsageOrigin.classify(event).stored
            guard event.metadata?.usageOrigin != origin else { continue }
            guard let key = text(selection, 13) else { throw Failure.invalidEvent }
            updates.append((key, origin))
        }
        try applyOrigins(updates, database)
        // As proprias anotacoes sobem o `change_seq`: o marco fica depois delas.
        let save = try prepare(database, "INSERT OR REPLACE INTO usage_origin_state VALUES(1,?1,?2)")
        defer { sqlite3_finalize(save) }
        sqlite3_bind_int64(save, 1, Int64(UsageOrigin.ruleVersion))
        sqlite3_bind_int64(save, 2, try currentChangeSeq(database))
        try stepDone(database, save)
        return !updates.isEmpty
    }

    /// Regra e `change_seq` do ultimo passe; banco sem passe nenhum volta regra -1.
    private static func originState(_ database: OpaquePointer) throws -> (rule: Int64, seq: Int64) {
        try execute(database, """
            CREATE TABLE IF NOT EXISTS usage_origin_state(
              id INTEGER PRIMARY KEY CHECK(id=1),rule INTEGER NOT NULL,seq INTEGER NOT NULL)
            """)
        let state = try prepare(database, "SELECT rule,seq FROM usage_origin_state WHERE id=1")
        defer { sqlite3_finalize(state) }
        guard sqlite3_step(state) == SQLITE_ROW else { return (-1, 0) }
        return (sqlite3_column_int64(state, 0), sqlite3_column_int64(state, 1))
    }

    private static func applyOrigins(_ updates: [(key: String, origin: String?)], _ database: OpaquePointer) throws {
        guard !updates.isEmpty else { return }
        let update = try prepare(database, """
            UPDATE usage_events SET metadata_json=CASE WHEN ?1 IS NULL
              THEN json_remove(metadata_json,'$.usageOrigin')
              ELSE json_set(COALESCE(metadata_json,'{}'),'$.usageOrigin',?1) END WHERE event_key=?2
            """)
        defer { sqlite3_finalize(update) }
        for item in updates {
            try Task.checkCancellation()
            reset(update)
            bindText(update, 1, item.origin)
            bindText(update, 2, item.key)
            try stepDone(database, update)
        }
    }

    private static func currentChangeSeq(_ database: OpaquePointer) throws -> Int64 {
        let exists = try prepare(
            database, "SELECT 1 FROM sqlite_master WHERE type='table' AND name='usage_change_state'")
        defer { sqlite3_finalize(exists) }
        guard sqlite3_step(exists) == SQLITE_ROW else { return 0 }
        let statement = try prepare(database, "SELECT seq FROM usage_change_state WHERE id=1")
        defer { sqlite3_finalize(statement) }
        return sqlite3_step(statement) == SQLITE_ROW ? sqlite3_column_int64(statement, 0) : 0
    }
}
