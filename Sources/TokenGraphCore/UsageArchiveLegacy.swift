import Foundation
import SQLite3

extension UsageArchive {
    static let legacyCoverageConflictSQL = """
        EXISTS(SELECT 1 FROM json_each(old.metadata_json) AS previous
          WHERE previous.key IN ('sessionID','threadID','turnID','requestID',
            'reasoningTokens','cacheReadTokens','cacheWriteTokens')
            AND previous.type!='null' AND json_extract(target.metadata_json,'$.' || previous.key) IS NOT NULL
            AND previous.value IS NOT json_extract(target.metadata_json,'$.' || previous.key))
        OR (old.provider IS NOT NULL AND target.provider IS NOT NULL AND old.provider IS NOT target.provider)
        OR (old.qualified_model IS NOT NULL AND target.qualified_model IS NOT NULL
          AND old.qualified_model IS NOT target.qualified_model)
        OR (old.model_fallback IS NOT NULL AND target.model_fallback IS NOT NULL
          AND old.model_fallback IS NOT target.model_fallback)
        """

    static let anonymousLegacyCandidateSQL = """
        SELECT event_key,json_extract(old.metadata_json,'$.sourcePath'),legacy_scope
        FROM usage_events AS old INDEXED BY usage_live_legacy_fingerprint
        JOIN (SELECT ?11 AS metadata_json,?12 AS provider,?13 AS qualified_model,?14 AS model_fallback) AS target
        WHERE old.fingerprint=?1 AND old.tool=?2 AND old.source_event_id IS NULL
          AND old.legacy_import IS NOT NULL AND old.superseded_by IS NULL
          AND NOT EXISTS(SELECT 1 FROM current_keys WHERE current_keys.event_key=old.event_key)
          AND (?3 IS NULL OR json_extract(old.metadata_json,'$.sourcePath') IS NULL
            OR json_extract(old.metadata_json,'$.sourcePath') IS ?4
            OR (?5 IS NOT NULL AND old.legacy_scope IS ?6))
          AND NOT EXISTS(SELECT 1 FROM usage_events AS matched
            WHERE matched.legacy_import IS NOT NULL AND matched.superseded_by IN (?7,?8))
          AND NOT (\(legacyCoverageConflictSQL))
        ORDER BY CASE WHEN ?9 IS NOT NULL AND json_extract(old.metadata_json,'$.sourcePath') IS ?10
          THEN 0 ELSE 1 END,active_order,event_key LIMIT 1
        """

    static let legacyCoverageRepairCandidatesSQL = """
        SELECT old.event_key FROM usage_events AS old INDEXED BY usage_retired_markers
        JOIN usage_events AS target
          ON target.event_key=substr(old.superseded_by,length('legacy-covered-event:')+1)
        WHERE old.superseded_by GLOB 'legacy-covered-event:*'
          AND old.legacy_import IS NOT NULL AND old.source_event_id IS NULL
          AND target.source_event_id IS NOT NULL AND old.tool=target.tool
          AND old.fingerprint=target.fingerprint AND old.event_date=target.event_date
          AND old.input_tokens=target.input_tokens AND old.output_tokens=target.output_tokens
          AND old.cache_tokens=target.cache_tokens AND old.total_tokens=target.total_tokens
          AND (\(legacyCoverageConflictSQL))
        """

    static func repairLegacyCoverage(at url: URL) throws -> Bool {
        guard FileManager.default.fileExists(atPath: url.path) else { return false }
        return try withDatabase(url, writing: true) { database, deadline in
            try Task.checkCancellation()
            let candidate = try prepare(database, legacyCoverageRepairCandidatesSQL + " LIMIT 1")
            let result = sqlite3_step(candidate)
            sqlite3_finalize(candidate)
            guard result == SQLITE_ROW || result == SQLITE_DONE else {
                try Task.checkCancellation()
                throw databaseError(database)
            }
            if result == SQLITE_DONE { return false }
            try execute(database, "BEGIN IMMEDIATE")
            var committed = false
            defer { if !committed { rollback(database) } }
            try execute(database, """
                UPDATE usage_events SET superseded_by=NULL
                WHERE event_key IN (\(legacyCoverageRepairCandidatesSQL))
                """)
            let changed = sqlite3_changes(database) > 0
            try validateTotals(database, deadline: deadline)
            try Task.checkCancellation()
            try execute(database, "COMMIT")
            committed = true
            if changed {
                AppLog.cache.warning("Cobertura legada com contexto divergente corrigida; registros preservados")
            }
            return changed
        }
    }

