import Foundation
import SQLite3
import Darwin

/// Historico transacional separado do indice das fontes que ainda existem.
enum UsageArchive {
    enum Failure: LocalizedError {
        case sqlite(String)
        case schema(Int32)
        case invalidEvent
        case duplicateIdentity(ToolID)
        case corrupt(String)
        var errorDescription: String? {
            switch self {
            case .sqlite(let detail): "Historico SQLite: \(detail)"
            case .schema(let version): "Versao do historico nao suportada: \(version)"
            case .invalidEvent: "Evento de uso invalido no historico"
            case .duplicateIdentity(let tool): "Identidade duplicada com consumo divergente: \(tool.rawValue)"
            case .corrupt(let detail): "Historico SQLite corrompido: \(detail)"
            }
        }
    }

    private static let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
    private static let eventColumns = """
        reference_date,tool,model,input_tokens,output_tokens,cache_tokens,total_tokens,
        provider,qualified_model,model_fallback,source_event_id,metadata_json
        """

    static func isCorruption(_ error: Error) -> Bool {
        if let decoding = error as? DecodingError {
            if case .dataCorrupted(let context) = decoding { return context.codingPath.isEmpty }
            return true
        }
        guard let failure = error as? Failure else { return false }
        switch failure {
        case .corrupt, .invalidEvent: return true
        case .sqlite, .schema, .duplicateIdentity: return false
        }
    }

    static func legacyImports(at url: URL) throws -> [String: FileStamp] {
        guard FileManager.default.fileExists(atPath: url.path) else { return [:] }
        return try withDatabase(url, writing: false) { db, _ in
            let exists = try prepare(db, "SELECT 1 FROM sqlite_master WHERE name='usage_legacy_imports'")
            defer { sqlite3_finalize(exists) }
            let result = sqlite3_step(exists)
            if result == SQLITE_DONE { return [:] }
            guard result == SQLITE_ROW else { throw databaseError(db) }
            let statement = try prepare(db, "SELECT path,stamp FROM usage_legacy_imports")
            defer { sqlite3_finalize(statement) }
            var imports: [String: FileStamp] = [:]
            while true {
                try Task.checkCancellation()
                let step = sqlite3_step(statement)
                if step == SQLITE_DONE { return imports }
                guard step == SQLITE_ROW, let path = text(statement, 0), let stamp = text(statement, 1) else {
                    throw databaseError(db)
                }
                imports[path] = try JSONDecoder().decode(FileStamp.self, from: Data(stamp.utf8))
            }
        }
    }

    static func legacyWarnings(at url: URL) throws -> [String] {
        guard FileManager.default.fileExists(atPath: url.path) else { return [] }
        return try withDatabase(url, writing: false) { db, _ in
            var queries: [String] = []
            if try columns(db, table: "usage_legacy_imports").contains("warning") {
                queries.append("SELECT warning FROM usage_legacy_imports WHERE warning IS NOT NULL")
            }
            if try columns(db, table: "usage_legacy_failures").contains("detail") {
                queries.append("SELECT detail FROM usage_legacy_failures")
            }
            queries.append("SELECT 'Representacao legada sem identidade ou cobertura demonstrada: registros preservados fora dos totais; consumo adicional nao confirmado.' WHERE EXISTS(SELECT 1 FROM usage_events WHERE superseded_by GLOB 'unverified-legacy-*')")
            if try columns(db, table: "usage_legacy_conflicts").contains("diagnostic") {
                queries.append("SELECT diagnostic FROM usage_legacy_conflicts")
            }
            guard !queries.isEmpty else { return [] }
            let statement = try prepare(db, queries.joined(separator: " UNION "))
            defer { sqlite3_finalize(statement) }
            var warnings: [String] = []
            while true {
                try Task.checkCancellation()
                let result = sqlite3_step(statement)
                if result == SQLITE_DONE { return warnings }
                guard result == SQLITE_ROW, let warning = text(statement, 0) else { throw databaseError(db) }
                warnings.append(warning)
            }
        }
    }

    static func recordLegacyFailure(path: String, detail: String, at url: URL,
                                    stamp: FileStamp? = nil, content: Data? = nil) throws {
        guard content == nil || stamp != nil else { throw Failure.sqlite("Conteudo legado sem identificacao de arquivo") }
        guard content.map({ $0.count <= Int(Int32.max) }) ?? true else {
            throw Failure.sqlite("Cache legado excede limite de armazenamento SQLite")
        }
        try withDatabase(url, writing: true) { db, _ in
            try execute(db, "BEGIN IMMEDIATE")
            var committed = false
            defer { if !committed { rollback(db) } }
            let statement = try prepare(db, "INSERT INTO usage_legacy_failures VALUES(?,?) ON CONFLICT(path) DO UPDATE SET detail=excluded.detail")
            defer { sqlite3_finalize(statement) }
            bindText(statement, 1, path)
            bindText(statement, 2, detail)
            try stepDone(db, statement)
            if let content, let stamp {
                let encoder = JSONEncoder()
                encoder.outputFormatting = [.sortedKeys]
                try storeLegacyContent(db, path: path,
                    stamp: String(decoding: try encoder.encode(stamp), as: UTF8.self), content: content)
            }
            try Task.checkCancellation()
            try execute(db, "COMMIT")
            committed = true
        }
    }

    static func clearLegacyFailure(path: String, at url: URL) throws {
        try withDatabase(url, writing: true) { db, _ in
            let statement = try prepare(db, "DELETE FROM usage_legacy_failures WHERE path=?")
            defer { sqlite3_finalize(statement) }
            bindText(statement, 1, path)
            try stepDone(db, statement)
        }
    }

