import Foundation
import SQLite3

extension UsageArchive {
    static func annotateModelResolutions(at url: URL) throws -> Bool {
        try Task.checkCancellation()
        guard FileManager.default.fileExists(atPath: url.path) else { return false }
        return try withDatabase(url, writing: true) { database, deadline in
            try execute(database, "BEGIN IMMEDIATE")
            var committed = false
            defer { if !committed { rollback(database) } }
            let changed = try annotateModelResolutions(database, deadline: deadline, missingOnly: true)
            try Task.checkCancellation()
            try execute(database, "COMMIT")
            committed = true
            return changed
        }
    }

    static func annotateModelResolutions(
        _ database: OpaquePointer, deadline: ContinuousClock.Instant, missingOnly: Bool = false
    ) throws -> Bool {
        let missing = missingOnly ? """
             AND COALESCE(json_extract(metadata_json,'$.modelResolution.ruleVersion'),0)
               !=\(DeepSeekModelResolution.ruleVersion)
            """ : ""
        let selection = try prepare(database, """
            SELECT \(eventColumns),event_key FROM usage_events
            WHERE (lower(model) LIKE '%deepseek%' OR lower(effective_model) LIKE '%deepseek%'
              OR lower(qualified_model) LIKE '%deepseek%')\(missing)
            """)
        defer { sqlite3_finalize(selection) }
        let decoder = JSONDecoder()
        let encoder = JSONEncoder()
        var updates: [(String, String?)] = []
        while true {
            try Task.checkCancellation()
            guard ContinuousClock.now < deadline else {
                throw Failure.timeout("Tempo limite ao resolver modelos do historico")
            }
            let result = sqlite3_step(selection)
            if result == SQLITE_DONE { break }
            guard result == SQLITE_ROW else {
                try Task.checkCancellation()
                throw databaseError(database)
            }
            let event = try readEvent(selection, decoder: decoder)
            let resolution = DeepSeekModelResolution.resolve(event)
            guard event.metadata?.modelResolution != resolution else { continue }
            guard let key = text(selection, 13) else { throw Failure.invalidEvent }
            updates.append((key, try resolution.map { try jsonString($0, encoder: encoder) }))
        }
        guard !updates.isEmpty else { return false }
        let update = try prepare(database, """
            UPDATE usage_events SET metadata_json=CASE WHEN ?1 IS NULL
              THEN json_remove(metadata_json,'$.modelResolution')
              ELSE json_set(COALESCE(metadata_json,'{}'),'$.modelResolution',json(?1)) END WHERE event_key=?2
            """)
        defer { sqlite3_finalize(update) }
        for (key, resolution) in updates {
            try Task.checkCancellation()
            guard ContinuousClock.now < deadline else {
                throw Failure.timeout("Tempo limite ao anotar modelos do historico")
            }
            reset(update)
            bindText(update, 1, resolution)
            bindText(update, 2, key)
            try stepDone(database, update)
        }
        return true
    }
}
