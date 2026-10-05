import Foundation
import SQLite3

/// Historico transacional separado do indice das fontes que ainda existem.
enum UsageArchive {
    enum Failure: LocalizedError {
        case sqlite(String)
        case schema(Int32)
        case invalidEvent
        var errorDescription: String? {
            switch self {
            case .sqlite(let detail): "Historico SQLite: \(detail)"
            case .schema(let version): "Versao do historico nao suportada: \(version)"
            case .invalidEvent: "Evento de uso invalido no historico"
            }
        }
    }

    private static let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
    private static let eventColumns = """
        reference_date,tool,model,input_tokens,output_tokens,cache_tokens,total_tokens,
        provider,qualified_model,model_fallback,source_event_id,metadata_json
        """

    static func load(at url: URL) throws -> UsageSnapshot? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        return try withDatabase(url, writing: false) { db, deadline in
            try execute(db, "BEGIN")
            defer { rollback(db) }
            guard let descriptor = try descriptor(db) else { return nil }
            var snapshot = try JSONDecoder().decode(UsageSnapshot.self, from: descriptor.0)
            snapshot.events = try readEvents(db, sql: """
                SELECT \(eventColumns) FROM usage_events WHERE active_generation=? ORDER BY active_order
                """, bind: descriptor.1, deadline: deadline)
            return snapshot
        }
    }

    static func events(at url: URL, tools: Set<ToolID>? = nil) throws -> [TokenEvent] {
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw Failure.sqlite("Arquivo historico ausente")
        }
        if tools?.isEmpty == true { return [] }
        let selected = tools?.map(\.rawValue).sorted() ?? []
        let parameters = Array(repeating: "?", count: selected.count).joined(separator: ",")
        let filter = selected.isEmpty ? "" : " AND tool IN (\(parameters))"
        return try withDatabase(url, writing: false) { db, deadline in
            try readEvents(db, sql: """
                SELECT \(eventColumns) FROM usage_events
                WHERE superseded_by IS NULL\(filter) ORDER BY tool,event_date,event_key
                """, bindings: selected, deadline: deadline)
        }
    }

    static func save(_ snapshot: UsageSnapshot, at url: URL, beforeCommit: (() throws -> Void)? = nil) throws {
        try Task.checkCancellation()
        try withDatabase(url, writing: true) { db, deadline in
            try execute(db, "BEGIN IMMEDIATE")
            var committed = false
            defer { if !committed { rollback(db) } }
            let previous = try descriptor(db)
            let previousSnapshot = try previous.map { try JSONDecoder().decode(UsageSnapshot.self, from: $0.0) }
            let latest = previousSnapshot.map { snapshot.savedAt >= $0.savedAt } ?? true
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
            let sql = """
                INSERT INTO usage_events(event_key,fingerprint,event_date,tool,model,input_tokens,output_tokens,
                  cache_tokens,total_tokens,provider,qualified_model,model_fallback,source_event_id,
                  metadata_json,active_generation,active_order,reference_date)
                VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)
                ON CONFLICT(event_key) DO UPDATE SET
                  fingerprint=excluded.fingerprint,event_date=excluded.event_date,
                  reference_date=excluded.reference_date,model=excluded.model,
                  input_tokens=excluded.input_tokens,output_tokens=excluded.output_tokens,
                  cache_tokens=excluded.cache_tokens,total_tokens=excluded.total_tokens,
                  provider=excluded.provider,source_event_id=excluded.source_event_id,
                  qualified_model=COALESCE(excluded.qualified_model,usage_events.qualified_model),
                  model_fallback=COALESCE(excluded.model_fallback,usage_events.model_fallback),
                  metadata_json=(\(mergedMetadata)),
                  active_generation=excluded.active_generation,active_order=excluded.active_order,
                  superseded_by=CASE WHEN json_extract(excluded.metadata_json,'$.reconciledResidual')=1
                    THEN NULL ELSE usage_events.superseded_by END
                WHERE ? AND (usage_events.fingerprint != excluded.fingerprint
                  OR usage_events.model IS NOT excluded.model OR usage_events.provider IS NOT excluded.provider
                  OR (excluded.qualified_model IS NOT NULL
                    AND usage_events.qualified_model IS NOT excluded.qualified_model)
                  OR (excluded.model_fallback IS NOT NULL
                    AND usage_events.model_fallback IS NOT excluded.model_fallback)
                  OR usage_events.source_event_id IS NOT excluded.source_event_id
                  OR usage_events.metadata_json IS NOT (\(mergedMetadata))
                  OR usage_events.active_generation != excluded.active_generation
                  OR usage_events.active_order != excluded.active_order
                  OR (json_extract(excluded.metadata_json,'$.reconciledResidual')=1
                    AND usage_events.superseded_by IS NOT NULL))
                """
            let insert = try prepare(db, sql)
            let current = latest ? try prepare(db, "INSERT OR IGNORE INTO current_keys VALUES(?,?)") : nil
            let promote = try prepare(db, """
                UPDATE usage_events SET event_key=? WHERE event_key=? AND source_event_id IS NULL
                """)
            let redundant = try prepare(db, """
                DELETE FROM usage_events WHERE event_key=? AND source_event_id IS NULL
                    AND EXISTS(SELECT 1 FROM usage_events WHERE event_key=?)
                """)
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
                sqlite3_finalize(supersede)
            }
            var occurrences: [String: Int] = [:]
            var normalizedModels: [String: String] = [:]
            var identities: [String: String] = [:]
            var replacements: [(String, String, String)] = []
            var legacyReplacements: [(key: String, tool: String, path: String?, fingerprint: String)] = []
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
                        throw Failure.sqlite("Identidade duplicada com consumo divergente: \(event.tool.rawValue)")
                    }
                    throw Failure.sqlite("Identidade duplicada no lote: \(event.tool.rawValue)")
                }
                let ordinal = occurrences[fingerprint, default: 0]
                occurrences[fingerprint] = ordinal + 1
                let anonymousKey = "\(event.tool.rawValue):hash:\(fingerprint):\(ordinal)"
                let key = identifiedKey ?? anonymousKey
                if identifiedKey != nil {
                    identities[key] = fingerprint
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
                sqlite3_bind_int(insert, 18, latest ? 1 : 0)
                try stepDone(db, insert)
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
                let descriptorData = try encoder.encode(descriptorSnapshot)
                let state = try prepare(db, """
                    INSERT INTO import_state(id,snapshot,generation) VALUES(1,?,?)
                    ON CONFLICT(id) DO UPDATE SET snapshot=excluded.snapshot,generation=excluded.generation
                    """)
                defer { sqlite3_finalize(state) }
                _ = descriptorData.withUnsafeBytes {
                    sqlite3_bind_blob(state, 1, $0.baseAddress, Int32($0.count), transient)
                }
                bindText(state, 2, generation)
                try stepDone(db, state)
            }
            // Agregacoes da interface usam Int; detectar overflow antes do commit.
            let totals = try prepare(db, """
                SELECT SUM(input_tokens),SUM(output_tokens),SUM(cache_tokens),SUM(total_tokens)
                FROM usage_events WHERE superseded_by IS NULL
                """)
            defer { sqlite3_finalize(totals) }
            guard sqlite3_step(totals) == SQLITE_ROW else { throw Failure.sqlite(String(cString: sqlite3_errmsg(db))) }
            guard ContinuousClock.now < deadline else { throw Failure.sqlite("Tempo limite ao gravar historico") }
            try beforeCommit?()
            try Task.checkCancellation()
            try execute(db, "COMMIT")
            committed = true
        }
    }

    static func backup(from url: URL, to destination: URL) throws {
        guard url.standardizedFileURL != destination.standardizedFileURL else {
            throw Failure.sqlite("Destino de backup igual a origem")
        }
        let temporary = try SQLite.onlineBackup(of: url)
        defer {
            do { try FileManager.default.removeItem(at: temporary.deletingLastPathComponent()) }
            catch {
                AppLog.cache.error("Falha ao limpar backup historico: \(error.localizedDescription, privacy: .public)")
            }
        }
        let data = try Data(contentsOf: temporary, options: .mappedIfSafe)
        try data.write(to: destination, options: .atomic)
    }

    private static func withDatabase<T>(
        _ url: URL, writing: Bool, body: (OpaquePointer, ContinuousClock.Instant) throws -> T
    ) throws -> T {
        if writing {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true
            )
        }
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
                throw Failure.sqlite("Versao SQLite indisponivel")
            }
            let version = sqlite3_column_int(versionStatement, 0)
            sqlite3_finalize(versionStatement)
            guard version == 0 || version == 1 else { throw Failure.schema(version) }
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
                          active_generation TEXT NOT NULL,active_order INTEGER NOT NULL,superseded_by TEXT);
                        CREATE INDEX IF NOT EXISTS usage_tool_date ON usage_events(tool,event_date);
                        CREATE INDEX IF NOT EXISTS usage_model_date ON usage_events(model,event_date);
                        CREATE INDEX IF NOT EXISTS usage_generation ON usage_events(active_generation,active_order);
                        CREATE UNIQUE INDEX IF NOT EXISTS usage_source_id
                          ON usage_events(tool,source_event_id) WHERE source_event_id IS NOT NULL;
                        CREATE TABLE IF NOT EXISTS import_state(
                          id INTEGER PRIMARY KEY CHECK(id=1),snapshot BLOB NOT NULL,generation TEXT NOT NULL);
                        PRAGMA user_version=1;
                        COMMIT;
                        """)
                }
                try execute(db, """
                    CREATE INDEX IF NOT EXISTS usage_legacy_fingerprint
                      ON usage_events(tool,fingerprint) WHERE source_event_id IS NULL;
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
            throw Failure.sqlite(String(cString: sqlite3_errmsg(db)))
        }
        return (try data(statement, column: 0), generation)
    }

    private static func readEvents(
        _ db: OpaquePointer, sql: String, bind: String? = nil, bindings: [String] = [],
        deadline: ContinuousClock.Instant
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
            guard result == SQLITE_ROW else { throw Failure.sqlite(String(cString: sqlite3_errmsg(db))) }
            guard let toolText = text(statement, 1), let tool = ToolID(rawValue: toolText),
                  let model = text(statement, 2) else { throw Failure.invalidEvent }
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
            events.append(TokenEvent(date: date, tool: tool, model: model,
                input: input, output: output, cache: cache, total: total, provider: text(statement, 7),
                qualifiedModel: text(statement, 8), modelFallback: fallback,
                sourceEventID: text(statement, 10), metadata: metadata))
        }
    }

    private static func text(_ statement: OpaquePointer, _ column: Int32) -> String? {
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

    private static func bindText(_ statement: OpaquePointer, _ index: Int32, _ value: String?) {
        if let value { sqlite3_bind_text(statement, index, value, Int32(value.utf8.count), transient) }
        else { sqlite3_bind_null(statement, index) }
    }

    private static func reset(_ statement: OpaquePointer) {
        sqlite3_reset(statement)
        sqlite3_clear_bindings(statement)
    }

    private static func prepare(_ db: OpaquePointer, _ sql: String) throws -> OpaquePointer {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw Failure.sqlite(String(cString: sqlite3_errmsg(db)))
        }
        return statement
    }

    private static func stepDone(_ db: OpaquePointer, _ statement: OpaquePointer) throws {
        guard sqlite3_step(statement) == SQLITE_DONE else {
            try Task.checkCancellation()
            throw Failure.sqlite(String(cString: sqlite3_errmsg(db)))
        }
    }

    private static func execute(_ db: OpaquePointer, _ sql: String) throws {
        guard sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK else {
            try Task.checkCancellation()
            throw Failure.sqlite(String(cString: sqlite3_errmsg(db)))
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
