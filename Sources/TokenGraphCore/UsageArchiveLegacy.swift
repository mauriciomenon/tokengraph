import Foundation
import SQLite3

extension UsageArchive {
    static let anonymousLegacyCandidateSQL = """
        SELECT event_key,json_extract(metadata_json,'$.sourcePath'),legacy_scope
        FROM usage_events AS old INDEXED BY usage_live_legacy_fingerprint
        WHERE old.fingerprint=? AND old.tool=? AND old.source_event_id IS NULL
          AND old.legacy_import IS NOT NULL AND old.superseded_by IS NULL
          AND NOT EXISTS(SELECT 1 FROM current_keys WHERE current_keys.event_key=old.event_key)
          AND (? IS NULL OR json_extract(old.metadata_json,'$.sourcePath') IS NULL
            OR json_extract(old.metadata_json,'$.sourcePath') IS ?
            OR (? IS NOT NULL AND old.legacy_scope IS ?))
          AND NOT EXISTS(SELECT 1 FROM usage_events AS matched
            WHERE matched.legacy_import IS NOT NULL AND matched.superseded_by IN (?,?))
        ORDER BY CASE WHEN ? IS NOT NULL AND json_extract(metadata_json,'$.sourcePath') IS ?
          THEN 0 ELSE 1 END,active_order,event_key LIMIT 1
        """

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
