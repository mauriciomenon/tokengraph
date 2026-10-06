import Foundation
import SQLite3

extension UsageArchiveWriter {
    func updateDescriptor() throws {
        if latest {
            let deactivate = try UsageArchive.prepare(
                database,
                """
                UPDATE usage_events SET active_generation='historical' WHERE active_generation=?
                AND NOT EXISTS(SELECT 1 FROM current_keys
                    WHERE current_keys.event_key=usage_events.event_key)
                """)
            defer { sqlite3_finalize(deactivate) }
            UsageArchive.bindText(deactivate, 1, generation)
            try UsageArchive.stepDone(database, deactivate)
            var descriptorSnapshot = snapshot
            descriptorSnapshot.events = []
            if duplicateIdentities { descriptorSnapshot.fileRanges = nil }
            let descriptorData = try encoder.encode(descriptorSnapshot)
            let state = try UsageArchive.prepare(
                database,
                """
                INSERT INTO import_state(id,snapshot,generation,legacy_source) VALUES(1,?,?,?)
                ON CONFLICT(id) DO UPDATE SET snapshot=excluded.snapshot,generation=excluded.generation,
                  legacy_source=excluded.legacy_source
                """)
            defer { sqlite3_finalize(state) }
            _ = descriptorData.withUnsafeBytes {
                sqlite3_bind_blob(state, 1, $0.baseAddress, Int32($0.count), UsageArchive.transient)
            }
            UsageArchive.bindText(state, 2, generation)
            UsageArchive.bindText(state, 3, legacyImport?.0)
            try UsageArchive.stepDone(database, state)
        }
    }

    func validateTotals() throws {
        // Agregacoes da interface usam Int; detectar overflow antes do commit.
        let totals = try UsageArchive.prepare(
            database,
            """
            SELECT SUM(input_tokens),SUM(output_tokens),SUM(cache_tokens),SUM(total_tokens)
            FROM usage_events WHERE superseded_by IS NULL
            """)
        defer { sqlite3_finalize(totals) }
        guard sqlite3_step(totals) == SQLITE_ROW else { throw UsageArchive.databaseError(database) }
        guard ContinuousClock.now < deadline else {
            throw UsageArchive.Failure.sqlite("Tempo limite ao gravar historico")
        }
    }

    func recordLegacyImport() throws {
        if let (path, stamp) = legacyImport {
            let stampJSON = try UsageArchive.jsonString(stamp, encoder: encoder)
            if let legacyContent = options.legacyContent {
                try UsageArchive.storeLegacyContent(
                    database, path: path, stamp: stampJSON, content: legacyContent)
            }
            let repaired = try UsageArchive.prepare(database, """
                UPDATE usage_legacy_snapshots SET anonymous_scope_version=1,anonymous_scope_error=NULL
                WHERE path=? AND stamp=?
                """)
            defer { sqlite3_finalize(repaired) }
            UsageArchive.bindText(repaired, 1, path)
            UsageArchive.bindText(repaired, 2, stampJSON)
            try UsageArchive.stepDone(database, repaired)
            if options.legacyReplay { return }
            let clearFailure = try UsageArchive.prepare(
                database, "DELETE FROM usage_legacy_failures WHERE path=?")
            defer { sqlite3_finalize(clearFailure) }
            UsageArchive.bindText(clearFailure, 1, path)
            try UsageArchive.stepDone(database, clearFailure)
            let statement = try UsageArchive.prepare(
                database,
                """
                INSERT INTO usage_legacy_imports(path,stamp,warning,snapshot) VALUES(?,?,?,?)
                ON CONFLICT(path) DO UPDATE SET stamp=excluded.stamp,warning=excluded.warning,snapshot=excluded.snapshot
                """)
            defer { sqlite3_finalize(statement) }
            UsageArchive.bindText(statement, 1, path)
            UsageArchive.bindText(statement, 2, stampJSON)
            UsageArchive.bindText(statement, 3, options.legacyWarning)
            var originalDescriptor = snapshot
            originalDescriptor.events = []
            let descriptorData = try encoder.encode(originalDescriptor)
            _ = descriptorData.withUnsafeBytes {
                sqlite3_bind_blob(statement, 4, $0.baseAddress, Int32($0.count), UsageArchive.transient)
            }
            try UsageArchive.stepDone(database, statement)
        }
    }

}
