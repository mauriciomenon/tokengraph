import Foundation
import SQLite3

final class UsageArchiveWriter {
    let database: OpaquePointer
    let deadline: ContinuousClock.Instant
    let snapshot: UsageSnapshot
    let options: UsageArchive.WriteOptions
    let latest: Bool
    let generation: String
    let encoder = JSONEncoder()
    let decoder = JSONDecoder()
    var resources: [OpaquePointer] = []
    var enrich: OpaquePointer!
    var insert: OpaquePointer!
    var current: OpaquePointer?
    var nativeCandidate: OpaquePointer?
    var retiredSourceOverlap: OpaquePointer?
    var promote: OpaquePointer!
    var coverLegacy: OpaquePointer?
    var retireAnonymousLegacy: OpaquePointer?
    var supersede: OpaquePointer!
    var anonymousPlan: [Int: EventIdentity] = [:]
    var normalizedModels: [String: String] = [:]
    var identities: [String: String] = [:]
    var replacements: [Replacement] = []
    var legacyReplacements: [LegacyReplacement] = []
    var duplicateIdentities = false
    /// Posicoes do snapshot reaproveitadas do banco (`reuseArchivedSpans`).
    var reused = IndexSet()
    var anonymousTools: Set<ToolID>?
    /// Chave de `active_order` de cada posicao do snapshot (`UsageArchive.orderKeys`).
    lazy var orderKeys: [Int64] = UsageArchive.orderKeys(for: snapshot.events)
    var legacyRetirements: [(key: String, scope: String)] = []
    var modernRepresentation: Bool { options.legacyImport == nil || snapshot.version >= 8 }
    var legacyImport: (String, FileStamp)? { options.legacyImport }

    struct Replacement {
        let key: String
        let tool: String
        let replaced: String
    }
    struct LegacyReplacement {
        let key: String
        let tool: String
        let path: String?
        let fingerprint: String
        var exactSourcePath = false
    }

    init(
        database: OpaquePointer, deadline: ContinuousClock.Instant,
        snapshot: UsageSnapshot, options: UsageArchive.WriteOptions
    ) throws {
        self.database = database
        self.deadline = deadline
        self.snapshot = snapshot
        self.options = options
        let previous = try UsageArchive.descriptor(database)
        let previousSnapshot = try previous.map { try UsageArchive.decodeDescriptor($0.0) }
        let origin = try UsageArchive.prepare(database, "SELECT legacy_source FROM import_state WHERE id=1")
        defer { sqlite3_finalize(origin) }
        let originStep = sqlite3_step(origin)
        guard originStep == SQLITE_ROW || originStep == SQLITE_DONE else {
            throw UsageArchive.databaseError(database)
        }
        let previousLegacy = originStep == SQLITE_ROW ? UsageArchive.text(origin, 0) : nil
        latest = !options.legacyReplay && (
            previousSnapshot.map {
                if options.legacyImport != nil, previousLegacy == nil { return false }
                if options.legacyImport != nil, snapshot.version < 8, $0.version >= 8 { return false }
                return options.legacyImport == nil && previousLegacy != nil || snapshot.savedAt >= $0.savedAt
            } ?? true)
        generation = previous?.1 ?? UUID().uuidString
        encoder.outputFormatting = [.sortedKeys]
    }

    deinit { resources.forEach { sqlite3_finalize($0) } }

    func prepareOwned(_ sql: String) throws -> OpaquePointer {
        let statement = try UsageArchive.prepare(database, sql)
        resources.append(statement)
        return statement
    }

    func prepareStatements() throws {
        try UsageArchive.execute(
            database,
            """
            CREATE TEMP TABLE current_keys(
                event_key TEXT PRIMARY KEY,reconciled_residual INTEGER NOT NULL)
            """)
        let clearLegacy = modernRepresentation ? "NULL" : "usage_events.legacy_import"
        enrich = try prepareOwned(
            """
            UPDATE usage_events SET
              provider=COALESCE(provider,?),qualified_model=COALESCE(qualified_model,?),
              model_fallback=COALESCE(model_fallback,?),
              metadata_json=CASE WHEN ? IS NULL THEN metadata_json
                WHEN json_extract(metadata_json,'$.rawUsageJSON') IS json_extract(?,'$.rawUsageJSON')
                THEN json_patch(?,COALESCE(metadata_json,'{}'))
                WHEN json_valid(json_extract(metadata_json,'$.rawUsageJSON'))
                  AND json_valid(json_extract(?,'$.rawUsageJSON'))
                THEN json_set(json_patch(?,COALESCE(metadata_json,'{}')),
                  '$.sourceUsageJSON',COALESCE(json_extract(metadata_json,'$.sourceUsageJSON'),
                    json_extract(metadata_json,'$.rawUsageJSON')),'$.rawUsageJSON',
                  tg_raw_usage_merge(json_extract(?,'$.rawUsageJSON'),
                json_extract(metadata_json,'$.rawUsageJSON')) || '')
                ELSE json_patch(?,COALESCE(metadata_json,'{}')) END
            WHERE event_key=? AND fingerprint=?
            RETURNING \(UsageArchive.eventColumns)
            """)
        insert = try prepareOwned(insertionSQL)
        let planAnonymous = latest || legacyImport != nil || snapshot.events.contains { $0.sourceEventID == nil }
        current = planAnonymous ? try prepareOwned("INSERT INTO current_keys VALUES(?,?) ON CONFLICT DO UPDATE "
                + "SET reconciled_residual=excluded.reconciled_residual WHERE "
                + "current_keys.reconciled_residual IS NOT excluded.reconciled_residual") : nil
        nativeCandidate = planAnonymous ? try prepareOwned(Self.nativeCandidateSQL) : nil
        retiredSourceOverlap = legacyImport != nil ? try prepareOwned(Self.retiredSourceOverlapSQL) : nil
        promote = try prepareOwned(
            """
            UPDATE usage_events SET event_key=?,legacy_import=\(clearLegacy)
              WHERE event_key=? AND source_event_id IS NULL AND legacy_import IS NULL
                AND superseded_by IS NULL
            """)
        coverLegacy = legacyImport == nil ? try prepareOwned(UsageArchive.anonymousLegacyCandidateSQL) : nil
        retireAnonymousLegacy =
            legacyImport == nil
            ? try prepareOwned(
                "UPDATE usage_events SET superseded_by=? WHERE event_key=? AND legacy_import IS NOT NULL")
            : nil
        supersede = try prepareOwned(
            """
            UPDATE usage_events SET superseded_by=?
            WHERE tool=? AND source_event_id=? AND event_key!=? AND superseded_by IS NOT ?
                AND NOT EXISTS(SELECT 1 FROM current_keys
                WHERE current_keys.event_key=usage_events.event_key AND reconciled_residual=1)
            """)
    }
}
