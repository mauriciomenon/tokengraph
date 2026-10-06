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
        try recoverDeclaredSourceIdentities()
        let reactivate: OpaquePointer?
        if latest, legacyImport == nil, !replacements.isEmpty {
            reactivate = try UsageArchive.prepare(
                database,
                """
                UPDATE usage_events INDEXED BY usage_retired_markers SET superseded_by=NULL
                WHERE superseded_by=(SELECT replaced.event_key FROM usage_events AS replaced
                  WHERE replaced.tool=? AND replaced.source_event_id=? AND replaced.event_key!=?
                    AND NOT EXISTS(SELECT 1 FROM current_keys
                      WHERE current_keys.event_key=replaced.event_key AND reconciled_residual=1))
                  AND tool=? AND source_event_id IS NOT NULL AND legacy_import IS NULL
                  AND EXISTS(SELECT 1 FROM current_keys
                    WHERE current_keys.event_key=usage_events.event_key)
                """)
        } else {
            reactivate = nil
        }
        defer { sqlite3_finalize(reactivate) }
        for replacement in replacements {
            try Task.checkCancellation()
            if let reactivate {
                UsageArchive.reset(reactivate)
                UsageArchive.bindText(reactivate, 1, replacement.tool)
                UsageArchive.bindText(reactivate, 2, replacement.replaced)
                UsageArchive.bindText(reactivate, 3, replacement.key)
                UsageArchive.bindText(reactivate, 4, replacement.tool)
                try UsageArchive.stepDone(database, reactivate)
            }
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
            let devinTarget = try UsageArchive.prepare(database,
                "SELECT source_event_id,json_extract(metadata_json,'$.sessionID') FROM usage_events WHERE event_key=?")
            defer { sqlite3_finalize(devinTarget) }
            let devinCopies = try UsageArchive.prepare(database, Self.devinCopiesSQL)
            defer { sqlite3_finalize(devinCopies) }
            let miniMaxCopies = try UsageArchive.prepare(database, Self.miniMaxCopiesSQL)
            defer { sqlite3_finalize(miniMaxCopies) }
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
                if try retireMiniMaxCopy(replacement, statement: miniMaxCopies) { continue }
                if try retireDevinCopies(replacement, target: devinTarget, copies: devinCopies) { continue }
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