    static func coverAnonymousLegacy(
        _ database: OpaquePointer, candidate: OpaquePointer, retire: OpaquePointer,
        event: TokenEvent, identity: UsageArchiveWriter.EventIdentity
    ) throws {
        let key = identity.key
        let fingerprint = identity.fingerprint
        let path = event.metadata?.sourcePath
        let scope = event.tool == .codex ? UsageIdentity.rolloutID(path) : nil
        let covered = "legacy-covered-event:" + key
        let unverified = "unverified-legacy-overlap:" + key
        reset(candidate)
        for (index, value) in [
            fingerprint, event.tool.rawValue, path, path, scope, scope,
            covered, unverified, path, path
        ].enumerated() {
            bindText(candidate, Int32(index + 1), value)
        }
        bindText(candidate, 11, try event.metadata.map { try jsonString($0, encoder: JSONEncoder()) })
        bindText(candidate, 12, event.provider)
        bindText(candidate, 13, event.qualifiedModel)
        if let fallback = event.modelFallback {
            sqlite3_bind_int(candidate, 14, fallback ? 1 : 0)
        } else {
            sqlite3_bind_null(candidate, 14)
        }
        let result = sqlite3_step(candidate)
        if result == SQLITE_DONE { return }
        guard result == SQLITE_ROW, let oldKey = text(candidate, 0) else { throw databaseError(database) }
        let oldPath = text(candidate, 1)
        let sameProducer = path != nil && (path == oldPath || scope != nil && scope == text(candidate, 2))
        reset(candidate)
        reset(retire)
        bindText(retire, 1, sameProducer ? covered : unverified)
        bindText(retire, 2, oldKey)
        try stepDone(database, retire)
    }

    static func storeLegacyContent(_ database: OpaquePointer, path: String, stamp: String, content: Data)
        throws {
        let statement = try prepare(
            database, "INSERT OR IGNORE INTO usage_legacy_snapshots(path,stamp,content) VALUES(?,?,?)")
        defer { sqlite3_finalize(statement) }
        bindText(statement, 1, path)
        bindText(statement, 2, stamp)
        let result = content.isEmpty ? sqlite3_bind_zeroblob(statement, 3, 0) : content.withUnsafeBytes {
            sqlite3_bind_blob(statement, 3, $0.baseAddress, Int32($0.count), transient)
        }
        guard result == SQLITE_OK else { throw databaseError(database) }
        try stepDone(database, statement)
    }

    static func preserveLegacyConflict(
        _ database: OpaquePointer, path: String, identity: UsageArchiveWriter.EventIdentity,
        event: TokenEvent, encoder: JSONEncoder
    ) throws -> Bool {
        let key = identity.key
        let fingerprint = identity.fingerprint
        let existing = try prepare(database, "SELECT fingerprint FROM usage_events WHERE event_key=?")
        defer { sqlite3_finalize(existing) }
        bindText(existing, 1, key)
        let result = sqlite3_step(existing)
        if result == SQLITE_DONE { return false }
        guard result == SQLITE_ROW else { throw databaseError(database) }
        guard text(existing, 0) != fingerprint else { return false }
        let statement = try prepare(
            database, "INSERT OR IGNORE INTO usage_legacy_conflicts VALUES(?,?,?,?,?)")
        defer { sqlite3_finalize(statement) }
        bindText(statement, 1, path)
        bindText(statement, 2, key)
        bindText(statement, 3, fingerprint)
        let data = try encoder.encode(event)
        _ = data.withUnsafeBytes {
            sqlite3_bind_blob(
                statement, 4, $0.baseAddress, Int32($0.count),
                unsafeBitCast(-1, to: sqlite3_destructor_type.self))
        }
        bindText(
            statement, 5,
            "Registro legado com identidade divergente preservado fora dos totais; consumo adicional nao confirmado."
        )
        try stepDone(database, statement)
        return true
    }

    static func reconcileLegacyScopes(_ database: OpaquePointer) throws {
        // Cada cache conserva sua representacao; comparar somatorios por sessao.
        try execute(
            database,
            """
            CREATE TEMP TABLE legacy_scope_coverage AS
            WITH older AS (
              SELECT legacy_import,legacy_scope,SUM(input_tokens) AS i,SUM(output_tokens) AS o,
                SUM(cache_tokens) AS c,SUM(total_tokens) AS t
              FROM usage_events WHERE legacy_import IS NOT NULL AND legacy_scope IS NOT NULL
              GROUP BY legacy_import,legacy_scope
            ), current AS (
              SELECT legacy_scope,SUM(input_tokens) AS i,SUM(output_tokens) AS o,
                SUM(cache_tokens) AS c,SUM(total_tokens) AS t
              FROM usage_events WHERE legacy_import IS NULL AND legacy_scope IS NOT NULL
                AND superseded_by IS NULL GROUP BY legacy_scope
            )
            SELECT older.legacy_import,older.legacy_scope,
              CASE WHEN older.i=current.i AND older.o=current.o AND older.c=current.c AND older.t=current.t
                THEN 'legacy-covered-rollout:' ELSE 'unverified-legacy-rollout:' END || older.legacy_scope AS marker
            FROM older JOIN current USING(legacy_scope);
            CREATE UNIQUE INDEX legacy_scope_coverage_index ON legacy_scope_coverage(legacy_import,legacy_scope);
            UPDATE usage_events SET superseded_by=(
              SELECT marker FROM legacy_scope_coverage
              WHERE legacy_scope_coverage.legacy_import=usage_events.legacy_import
                AND legacy_scope_coverage.legacy_scope=usage_events.legacy_scope)
            WHERE legacy_import IS NOT NULL AND EXISTS(
              SELECT 1 FROM legacy_scope_coverage
              WHERE legacy_scope_coverage.legacy_import=usage_events.legacy_import
                AND legacy_scope_coverage.legacy_scope=usage_events.legacy_scope);
            """)
    }
}
