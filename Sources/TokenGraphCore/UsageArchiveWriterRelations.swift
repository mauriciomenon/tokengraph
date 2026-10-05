import Foundation
import SQLite3

extension UsageArchiveWriter {
    func retireLegacyEvents() throws {
        if !legacyRetirements.isEmpty {
            let retire = try UsageArchive.prepare(
                database,
                """
                UPDATE usage_events SET superseded_by=?
                WHERE event_key=? AND legacy_import IS NOT NULL
                """)
            defer { sqlite3_finalize(retire) }
            for (key, marker) in legacyRetirements {
                try Task.checkCancellation()
                UsageArchive.reset(retire)
                UsageArchive.bindText(retire, 1, marker)
                UsageArchive.bindText(retire, 2, key)
                try UsageArchive.stepDone(database, retire)
            }
        }
    }

    func replaceSourceIdentities() throws {
        for replacement in replacements {
            try Task.checkCancellation()
            UsageArchive.reset(supersede)
            UsageArchive.bindText(supersede, 1, replacement.key)
            UsageArchive.bindText(supersede, 2, replacement.tool)
            UsageArchive.bindText(supersede, 3, replacement.replaced)
            UsageArchive.bindText(supersede, 4, replacement.key)
            UsageArchive.bindText(supersede, 5, replacement.key)
            try UsageArchive.stepDone(database, supersede)
        }
    }

    func replaceLegacyFingerprints() throws {
        if !legacyReplacements.isEmpty {
            let legacy = try UsageArchive.prepare(
                database,
                """
                UPDATE usage_events SET superseded_by=? WHERE event_key=(
                  SELECT event_key FROM usage_events WHERE tool=? AND fingerprint=?
                AND source_event_id IS NULL AND superseded_by IS NULL AND event_key!=?
                AND (? IS NULL OR json_extract(metadata_json,'$.sourcePath') IS NULL
                  OR json_extract(metadata_json,'$.sourcePath') IS ?)
                AND NOT EXISTS(SELECT 1 FROM usage_events AS retired
                  WHERE retired.tool=? AND retired.source_event_id IS NULL
                    AND retired.fingerprint=? AND retired.superseded_by=?
                    AND (? IS NULL OR json_extract(retired.metadata_json,'$.sourcePath') IS NULL
                      OR json_extract(retired.metadata_json,'$.sourcePath') IS ?))
                  ORDER BY active_order,event_key LIMIT 1)
                """)
            defer { sqlite3_finalize(legacy) }
            for replacement in legacyReplacements {
                try Task.checkCancellation()
                UsageArchive.reset(legacy)
                UsageArchive.bindText(legacy, 1, replacement.key)
                UsageArchive.bindText(legacy, 2, replacement.tool)
                UsageArchive.bindText(legacy, 3, replacement.fingerprint)
                UsageArchive.bindText(legacy, 4, replacement.key)
                UsageArchive.bindText(legacy, 5, replacement.path)
                UsageArchive.bindText(legacy, 6, replacement.path)
                UsageArchive.bindText(legacy, 7, replacement.tool)
                UsageArchive.bindText(legacy, 8, replacement.fingerprint)
                UsageArchive.bindText(legacy, 9, replacement.key)
                UsageArchive.bindText(legacy, 10, replacement.path)
                UsageArchive.bindText(legacy, 11, replacement.path)
                try UsageArchive.stepDone(database, legacy)
            }
        }
    }

}
