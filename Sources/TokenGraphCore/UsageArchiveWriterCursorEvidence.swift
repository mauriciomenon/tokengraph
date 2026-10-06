import Foundation
import SQLite3

extension UsageArchiveWriter {
    func retireUnverifiedCursorRows() throws {
        guard latest, legacyImport == nil else { return }
        try Task.checkCancellation()
        let statement = try UsageArchive.prepare(
            database,
            """
            WITH current_cursor AS (
              SELECT current.event_date,current.model FROM usage_events AS current
              JOIN current_keys ON current_keys.event_key=current.event_key
              WHERE current.tool='cursor' AND current.source_event_id IS NULL
                AND json_extract(current.metadata_json,'$.sourcePath')=?
                AND json_extract(current.metadata_json,'$.eventDateField')='Date'
                AND json_extract(current.metadata_json,'$.timePrecision')='event'
            ), csv_history AS (
              SELECT old.event_key,old.event_date,old.model,old.input_tokens,old.output_tokens,
                old.cache_tokens,old.total_tokens,json_extract(old.metadata_json,'$.rawUsageJSON') AS raw
              FROM usage_events AS old
              WHERE old.tool='cursor' AND old.source_event_id IS NULL AND old.superseded_by IS NULL
                AND NOT EXISTS(SELECT 1 FROM current_keys WHERE current_keys.event_key=old.event_key)
                AND (json_extract(old.metadata_json,'$.sourcePath') IS NULL
                  OR json_extract(old.metadata_json,'$.sourcePath')=?)
            )
            UPDATE usage_events SET superseded_by='unverified-cursor-export:' || event_key
            WHERE event_key IN (
              SELECT old.event_key FROM csv_history AS old
              WHERE EXISTS(SELECT 1 FROM current_cursor
                WHERE current_cursor.event_date=old.event_date AND current_cursor.model=old.model)
                AND json_valid(old.raw) AND json_type(old.raw)='object'
                AND json_type(old.raw,'$."Output Tokens"')='text'
                AND trim(json_extract(old.raw,'$."Output Tokens"'))=CAST(old.output_tokens AS TEXT)
                AND trim(COALESCE(json_extract(old.raw,'$."Total Tokens"'),
                  json_extract(old.raw,'$.Tokens')))=CAST(old.total_tokens AS TEXT)
                AND CAST(COALESCE(NULLIF(trim(json_extract(old.raw,
                    '$."Input (w/ Cache Write)"')),''),'0') AS INTEGER)
                  + CAST(COALESCE(NULLIF(trim(json_extract(old.raw,
                    '$."Input (w/o Cache Write)"')),''),'0') AS INTEGER)
                  + CAST(COALESCE(NULLIF(trim(json_extract(old.raw,
                    '$."Cache Read"')),''),'0') AS INTEGER)=old.input_tokens
                AND CAST(COALESCE(NULLIF(trim(json_extract(old.raw,
                    '$."Cache Read"')),''),'0') AS INTEGER)=old.cache_tokens
            )
            """)
        defer { sqlite3_finalize(statement) }
        UsageArchive.bindText(statement, 1, CursorLoader.exportSourcePath)
        UsageArchive.bindText(statement, 2, CursorLoader.exportSourcePath)
        try UsageArchive.stepDone(database, statement)
    }
}
