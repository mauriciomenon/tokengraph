import Foundation
import SQLite3

extension UsageArchiveWriter {
    func recoverDeclaredSourceIdentities() throws {
        guard latest, legacyImport == nil else { return }
        let statement = try UsageArchive.prepare(database, """
            SELECT candidate.event_key,candidate.tool,target.source_event_id
            FROM current_keys AS supplied
            CROSS JOIN usage_events AS candidate
            CROSS JOIN usage_events AS target
            CROSS JOIN usage_events AS owner
            CROSS JOIN current_keys AS owner_key
            CROSS JOIN json_each(candidate.metadata_json,'$.supersededSourceEventIDs') AS declared
            WHERE supplied.reconciled_residual=0 AND candidate.event_key=supplied.event_key
              AND candidate.source_event_id IS NOT NULL AND candidate.legacy_import IS NULL
              AND json_type(candidate.metadata_json,'$.supersededSourceEventIDs')='array'
              AND target.event_key=candidate.superseded_by
              AND target.tool=candidate.tool AND target.source_event_id IS NOT NULL
              AND target.legacy_import IS NULL
              AND owner.event_key=target.superseded_by AND owner.tool=candidate.tool
              AND owner.source_event_id IS NOT NULL AND owner.legacy_import IS NULL
              AND owner_key.event_key=owner.event_key AND owner_key.reconciled_residual=0
              AND declared.type='text' AND declared.value=target.source_event_id
            """)
        defer { sqlite3_finalize(statement) }
        var known = Dictionary(grouping: replacements, by: \.key)
            .mapValues { Set($0.map(\.replaced)) }
        while true {
            try Task.checkCancellation()
            guard ContinuousClock.now < deadline else {
                throw UsageArchive.Failure.timeout("Tempo limite ao recuperar relacoes declaradas")
            }
            let result = sqlite3_step(statement)
            if result == SQLITE_DONE { return }
            guard result == SQLITE_ROW else { throw UsageArchive.databaseError(database) }
            guard let key = UsageArchive.text(statement, 0), let tool = UsageArchive.text(statement, 1),
                  let replaced = UsageArchive.text(statement, 2) else { throw UsageArchive.Failure.invalidEvent }
            if known[key, default: []].insert(replaced).inserted {
                replacements.append(Replacement(key: key, tool: tool, replaced: replaced))
            }
        }
    }
}