    static func hasLegacyFailure(path: String, at url: URL) throws -> Bool {
        guard FileManager.default.fileExists(atPath: url.path) else { return false }
        return try withDatabase(url, writing: false) { db, _ in
            guard try columns(db, table: "usage_legacy_failures").contains("path") else { return false }
            let statement = try prepare(db, "SELECT 1 FROM usage_legacy_failures WHERE path=?")
            defer { sqlite3_finalize(statement) }
            bindText(statement, 1, path)
            let result = sqlite3_step(statement)
            guard result == SQLITE_ROW || result == SQLITE_DONE else { throw databaseError(db) }
            return result == SQLITE_ROW
        }
    }

    private static func enrichUnknown(_ db: OpaquePointer, statement: OpaquePointer, event: TokenEvent,
                                      key: String, fingerprint: String, encoder: JSONEncoder) throws {
        reset(statement)
        bindText(statement, 1, event.provider)
        bindText(statement, 2, event.qualifiedModel)
        if let fallback = event.modelFallback { sqlite3_bind_int(statement, 3, fallback ? 1 : 0) }
        else { sqlite3_bind_null(statement, 3) }
        let metadata = try event.metadata.map { String(decoding: try encoder.encode($0), as: UTF8.self) }
        for index in 4...8 { bindText(statement, Int32(index), metadata) }
        bindText(statement, 9, key)
        bindText(statement, 10, fingerprint)
        try stepDone(db, statement)
    }

