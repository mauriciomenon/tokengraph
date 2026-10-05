import Foundation
import SQLite3

extension UsageArchiveWriter {
    static var devinCopiesSQL: String {
        """
        UPDATE usage_events SET superseded_by=? WHERE event_key IN (
          SELECT old.event_key FROM usage_events AS old
          JOIN usage_events AS target ON target.event_key=?
          WHERE old.tool='devin' AND target.tool='devin' AND old.fingerprint=?
            AND old.source_event_id IS NULL AND old.superseded_by IS NULL
            AND old.event_key!=target.event_key
            AND NOT EXISTS(SELECT 1 FROM current_keys WHERE current_keys.event_key=old.event_key)
            AND json_extract(old.metadata_json,'$.sourcePath') IS NOT NULL
            AND json_extract(old.metadata_json,'$.sourcePath')!=''
            AND json_extract(old.metadata_json,'$.sourcePath') IS json_extract(target.metadata_json,'$.sourcePath')
            AND json_extract(old.metadata_json,'$.sessionID') IS NOT NULL
            AND json_extract(old.metadata_json,'$.sessionID')!=''
            AND json_extract(old.metadata_json,'$.sessionID') IS json_extract(target.metadata_json,'$.sessionID')
            AND json_extract(old.metadata_json,'$.requestID') IS NOT NULL
            AND json_extract(old.metadata_json,'$.requestID')!=''
            AND json_extract(old.metadata_json,'$.requestID') IS json_extract(target.metadata_json,'$.requestID')
            AND (json_extract(old.metadata_json,'$.threadID') IS NULL
              OR json_extract(target.metadata_json,'$.threadID') IS NULL
              OR json_extract(old.metadata_json,'$.threadID') IS json_extract(target.metadata_json,'$.threadID'))
            AND (json_extract(old.metadata_json,'$.turnID') IS NULL
              OR json_extract(target.metadata_json,'$.turnID') IS NULL
              OR json_extract(old.metadata_json,'$.turnID') IS json_extract(target.metadata_json,'$.turnID')))
        """
    }

    func retireDevinCopies(
        _ replacement: LegacyReplacement, target: OpaquePointer, copies: OpaquePointer
    ) throws -> Bool {
        guard replacement.tool == ToolID.devin.rawValue else { return false }
        UsageArchive.reset(target)
        UsageArchive.bindText(target, 1, replacement.key)
        let step = sqlite3_step(target)
        guard step == SQLITE_ROW || step == SQLITE_DONE else { throw UsageArchive.databaseError(database) }
        let sourceID = UsageArchive.text(target, 0)
        let session = UsageArchive.text(target, 1)
        UsageArchive.reset(target)
        guard step == SQLITE_ROW, let sourceID, let session, !session.isEmpty
        else { return false }
        let prefix = session + ":message:"
        guard sourceID.hasPrefix(prefix), sourceID.count > prefix.count else { return false }
        UsageArchive.reset(copies)
        UsageArchive.bindText(copies, 1, replacement.key)
        UsageArchive.bindText(copies, 2, replacement.key)
        UsageArchive.bindText(copies, 3, replacement.fingerprint)
        try UsageArchive.stepDone(database, copies)
        return true
    }
}
