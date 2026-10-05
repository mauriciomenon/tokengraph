import Foundation
import SQLite3

extension UsageArchiveWriter {
    static var miniMaxCopiesSQL: String {
        """
        UPDATE usage_events SET superseded_by=? WHERE event_key=(
          SELECT old.event_key FROM usage_events AS old
          WHERE old.tool='minimax' AND old.fingerprint=? AND old.source_event_id IS NULL
            AND old.superseded_by IS NULL AND json_extract(old.metadata_json,'$.sourcePath')=?
            AND old.event_key!=?
            AND NOT EXISTS(SELECT 1 FROM current_keys WHERE current_keys.event_key=old.event_key)
            AND NOT EXISTS(SELECT 1 FROM usage_events AS retired
              WHERE retired.tool='minimax' AND retired.source_event_id IS NULL
                AND retired.fingerprint=? AND retired.superseded_by=?
                AND json_extract(retired.metadata_json,'$.sourcePath')=?)
          ORDER BY old.active_order,old.event_key LIMIT 1)
        """
    }

    func retireMiniMaxCopy(_ replacement: LegacyReplacement, statement: OpaquePointer) throws -> Bool {
        guard replacement.tool == ToolID.minimax.rawValue, replacement.exactSourcePath else { return false }
        guard let path = replacement.path, !path.isEmpty else { return true }
        UsageArchive.reset(statement)
        UsageArchive.bindText(statement, 1, replacement.key)
        UsageArchive.bindText(statement, 2, replacement.fingerprint)
        UsageArchive.bindText(statement, 3, path)
        UsageArchive.bindText(statement, 4, replacement.key)
        UsageArchive.bindText(statement, 5, replacement.fingerprint)
        UsageArchive.bindText(statement, 6, replacement.key)
        UsageArchive.bindText(statement, 7, path)
        try UsageArchive.stepDone(database, statement)
        return true
    }
}