    static func load(at url: URL) throws -> UsageSnapshot? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        return try withDatabase(url, writing: false) { db, deadline in
            try execute(db, "BEGIN")
            defer { rollback(db) }
            guard let descriptor = try descriptor(db) else { return nil }
            var snapshot = try decodeDescriptor(descriptor.0)
            snapshot.events = try readEvents(db, sql: """
                SELECT \(eventColumns) FROM usage_events WHERE active_generation=? ORDER BY active_order
                """, bind: descriptor.1, deadline: deadline)
            return snapshot
        }
    }

    static func events(at url: URL, tools: Set<ToolID>? = nil, excludingLegacy: Bool = false) throws -> [TokenEvent] {
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw Failure.sqlite("Arquivo historico ausente")
        }
        if tools?.isEmpty == true { return [] }
        let selected = tools?.map(\.rawValue).sorted() ?? []
        let parameters = Array(repeating: "?", count: selected.count).joined(separator: ",")
        let filter = selected.isEmpty ? "" : " AND tool IN (\(parameters))"
        return try withDatabase(url, writing: false) { db, deadline in
            let legacyFilter: String
            if excludingLegacy, try columns(db, table: "usage_events").contains("legacy_import") {
                if try columns(db, table: "usage_legacy_imports").contains("snapshot") {
                    legacyFilter = " " + """
                        AND (legacy_import IS NULL OR legacy_import IN(
                          SELECT path FROM usage_legacy_imports
                          WHERE json_extract(CAST(snapshot AS TEXT),'$.version')>=8))
                        """
                } else { legacyFilter = " AND legacy_import IS NULL" }
            } else { legacyFilter = "" }
            return try readEvents(db, sql: """
                SELECT \(eventColumns) FROM usage_events
                WHERE superseded_by IS NULL\(filter)\(legacyFilter) ORDER BY tool,event_date,event_key
                """, bindings: selected, deadline: deadline)
        }
    }

    static func save(_ snapshot: UsageSnapshot, at url: URL, beforeCommit: (() throws -> Void)? = nil,
                     legacyImport: (String, FileStamp)? = nil, retiredLegacyScopes: Set<String> = [],
                     unverifiedLegacyScopes: Set<String> = [], legacyWarning: String? = nil,
                     unverifiedLegacyFingerprints: Set<String> = [], legacyContent: Data? = nil) throws {
        try Task.checkCancellation()
        guard legacyContent == nil || legacyImport != nil else {
            throw Failure.sqlite("Conteudo legado sem identidade de origem")
        }
        guard legacyContent.map({ $0.count <= Int(Int32.max) }) ?? true else {
            throw Failure.sqlite("Cache legado excede limite de armazenamento SQLite")
        }
        try withDatabase(url, writing: true) { db, deadline in
            try execute(db, "BEGIN IMMEDIATE")
            var committed = false
            defer { if !committed { rollback(db) } }
            let previous = try descriptor(db)
            let previousSnapshot = try previous.map { try decodeDescriptor($0.0) }
            let origin = try prepare(db, "SELECT legacy_source FROM import_state WHERE id=1")
            defer { sqlite3_finalize(origin) }
            let originStep = sqlite3_step(origin)
            guard originStep == SQLITE_ROW || originStep == SQLITE_DONE else { throw databaseError(db) }
            let previousLegacy = originStep == SQLITE_ROW ? text(origin, 0) : nil
            let latest = previousSnapshot.map {
                if legacyImport != nil, previousLegacy == nil { return false }
                if legacyImport != nil, snapshot.version < 8, $0.version >= 8 { return false }
                return legacyImport == nil && previousLegacy != nil || snapshot.savedAt >= $0.savedAt
            } ?? true
            let generation = previous?.1 ?? UUID().uuidString
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            try execute(db, """
                CREATE TEMP TABLE current_keys(
                    event_key TEXT PRIMARY KEY,reconciled_residual INTEGER NOT NULL)
                """)
            let mergedMetadata = """
                CASE WHEN excluded.metadata_json IS NULL THEN usage_events.metadata_json
                WHEN json_valid(json_extract(usage_events.metadata_json,'$.rawUsageJSON'))
                  AND json_valid(json_extract(excluded.metadata_json,'$.rawUsageJSON'))
                THEN json_set(json_patch(COALESCE(usage_events.metadata_json,'{}'),excluded.metadata_json),
                    '$.rawUsageJSON',json_patch(json_extract(usage_events.metadata_json,'$.rawUsageJSON'),
                    json_extract(excluded.metadata_json,'$.rawUsageJSON')) || '')
                ELSE json_patch(COALESCE(usage_events.metadata_json,'{}'),excluded.metadata_json) END
                """
            let modernRepresentation = legacyImport == nil || snapshot.version >= 8
            let clearLegacy = modernRepresentation ? "NULL" : "usage_events.legacy_import"
            let enrich = try prepare(db, """
                UPDATE usage_events SET
                  provider=COALESCE(provider,?),qualified_model=COALESCE(qualified_model,?),
                  model_fallback=COALESCE(model_fallback,?),
                  metadata_json=CASE WHEN ? IS NULL THEN metadata_json
                    WHEN json_valid(json_extract(metadata_json,'$.rawUsageJSON'))
                      AND json_valid(json_extract(?,'$.rawUsageJSON'))
                    THEN json_set(json_patch(?,COALESCE(metadata_json,'{}')),'$.rawUsageJSON',
                      json_patch(json_extract(?,'$.rawUsageJSON'),
                        json_extract(metadata_json,'$.rawUsageJSON')) || '')
                    ELSE json_patch(?,COALESCE(metadata_json,'{}')) END
                WHERE event_key=? AND fingerprint=?
                """)
            defer { sqlite3_finalize(enrich) }
            let sql = """
                INSERT INTO usage_events(event_key,fingerprint,event_date,tool,model,input_tokens,output_tokens,
                  cache_tokens,total_tokens,provider,qualified_model,model_fallback,source_event_id,
                  metadata_json,active_generation,active_order,reference_date,legacy_import,legacy_scope)
                VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)
                ON CONFLICT(event_key) DO UPDATE SET
                  fingerprint=excluded.fingerprint,event_date=excluded.event_date,
                  reference_date=excluded.reference_date,model=excluded.model,
                  input_tokens=excluded.input_tokens,output_tokens=excluded.output_tokens,
                  cache_tokens=excluded.cache_tokens,total_tokens=excluded.total_tokens,
                  provider=COALESCE(excluded.provider,usage_events.provider),source_event_id=excluded.source_event_id,
                  qualified_model=COALESCE(excluded.qualified_model,usage_events.qualified_model),
                  model_fallback=COALESCE(excluded.model_fallback,usage_events.model_fallback),
                  metadata_json=(\(mergedMetadata)),
                  legacy_import=\(clearLegacy),
                  legacy_scope=COALESCE(excluded.legacy_scope,usage_events.legacy_scope),
                  active_generation=excluded.active_generation,active_order=excluded.active_order,
                  superseded_by=CASE WHEN (\(modernRepresentation ? 1 : 0)=1 AND usage_events.legacy_import IS NOT NULL)
                    OR json_extract(excluded.metadata_json,'$.reconciledResidual')=1
                    THEN NULL ELSE usage_events.superseded_by END
                WHERE ? AND (usage_events.fingerprint != excluded.fingerprint
                  OR usage_events.model IS NOT excluded.model
                  OR (excluded.provider IS NOT NULL AND usage_events.provider IS NOT excluded.provider)
                  OR (excluded.qualified_model IS NOT NULL
                    AND usage_events.qualified_model IS NOT excluded.qualified_model)
                  OR (excluded.model_fallback IS NOT NULL
                    AND usage_events.model_fallback IS NOT excluded.model_fallback)
                  OR usage_events.source_event_id IS NOT excluded.source_event_id
                  OR usage_events.metadata_json IS NOT (\(mergedMetadata))
                  OR usage_events.active_generation != excluded.active_generation
                  OR usage_events.active_order != excluded.active_order
                  OR (\(modernRepresentation ? 1 : 0)=1 AND usage_events.legacy_import IS NOT NULL)
                  OR (json_extract(excluded.metadata_json,'$.reconciledResidual')=1
                    AND usage_events.superseded_by IS NOT NULL))
                """
            let insert = try prepare(db, sql)
            let current = latest ? try prepare(db, "INSERT OR IGNORE INTO current_keys VALUES(?,?)") : nil
            let promote = try prepare(db, """
                UPDATE usage_events SET event_key=?,legacy_import=\(clearLegacy)
                  WHERE event_key=? AND source_event_id IS NULL AND legacy_import IS NULL
                """)
            let redundant = try prepare(db, """
                DELETE FROM usage_events WHERE event_key=? AND source_event_id IS NULL AND legacy_import IS NULL
                    AND EXISTS(SELECT 1 FROM usage_events WHERE event_key=?)
                """)
            let coverLegacy = legacyImport == nil ? try prepare(db, anonymousLegacyCandidateSQL) : nil
            let retireAnonymousLegacy = legacyImport == nil ? try prepare(db,
                "UPDATE usage_events SET superseded_by=? WHERE event_key=? AND legacy_import IS NOT NULL") : nil
            let supersede = try prepare(db, """
                UPDATE usage_events SET superseded_by=?
                WHERE tool=? AND source_event_id=? AND event_key!=? AND superseded_by IS NOT ?
                    AND NOT EXISTS(SELECT 1 FROM current_keys
                        WHERE current_keys.event_key=usage_events.event_key AND reconciled_residual=1)
                """)
            defer {
                sqlite3_finalize(insert)
                sqlite3_finalize(current)
                sqlite3_finalize(promote)
                sqlite3_finalize(redundant)
                sqlite3_finalize(coverLegacy)
                sqlite3_finalize(retireAnonymousLegacy)
                sqlite3_finalize(supersede)
            }
            var occurrences: [String: Int] = [:]
            var normalizedModels: [String: String] = [:]
            var identities: [String: String] = [:]
            var replacements: [(String, String, String)] = []
            var legacyReplacements: [(key: String, tool: String, path: String?, fingerprint: String)] = []
            var duplicateIdentities = false
            var legacyRetirements: [(key: String, scope: String)] = []
            for (order, event) in snapshot.events.enumerated() {
                try Task.checkCancellation()
                guard ContinuousClock.now < deadline else { throw Failure.sqlite("Tempo limite ao gravar historico") }
                guard event.input >= 0, event.output >= 0, event.cache >= 0, event.total >= 0,
                      event.date.timeIntervalSince1970.isFinite,
                      event.date >= Date.distantPast, event.date <= Date.distantFuture else {
                    throw Failure.invalidEvent
                }
                let normalized = normalizedModels[event.model] ?? Aggregation.normalizedModel(event.model)
                normalizedModels[event.model] = normalized
                let fingerprint = try UsageIdentity.fingerprint(event, normalizedModel: normalized)
                let identifiedKey = event.sourceEventID.map { "\(event.tool.rawValue):id:\($0)" }
                if let key = identifiedKey, let earlier = identities[key] {
                    guard earlier == fingerprint else {
                        throw Failure.duplicateIdentity(event.tool)
                    }
                    try enrichUnknown(db, statement: enrich, event: event, key: key,
                                      fingerprint: fingerprint, encoder: encoder)
                    duplicateIdentities = true
                    continue
                }
                if let legacyImport, let identifiedKey,
                   try preserveLegacyConflict(db, path: legacyImport.0, key: identifiedKey,
                                              fingerprint: fingerprint, event: event, encoder: encoder) {
                    identities[identifiedKey] = fingerprint
                    continue
                }
                let ordinal = occurrences[fingerprint, default: 0]
                occurrences[fingerprint] = ordinal + 1
                let anonymousKey = "\(event.tool.rawValue):hash:\(fingerprint):\(ordinal)"
                let key = identifiedKey ?? anonymousKey
                if identifiedKey != nil {
                    identities[key] = fingerprint
                    if let coverLegacy, let retireAnonymousLegacy {
                        try coverAnonymousLegacy(db, candidate: coverLegacy, retire: retireAnonymousLegacy,
                                                 event: event, fingerprint: fingerprint, key: key)
                    }
                    if latest {
                        reset(redundant)
                        bindText(redundant, 1, anonymousKey)
                        bindText(redundant, 2, key)
                        try stepDone(db, redundant)
                        reset(promote)
                        bindText(promote, 1, key)
                        bindText(promote, 2, anonymousKey)
                        try stepDone(db, promote)
                    }
                }
                reset(insert)
                bindText(insert, 1, key)
                bindText(insert, 2, fingerprint)
                sqlite3_bind_double(insert, 3, event.date.timeIntervalSince1970)
                bindText(insert, 4, event.tool.rawValue)
                bindText(insert, 5, event.model)
                sqlite3_bind_int64(insert, 6, Int64(event.input))
                sqlite3_bind_int64(insert, 7, Int64(event.output))
                sqlite3_bind_int64(insert, 8, Int64(event.cache))
                sqlite3_bind_int64(insert, 9, Int64(event.total))
                bindText(insert, 10, event.provider)
                bindText(insert, 11, event.qualifiedModel)
                if let fallback = event.modelFallback { sqlite3_bind_int(insert, 12, fallback ? 1 : 0) }
                else { sqlite3_bind_null(insert, 12) }
                bindText(insert, 13, event.sourceEventID)
                bindText(insert, 14, try event.metadata.map { String(decoding: try encoder.encode($0), as: UTF8.self) })
                bindText(insert, 15, latest ? generation : "historical")
                sqlite3_bind_int64(insert, 16, Int64(order))
                sqlite3_bind_double(insert, 17, event.date.timeIntervalSinceReferenceDate)
                let legacyTag = legacyImport?.0
                bindText(insert, 18, legacyTag)
                bindText(insert, 19, event.tool == .codex ? UsageIdentity.rolloutID(event.metadata?.sourcePath) : nil)
                sqlite3_bind_int(insert, 20, latest ? 1 : 0)
                try stepDone(db, insert)
                if legacyTag != nil, let scope = UsageIdentity.rolloutID(event.metadata?.sourcePath),
                   retiredLegacyScopes.contains(scope) || unverifiedLegacyScopes.contains(scope) {
                    let marker = unverifiedLegacyScopes.contains(scope)
                        ? "unverified-legacy-rollout:" : "legacy-covered-rollout:"
                    legacyRetirements.append((key, marker + scope))
                } else if legacyTag != nil, unverifiedLegacyFingerprints.contains(fingerprint) {
                    legacyRetirements.append((key, "unverified-legacy-overlap:" + fingerprint))
                }
                if !latest {
                    try enrichUnknown(db, statement: enrich, event: event, key: key,
                                      fingerprint: fingerprint, encoder: encoder)
                }
                if let current {
                    reset(current)
                    bindText(current, 1, key)
                    sqlite3_bind_int(current, 2, event.metadata?.reconciledResidual == true ? 1 : 0)
                    try stepDone(db, current)
                }
                if latest {
                    for oldFingerprint in event.metadata?.supersededLegacyFingerprints ?? []
                        where oldFingerprint != fingerprint {
                        legacyReplacements.append((key, event.tool.rawValue, event.metadata?.sourcePath, oldFingerprint))
                    }
                    for replaced in event.metadata?.supersededSourceEventIDs ?? []
                        where replaced != event.sourceEventID {
                        replacements.append((key, event.tool.rawValue, replaced))
                    }
                }
            }
            if !legacyRetirements.isEmpty {
                let retire = try prepare(db, """
                    UPDATE usage_events SET superseded_by=?
                    WHERE event_key=? AND legacy_import IS NOT NULL
                    """)
                defer { sqlite3_finalize(retire) }
                for (key, marker) in legacyRetirements {
                    try Task.checkCancellation()
                    reset(retire)
                    bindText(retire, 1, marker)
                    bindText(retire, 2, key)
                    try stepDone(db, retire)
                }
            }
            for (key, tool, replaced) in replacements {
                try Task.checkCancellation()
                reset(supersede)
                bindText(supersede, 1, key)
                bindText(supersede, 2, tool)
                bindText(supersede, 3, replaced)
                bindText(supersede, 4, key)
                bindText(supersede, 5, key)
                try stepDone(db, supersede)
            }
            if !legacyReplacements.isEmpty {
                let legacy = try prepare(db, """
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
                    reset(legacy)
                    bindText(legacy, 1, replacement.key)
                    bindText(legacy, 2, replacement.tool)
                    bindText(legacy, 3, replacement.fingerprint)
                    bindText(legacy, 4, replacement.key)
                    bindText(legacy, 5, replacement.path)
                    bindText(legacy, 6, replacement.path)
                    bindText(legacy, 7, replacement.tool)
                    bindText(legacy, 8, replacement.fingerprint)
                    bindText(legacy, 9, replacement.key)
                    bindText(legacy, 10, replacement.path)
                    bindText(legacy, 11, replacement.path)
                    try stepDone(db, legacy)
                }
            }
            if modernRepresentation { try reconcileLegacyScopes(db) }
            if latest {
                let deactivate = try prepare(db, """
                    UPDATE usage_events SET active_generation='historical' WHERE active_generation=?
                        AND NOT EXISTS(SELECT 1 FROM current_keys
                            WHERE current_keys.event_key=usage_events.event_key)
                    """)
                defer { sqlite3_finalize(deactivate) }
                bindText(deactivate, 1, generation)
                try stepDone(db, deactivate)
                var descriptorSnapshot = snapshot
                descriptorSnapshot.events = []
                if duplicateIdentities { descriptorSnapshot.fileRanges = nil }
                let descriptorData = try encoder.encode(descriptorSnapshot)
                let state = try prepare(db, """
                    INSERT INTO import_state(id,snapshot,generation,legacy_source) VALUES(1,?,?,?)
                    ON CONFLICT(id) DO UPDATE SET snapshot=excluded.snapshot,generation=excluded.generation,
                      legacy_source=excluded.legacy_source
                    """)
                defer { sqlite3_finalize(state) }
                _ = descriptorData.withUnsafeBytes {
                    sqlite3_bind_blob(state, 1, $0.baseAddress, Int32($0.count), transient)
                }
                bindText(state, 2, generation)
                bindText(state, 3, legacyImport?.0)
                try stepDone(db, state)
            }
            // Agregacoes da interface usam Int; detectar overflow antes do commit.
            let totals = try prepare(db, """
                SELECT SUM(input_tokens),SUM(output_tokens),SUM(cache_tokens),SUM(total_tokens)
                FROM usage_events WHERE superseded_by IS NULL
                """)
            defer { sqlite3_finalize(totals) }
            guard sqlite3_step(totals) == SQLITE_ROW else { throw databaseError(db) }
            guard ContinuousClock.now < deadline else { throw Failure.sqlite("Tempo limite ao gravar historico") }
            if let (path, stamp) = legacyImport {
                let stampJSON = String(decoding: try encoder.encode(stamp), as: UTF8.self)
                if let legacyContent {
                    try storeLegacyContent(db, path: path, stamp: stampJSON, content: legacyContent)
                }
                let clearFailure = try prepare(db, "DELETE FROM usage_legacy_failures WHERE path=?")
                defer { sqlite3_finalize(clearFailure) }
                bindText(clearFailure, 1, path)
                try stepDone(db, clearFailure)
                let statement = try prepare(db, """
                    INSERT INTO usage_legacy_imports(path,stamp,warning,snapshot) VALUES(?,?,?,?)
                    ON CONFLICT(path) DO UPDATE SET stamp=excluded.stamp,warning=excluded.warning,snapshot=excluded.snapshot
                    """)
                defer { sqlite3_finalize(statement) }
                bindText(statement, 1, path)
                bindText(statement, 2, stampJSON)
                bindText(statement, 3, legacyWarning)
                var originalDescriptor = snapshot
                originalDescriptor.events = []
                let descriptorData = try encoder.encode(originalDescriptor)
                _ = descriptorData.withUnsafeBytes {
                    sqlite3_bind_blob(statement, 4, $0.baseAddress, Int32($0.count), transient)
                }
                try stepDone(db, statement)
            }
            try beforeCommit?()
            try Task.checkCancellation()
            try execute(db, "COMMIT")
            committed = true
        }
    }

    static func backup(from url: URL, to destination: URL,
                       afterRemovingAuxiliary: (() throws -> Void)? = nil) throws {
        guard url.standardizedFileURL != destination.standardizedFileURL else {
            throw Failure.sqlite("Destino de backup igual a origem")
        }
        try resumeRecovery(at: destination)
        let temporary = try withCoordination(url, exclusive: false) { try SQLite.onlineBackup(of: url) }
        defer {
            do { try FileManager.default.removeItem(at: temporary.deletingLastPathComponent()) }
            catch {
                AppLog.cache.error("Falha ao limpar backup historico: \(error.localizedDescription, privacy: .public)")
            }
        }
        try validate(at: temporary)
        try publishValidatedCopy(temporary, to: destination, replacingValid: true,
                                 afterRemovingAuxiliary: afterRemovingAuxiliary)
    }

    static func recover(from backup: URL, to destination: URL,
                        afterRemovingAuxiliary: (() throws -> Void)? = nil) throws {
        if try resumeRecovery(at: destination) { return }
        guard backup.standardizedFileURL != destination.standardizedFileURL else {
            throw Failure.sqlite("Origem de recuperacao igual ao destino")
        }
        try resumeRecovery(at: backup)
        try validate(at: backup)
        let copy = try withCoordination(backup, exclusive: false) { try SQLite.onlineBackup(of: backup) }
        defer {
            do { try FileManager.default.removeItem(at: copy.deletingLastPathComponent()) }
            catch { AppLog.cache.error("Falha ao limpar recuperacao temporaria: \(error.localizedDescription, privacy: .public)") }
        }
        try validate(at: copy)
        try publishValidatedCopy(copy, to: destination, afterRemovingAuxiliary: afterRemovingAuxiliary)
        AppLog.cache.warning("Historico recuperado de backup validado; arquivos existentes preservados para auditoria")
    }

    static func validate(at url: URL, coordinated: Bool = true) throws {
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw Failure.sqlite("Backup historico ausente")
        }
        let checkBody: (OpaquePointer, ContinuousClock.Instant) throws -> Void = { db, deadline in
            let check = try prepare(db, "PRAGMA quick_check")
            defer { sqlite3_finalize(check) }
            guard sqlite3_step(check) == SQLITE_ROW else { throw databaseError(db) }
            guard text(check, 0) == "ok" else { throw Failure.corrupt(text(check, 0) ?? "Integridade invalida") }
            guard let descriptor = try descriptor(db) else { throw Failure.corrupt("Descritor historico ausente") }
            _ = try decodeDescriptor(descriptor.0)
            _ = try readEvents(db, sql: "SELECT \(eventColumns) FROM usage_events", deadline: deadline, retainEvents: false)
        }
        if coordinated { try withDatabase(url, writing: false, body: checkBody) }
        else { try withConnection(url, writing: false, body: checkBody) }
    }

    static func withCoordination<T>(_ url: URL, exclusive: Bool, _ body: () throws -> T) throws -> T {
        let descriptor = open(url.path + ".lock", O_CREAT | O_RDWR, mode_t(0o600))
        guard descriptor >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        defer { close(descriptor) }
        let operation = exclusive ? LOCK_EX | LOCK_NB : LOCK_SH | LOCK_NB
        guard flock(descriptor, operation) == 0 else {
            throw Failure.sqlite("Historico em uso por outra instancia; arquivo preservado")
        }
        defer { flock(descriptor, LOCK_UN) }
        return try body()
    }

    static func withReplacementLock<T>(_ url: URL, _ body: (Int32?) throws -> T) throws -> T {
        guard FileManager.default.fileExists(atPath: url.path) else { return try body(nil) }
        let descriptor = open(url.path, O_RDWR)
        guard descriptor >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        defer { close(descriptor) }
        var record = Darwin.flock()
        record.l_type = Int16(F_WRLCK)
        record.l_whence = Int16(SEEK_SET)
        record.l_start = 0x40000000
        record.l_len = 512
        guard fcntl(descriptor, F_SETLK, &record) == 0 else {
            throw Failure.sqlite("Banco SQLite aberto por outro processo; arquivo preservado")
        }
        defer {
            record.l_type = Int16(F_UNLCK)
            if fcntl(descriptor, F_SETLK, &record) == -1 {
                AppLog.cache.error("Falha ao liberar bloqueio de recuperacao SQLite")
            }
        }
        return try body(descriptor)
    }

    private static func withDatabase<T>(
        _ url: URL, writing: Bool, body: (OpaquePointer, ContinuousClock.Instant) throws -> T
    ) throws -> T {
        if writing {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true
            )
        }
        return try withCoordination(url, exclusive: false) {
            guard !recoveryPending(at: url) else {
                throw Failure.sqlite("Recuperacao pendente; leitura e gravacao aguardam retomada")
            }
            return try withConnection(url, writing: writing, body: body)
        }
    }

    private static func withConnection<T>(
        _ url: URL, writing: Bool, body: (OpaquePointer, ContinuousClock.Instant) throws -> T
    ) throws -> T {
        let existed = FileManager.default.fileExists(atPath: url.path)
        var pointer: OpaquePointer?
        let access = writing ? SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE : SQLITE_OPEN_READONLY
        let flags = access | SQLITE_OPEN_FULLMUTEX
        guard sqlite3_open_v2(url.path, &pointer, flags, nil) == SQLITE_OK, let db = pointer else {
            let detail = pointer.map { String(cString: sqlite3_errmsg($0)) } ?? "Nao foi possivel abrir o arquivo"
            sqlite3_close(pointer)
            throw Failure.sqlite(detail)
        }
        defer { sqlite3_close(db) }
        var deadline = ContinuousClock.now.advanced(by: .seconds(writing ? 60 : 30))
        return try withUnsafeMutablePointer(to: &deadline) { limit in
            sqlite3_progress_handler(db, 1_000, { context in
                guard let context else { return 1 }
                let deadline = context.assumingMemoryBound(to: ContinuousClock.Instant.self).pointee
                return Task.isCancelled || ContinuousClock.now >= deadline ? 1 : 0
            }, limit)
            sqlite3_busy_handler(db, { context, _ in
                guard let context else { return 0 }
                let deadline = context.assumingMemoryBound(to: ContinuousClock.Instant.self).pointee
                guard !Task.isCancelled, ContinuousClock.now < deadline else { return 0 }
                Thread.sleep(forTimeInterval: 0.005)
                return 1
            }, limit)
            defer {
                sqlite3_progress_handler(db, 0, nil, nil)
                sqlite3_busy_handler(db, nil, nil)
            }
            let versionStatement = try prepare(db, "PRAGMA user_version")
            guard sqlite3_step(versionStatement) == SQLITE_ROW else {
                sqlite3_finalize(versionStatement)
                throw databaseError(db)
            }
            let version = sqlite3_column_int(versionStatement, 0)
            sqlite3_finalize(versionStatement)
            if existed, version == 0,
               (try FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.int64Value == 0 {
                throw Failure.corrupt("Inicializacao interrompida deixou arquivo vazio")
            }
            guard version == 1 || version == 2 || (writing && !existed && version == 0) else {
                throw Failure.schema(version)
            }
            if writing {
                try execute(db, "PRAGMA journal_mode=WAL; PRAGMA synchronous=FULL;")
                if version == 0 {
                    try execute(db, """
                        BEGIN IMMEDIATE;
                        CREATE TABLE IF NOT EXISTS usage_events(
                          event_key TEXT PRIMARY KEY,fingerprint TEXT NOT NULL,event_date REAL NOT NULL,
                          reference_date REAL NOT NULL,tool TEXT NOT NULL,
                          model TEXT NOT NULL,input_tokens INTEGER NOT NULL CHECK(input_tokens>=0),
                          output_tokens INTEGER NOT NULL CHECK(output_tokens>=0),
                          cache_tokens INTEGER NOT NULL CHECK(cache_tokens>=0),
                          total_tokens INTEGER NOT NULL CHECK(total_tokens>=0),provider TEXT,
                          qualified_model TEXT,model_fallback INTEGER,source_event_id TEXT,metadata_json TEXT,
                          active_generation TEXT NOT NULL,active_order INTEGER NOT NULL,superseded_by TEXT,
                          legacy_import TEXT,legacy_scope TEXT);
                        CREATE INDEX IF NOT EXISTS usage_tool_date ON usage_events(tool,event_date);
                        CREATE INDEX IF NOT EXISTS usage_model_date ON usage_events(model,event_date);
                        CREATE INDEX IF NOT EXISTS usage_generation ON usage_events(active_generation,active_order);
                        CREATE UNIQUE INDEX IF NOT EXISTS usage_source_id
                          ON usage_events(tool,source_event_id) WHERE source_event_id IS NOT NULL;
                        CREATE TABLE IF NOT EXISTS import_state(
                          id INTEGER PRIMARY KEY CHECK(id=1),snapshot BLOB NOT NULL,generation TEXT NOT NULL,legacy_source TEXT);
                        PRAGMA user_version=2;
                        COMMIT;
                        """)
                }
                if version == 1 {
                    try execute(db, "BEGIN IMMEDIATE")
                    var migrated = false
                    defer { if !migrated { rollback(db) } }
                    if !(try columns(db, table: "usage_events")).contains("legacy_import") {
                        try execute(db, "ALTER TABLE usage_events ADD COLUMN legacy_import TEXT")
                    }
                    try execute(db, "CREATE TABLE IF NOT EXISTS usage_legacy_imports(path TEXT PRIMARY KEY,stamp TEXT NOT NULL,warning TEXT,snapshot BLOB)")
                    if !(try columns(db, table: "usage_legacy_imports")).contains("warning") {
                        try execute(db, "ALTER TABLE usage_legacy_imports ADD COLUMN warning TEXT")
                    }
                    if !(try columns(db, table: "usage_legacy_imports")).contains("snapshot") {
                        try execute(db, "ALTER TABLE usage_legacy_imports ADD COLUMN snapshot BLOB")
                    }
                    try execute(db, "PRAGMA user_version=2; COMMIT")
                    migrated = true
                }
                try execute(db, """
                    CREATE INDEX IF NOT EXISTS usage_legacy_fingerprint
                      ON usage_events(tool,fingerprint) WHERE source_event_id IS NULL;
                    CREATE TABLE IF NOT EXISTS usage_legacy_imports(path TEXT PRIMARY KEY,stamp TEXT NOT NULL,warning TEXT,snapshot BLOB);
                    CREATE TABLE IF NOT EXISTS usage_legacy_failures(path TEXT PRIMARY KEY,detail TEXT NOT NULL);
                    CREATE TABLE IF NOT EXISTS usage_legacy_conflicts(
                      path TEXT NOT NULL,event_key TEXT NOT NULL,fingerprint TEXT NOT NULL,
                      event BLOB NOT NULL,diagnostic TEXT NOT NULL,PRIMARY KEY(path,event_key,fingerprint));
                    CREATE TABLE IF NOT EXISTS usage_legacy_snapshots(
                      path TEXT NOT NULL,stamp TEXT NOT NULL,content BLOB NOT NULL,PRIMARY KEY(path,stamp));
                    """)
                if !(try columns(db, table: "usage_legacy_imports")).contains("snapshot") {
                    try execute(db, "ALTER TABLE usage_legacy_imports ADD COLUMN snapshot BLOB")
                }
                if !(try columns(db, table: "usage_events")).contains("legacy_scope") {
                    try execute(db, "ALTER TABLE usage_events ADD COLUMN legacy_scope TEXT")
                }
                if !(try columns(db, table: "import_state")).contains("legacy_source") {
                    try execute(db, "ALTER TABLE import_state ADD COLUMN legacy_source TEXT")
                }
                try execute(db, """
                    CREATE INDEX IF NOT EXISTS usage_legacy_scope ON usage_events(legacy_import,legacy_scope)
                      WHERE legacy_import IS NOT NULL;
                    CREATE INDEX IF NOT EXISTS usage_retired_markers ON usage_events(superseded_by)
                      WHERE superseded_by IS NOT NULL;
                    """)
            }
            return try body(db, limit.pointee)
        }
    }

    private static func descriptor(_ db: OpaquePointer) throws -> (Data, String)? {
        let statement = try prepare(db, "SELECT snapshot,generation FROM import_state WHERE id=1")
        defer { sqlite3_finalize(statement) }
        let result = sqlite3_step(statement)
        if result == SQLITE_DONE { return nil }
        guard result == SQLITE_ROW, let generation = text(statement, 1) else {
            throw databaseError(db)
        }
        return (try data(statement, column: 0), generation)
    }

    private static func decodeDescriptor(_ data: Data) throws -> UsageSnapshot {
        struct Header: Decodable { var version: Int }
        let version = try JSONDecoder().decode(Header.self, from: data).version
        guard (4...UsageSnapshot.currentVersion).contains(version) else {
            throw Failure.schema(Int32(clamping: version))
        }
        return try JSONDecoder().decode(UsageSnapshot.self, from: data)
    }

    private static func readEvents(
        _ db: OpaquePointer, sql: String, bind: String? = nil, bindings: [String] = [],
        deadline: ContinuousClock.Instant, retainEvents: Bool = true
    ) throws -> [TokenEvent] {
        let statement = try prepare(db, sql)
        defer { sqlite3_finalize(statement) }
        if let bind { bindText(statement, 1, bind) }
        for (index, value) in bindings.enumerated() { bindText(statement, Int32(index + 1), value) }
        var events: [TokenEvent] = []
        let decoder = JSONDecoder()
        while true {
            try Task.checkCancellation()
            guard ContinuousClock.now < deadline else { throw Failure.sqlite("Tempo limite ao ler historico") }
            let result = sqlite3_step(statement)
            if result == SQLITE_DONE { return events }
            guard result == SQLITE_ROW else { throw databaseError(db) }
            guard let toolText = text(statement, 1), let model = text(statement, 2) else {
                throw Failure.invalidEvent
            }
            guard let tool = ToolID(rawValue: toolText) else {
                throw Failure.sqlite("Ferramenta do historico nao suportada; arquivo preservado")
            }
            guard (3...6).allSatisfy({ sqlite3_column_type(statement, Int32($0)) == SQLITE_INTEGER }) else {
                throw Failure.invalidEvent
            }
            if sqlite3_column_type(statement, 9) != SQLITE_NULL {
                guard sqlite3_column_type(statement, 9) == SQLITE_INTEGER,
                      [0, 1].contains(sqlite3_column_int(statement, 9)) else { throw Failure.invalidEvent }
            }
            let dateType = sqlite3_column_type(statement, 0)
            guard dateType == SQLITE_FLOAT || dateType == SQLITE_INTEGER else { throw Failure.invalidEvent }
            let timestamp = sqlite3_column_double(statement, 0)
            let input = Int(sqlite3_column_int64(statement, 3))
            let output = Int(sqlite3_column_int64(statement, 4))
            let cache = Int(sqlite3_column_int64(statement, 5))
            let total = Int(sqlite3_column_int64(statement, 6))
            guard timestamp.isFinite, input >= 0, output >= 0, cache >= 0, total >= 0 else {
                throw Failure.invalidEvent
            }
            let date = Date(timeIntervalSinceReferenceDate: timestamp)
            guard date >= Date.distantPast, date <= Date.distantFuture else { throw Failure.invalidEvent }
            let metadata = try text(statement, 11).map { try decoder.decode(UsageMetadata.self, from: Data($0.utf8)) }
            let fallback = sqlite3_column_type(statement, 9) == SQLITE_NULL
                ? nil : sqlite3_column_int(statement, 9) != 0
            if retainEvents {
                events.append(TokenEvent(date: date, tool: tool, model: model,
                    input: input, output: output, cache: cache, total: total, provider: text(statement, 7),
                    qualifiedModel: text(statement, 8), modelFallback: fallback,
                    sourceEventID: text(statement, 10), metadata: metadata))
            }
        }
    }

    static func text(_ statement: OpaquePointer, _ column: Int32) -> String? {
        guard let pointer = sqlite3_column_text(statement, column) else { return nil }
        return String(
            decoding: UnsafeBufferPointer(start: pointer, count: Int(sqlite3_column_bytes(statement, column))),
            as: UTF8.self
        )
    }

    private static func data(_ statement: OpaquePointer, column: Int32) throws -> Data {
        guard let pointer = sqlite3_column_blob(statement, column) else {
            throw Failure.sqlite("Registro historico sem conteudo")
        }
        return Data(bytes: pointer, count: Int(sqlite3_column_bytes(statement, column)))
    }

    static func bindText(_ statement: OpaquePointer, _ index: Int32, _ value: String?) {
        if let value { sqlite3_bind_text(statement, index, value, Int32(value.utf8.count), transient) }
        else { sqlite3_bind_null(statement, index) }
    }

    static func reset(_ statement: OpaquePointer) {
        sqlite3_reset(statement)
        sqlite3_clear_bindings(statement)
    }

    static func databaseError(_ db: OpaquePointer) -> Failure {
        let message = String(cString: sqlite3_errmsg(db))
        let code = sqlite3_errcode(db)
        return code == SQLITE_CORRUPT || code == SQLITE_NOTADB ? .corrupt(message) : .sqlite(message)
    }

    private static func columns(_ db: OpaquePointer, table: String) throws -> Set<String> {
        let statement = try prepare(db, "PRAGMA table_info(\(table))")
        defer { sqlite3_finalize(statement) }
        var names: Set<String> = []
        while true {
            let result = sqlite3_step(statement)
            if result == SQLITE_DONE { return names }
            guard result == SQLITE_ROW, let name = text(statement, 1) else { throw databaseError(db) }
            names.insert(name)
        }
    }

    static func prepare(_ db: OpaquePointer, _ sql: String) throws -> OpaquePointer {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw databaseError(db)
        }
        return statement
    }

    static func stepDone(_ db: OpaquePointer, _ statement: OpaquePointer) throws {
        guard sqlite3_step(statement) == SQLITE_DONE else {
            try Task.checkCancellation()
            throw databaseError(db)
        }
    }

    static func execute(_ db: OpaquePointer, _ sql: String) throws {
        guard sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK else {
            try Task.checkCancellation()
            throw databaseError(db)
        }
    }

    private static func rollback(_ db: OpaquePointer) {
        if sqlite3_get_autocommit(db) != 0 { return }
        sqlite3_progress_handler(db, 0, nil, nil)
        if sqlite3_exec(db, "ROLLBACK", nil, nil, nil) != SQLITE_OK {
            let detail = String(cString: sqlite3_errmsg(db))
            AppLog.cache.error("Falha ao reverter lote SQLite: \(detail, privacy: .public)")
        }
    }
}
