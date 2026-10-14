import Foundation
import SQLite3

extension UsageArchive {
    static func checkedSchema(_ database: OpaquePointer, at url: URL, writing: Bool, existed: Bool) throws
        -> Int32 {
        let versionStatement = try prepare(database, "PRAGMA user_version")
        guard sqlite3_step(versionStatement) == SQLITE_ROW else {
            sqlite3_finalize(versionStatement)
            throw databaseError(database)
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
        return version
    }

    static func prepareSchema(_ database: OpaquePointer, version: Int32) throws {
        try execute(database, "PRAGMA journal_mode=WAL; PRAGMA synchronous=FULL;")
        if version == 0 { try createSchema(database) }
        if version == 1 { try upgradeSchema(database) }
        try execute(
            database,
            """
            CREATE INDEX IF NOT EXISTS usage_legacy_fingerprint
              ON usage_events(tool,fingerprint) WHERE source_event_id IS NULL;
            CREATE INDEX IF NOT EXISTS usage_anonymous_order
              ON usage_events(tool,fingerprint,active_order,event_key)
              WHERE source_event_id IS NULL AND superseded_by IS NULL;
            CREATE INDEX IF NOT EXISTS usage_devin_scope
              ON usage_events(tool,fingerprint,json_extract(metadata_json,'$.sourcePath'),
                json_extract(metadata_json,'$.sessionID'),json_extract(metadata_json,'$.requestID'))
              WHERE source_event_id IS NULL AND superseded_by IS NULL;
            CREATE INDEX IF NOT EXISTS usage_live_legacy_fingerprint
              ON usage_events(tool,fingerprint,active_order,event_key)
              WHERE source_event_id IS NULL AND legacy_import IS NOT NULL AND superseded_by IS NULL;
            CREATE TABLE IF NOT EXISTS usage_legacy_imports(path TEXT PRIMARY KEY,stamp TEXT NOT NULL,warning \
            TEXT,snapshot BLOB);
            CREATE TABLE IF NOT EXISTS usage_legacy_failures(path TEXT PRIMARY KEY,detail TEXT NOT NULL);
            CREATE TABLE IF NOT EXISTS usage_legacy_conflicts(
              path TEXT NOT NULL,event_key TEXT NOT NULL,fingerprint TEXT NOT NULL,
              event BLOB NOT NULL,diagnostic TEXT NOT NULL,PRIMARY KEY(path,event_key,fingerprint));
            CREATE TABLE IF NOT EXISTS usage_legacy_snapshots(
              path TEXT NOT NULL,stamp TEXT NOT NULL,content BLOB NOT NULL,PRIMARY KEY(path,stamp));
            """)
        if !(try columns(database, table: "usage_legacy_imports")).contains("snapshot") {
            try execute(database, "ALTER TABLE usage_legacy_imports ADD COLUMN snapshot BLOB")
        }
        let legacyColumns = try columns(database, table: "usage_legacy_snapshots")
        for (name, type) in [
            ("anonymous_scope_version", "INTEGER NOT NULL DEFAULT 0"), ("anonymous_scope_error", "TEXT")
        ] where !legacyColumns.contains(name) {
            try execute(database, "ALTER TABLE usage_legacy_snapshots ADD COLUMN \(name) \(type)")
        }
        if !(try columns(database, table: "usage_events")).contains("legacy_scope") {
            try execute(database, "ALTER TABLE usage_events ADD COLUMN legacy_scope TEXT")
        }
        if !(try columns(database, table: "import_state")).contains("legacy_source") {
            try execute(database, "ALTER TABLE import_state ADD COLUMN legacy_source TEXT")
        }
        try execute(database, """
            CREATE INDEX IF NOT EXISTS usage_legacy_scope ON usage_events(legacy_import,legacy_scope)
              WHERE legacy_import IS NOT NULL;
            CREATE INDEX IF NOT EXISTS usage_retired_markers ON usage_events(superseded_by)
              WHERE superseded_by IS NOT NULL;
            """)
        try prepareMetadataColumns(database)
        try prepareChangeTracking(database)
        try dedupeSourceEvidence(database)
        // A anotacao de modelos DeepSeek rodava a cada gravacao varrendo a tabela inteira com
        // `LIKE '%deepseek%'` em tres colunas (0,8 s). O indice parcial guarda so as linhas do
        // criterio; a consulta usa o mesmo termo, entao o SQLite so visita essas linhas.
        try execute(database, """
            CREATE INDEX IF NOT EXISTS usage_deepseek_models ON usage_events(event_key)
              WHERE (\(deepseekCriterion));
            """)
    }

    /// Mesmo termo na consulta de `annotateModelResolutions`: o planejador so usa o indice
    /// parcial quando o termo da consulta e identico ao do indice.
    static let deepseekCriterion = """
        lower(model) LIKE '%deepseek%' OR lower(effective_model) LIKE '%deepseek%'
          OR lower(qualified_model) LIKE '%deepseek%'
        """

    /// Campos que as telas leem; mudanca real em qualquer um deles marca a linha.
    static let displayedColumns = [
        "event_key", "event_date", "reference_date", "tool", "model", "input_tokens", "output_tokens",
        "cache_tokens", "total_tokens", "provider", "qualified_model", "model_fallback", "source_event_id",
        "metadata_json", "superseded_by",
    ]

    /// Contador de alteracoes mantido pelo proprio SQLite: toda linha inserida
    /// ou com campo exibido alterado recebe o proximo numero em `change_seq`;
    /// chave renomeada ou linha apagada vai para `usage_removed_keys`. As telas
    /// leem so o que passou do ultimo numero visto, seja qual for o caminho do
    /// gravador.
    static func prepareChangeTracking(_ database: OpaquePointer) throws {
        if !(try columns(database, table: "usage_events")).contains("change_seq") {
            try execute(database, "ALTER TABLE usage_events ADD COLUMN change_seq INTEGER")
        }
        let changed = displayedColumns.map { "OLD.\($0) IS NOT NEW.\($0)" }.joined(separator: " OR ")
        // `CREATE TRIGGER IF NOT EXISTS` mantem o gatilho antigo: se a lista de colunas exibidas mudou, as
        // telas deixariam de ver mudancas em silencio. Gatilho com outra lista e recriado.
        var storedSQL: String?
        do {
            let existing = try prepare(
                database, "SELECT sql FROM sqlite_master WHERE type='trigger' AND name='usage_events_track_update'")
            defer { sqlite3_finalize(existing) }
            if sqlite3_step(existing) == SQLITE_ROW { storedSQL = text(existing, 0) }
        }
        if let storedSQL, !storedSQL.contains("AFTER UPDATE OF \(displayedColumns.joined(separator: ","))") {
            try execute(database, """
                DROP TRIGGER usage_events_track_insert;
                DROP TRIGGER usage_events_track_update;
                DROP TRIGGER usage_events_track_delete;
                """)
            AppLog.cache.notice("Gatilhos de rastreio de mudancas recriados: lista de colunas exibidas mudou")
        }
        let bump = """
            UPDATE usage_change_state SET seq=seq+1 WHERE id=1;
            UPDATE usage_events SET change_seq=(SELECT seq FROM usage_change_state WHERE id=1)
              WHERE rowid=NEW.rowid;
            """
        try execute(database, """
            CREATE TABLE IF NOT EXISTS usage_change_state(id INTEGER PRIMARY KEY CHECK(id=1),seq INTEGER NOT NULL);
            INSERT OR IGNORE INTO usage_change_state VALUES(1,0);
            CREATE TABLE IF NOT EXISTS usage_removed_keys(seq INTEGER NOT NULL,event_key TEXT NOT NULL);
            CREATE INDEX IF NOT EXISTS usage_removed_seq ON usage_removed_keys(seq);
            CREATE INDEX IF NOT EXISTS usage_change_seq ON usage_events(change_seq) WHERE change_seq IS NOT NULL;
            CREATE TRIGGER IF NOT EXISTS usage_events_track_insert AFTER INSERT ON usage_events
            BEGIN \(bump) END;
            CREATE TRIGGER IF NOT EXISTS usage_events_track_update
              AFTER UPDATE OF \(displayedColumns.joined(separator: ",")) ON usage_events WHEN \(changed)
            BEGIN
              \(bump)
              INSERT INTO usage_removed_keys SELECT seq,OLD.event_key FROM usage_change_state
                WHERE id=1 AND OLD.event_key IS NOT NEW.event_key;
            END;
            CREATE TRIGGER IF NOT EXISTS usage_events_track_delete AFTER DELETE ON usage_events
            BEGIN
              UPDATE usage_change_state SET seq=seq+1 WHERE id=1;
              INSERT INTO usage_removed_keys SELECT seq,OLD.event_key FROM usage_change_state WHERE id=1;
            END;
            """)
    }

    /// Uma vez por banco: linhas gravadas antes de `UsageMetadata` omitir `sourceUsageJSON` igual ao bruto
    /// perdem a copia (as colunas derivadas leem o bruto quando ela falta). Nada se perde: a condicao e a
    /// igualdade exata dos dois textos. Roda depois de `prepareMetadataColumns`, que ja trocou as expressoes.
    static func dedupeSourceEvidence(_ database: OpaquePointer) throws {
        let marker = "dedupe-source-usage-json"
        try execute(database, "CREATE TABLE IF NOT EXISTS usage_migrations(name TEXT PRIMARY KEY)")
        let done = try prepare(database, "SELECT 1 FROM usage_migrations WHERE name=?")
        defer { sqlite3_finalize(done) }
        bindText(done, 1, marker)
        let result = sqlite3_step(done)
        guard result == SQLITE_ROW || result == SQLITE_DONE else { throw databaseError(database) }
        if result == SQLITE_ROW { return }
        try execute(database, "BEGIN IMMEDIATE")
        var committed = false
        defer { if !committed { rollback(database) } }
        try execute(database, """
            UPDATE usage_events SET metadata_json=json_remove(metadata_json,'$.sourceUsageJSON')
            WHERE json_extract(metadata_json,'$.sourceUsageJSON') IS NOT NULL
              AND json_extract(metadata_json,'$.sourceUsageJSON') IS json_extract(metadata_json,'$.rawUsageJSON')
            """)
        try execute(database, "INSERT INTO usage_migrations VALUES('\(marker)'); COMMIT")
        committed = true
    }

    static func prepareMetadataColumns(_ database: OpaquePointer) throws {
        let definitions: [(String, (String, String))] = [
            ("reasoning_tokens", ("INTEGER", "reasoningTokens")),
            ("reasoning_effort", ("TEXT", "reasoningEffort")),
            ("cache_read_tokens", ("INTEGER", "cacheReadTokens")),
            ("cache_write_tokens", ("INTEGER", "cacheWriteTokens")),
            ("requested_model", ("TEXT", "requestedModel")),
            ("session_model", ("TEXT", "sessionModel")),
            ("effective_model", ("TEXT", "effectiveModel")),
            ("resolved_model", ("TEXT", "modelResolution.canonicalModel")),
            ("model_resolution_basis", ("TEXT", "modelResolution.basis")),
            ("model_resolution_evidence", ("TEXT", "modelResolution.evidence")),
            ("model_origin", ("TEXT", "modelOrigin")),
            ("session_id", ("TEXT", "sessionID")), ("thread_id", ("TEXT", "threadID")),
            ("turn_id", ("TEXT", "turnID")), ("request_id", ("TEXT", "requestID")),
            ("source_path", ("TEXT", "sourcePath")), ("time_precision", ("TEXT", "timePrecision")),
            ("event_date_field", ("TEXT", "eventDateField")),
            ("source_timestamps_json", ("TEXT", "sourceTimestampsJSON")),
            ("duration_milliseconds", ("REAL", "durationMilliseconds")),
            ("cost", ("TEXT", "cost")), ("currency", ("TEXT", "currency")),
            ("usage_origin", ("TEXT", "usageOrigin"))
        ]
        let present = try columns(database, table: "usage_events")
        let columnsToAdd = definitions.map { column, definition in
            DerivedColumn(name: column, type: definition.0,
                          expression: "json_extract(metadata_json,'$.\(definition.1)')")
        } + [sourceUsageColumn] + sourceFieldColumns
        let missing = columnsToAdd.filter { !present.contains($0.name) }
        // Coluna virtual nao guarda dado: expressao alterada (apelido novo)
        // e recriada; sem isso o banco antigo ficaria com a definicao velha.
        let tableSQL = try tableDefinition(database, table: "usage_events")
        let stale = ([sourceUsageColumn] + sourceFieldColumns).filter { present.contains($0.name) && !tableSQL.contains($0.expression) }
        guard !missing.isEmpty || !stale.isEmpty else { return }
        try execute(database, "BEGIN IMMEDIATE")
        var committed = false
        defer { if !committed { rollback(database) } }
        for column in stale {
            try execute(database, "ALTER TABLE usage_events DROP COLUMN \(column.name)")
        }
        for column in missing + stale {
            try execute(database, """
                ALTER TABLE usage_events ADD COLUMN \(column.name) \(column.type)
                  GENERATED ALWAYS AS (\(column.expression)) VIRTUAL
                """)
        }
        try execute(database, "COMMIT")
        committed = true
    }

    /// Campos com nome padronizado tirados do registro original de cada fonte
    /// (`sourceUsageJSON`). Cada coluna junta os apelidos usados pelas
    /// ferramentas; vale para o historico inteiro, sem reimportar.
    struct DerivedColumn {
        let name: String
        let type: String
        let expression: String
    }

    /// Registro original da fonte. Igual ao bruto, ele nao e gravado de novo (`UsageMetadata.encode`): ausente
    /// no JSON vale o `rawUsageJSON`.
    static let sourceUsageExpression = """
        COALESCE(json_extract(metadata_json,'$.sourceUsageJSON'),json_extract(metadata_json,'$.rawUsageJSON'))
        """
    static let sourceUsageColumn = DerivedColumn(
        name: "source_usage_json", type: "TEXT", expression: sourceUsageExpression)

    static let sourceFieldColumns: [DerivedColumn] = [
        ("context_window", "INTEGER", ["recordMetadata.model_context_window", "recordMetadata.context_window",
                                       "recordMetadata.contextWindowSize"]),
        ("finish_reason", "TEXT", ["recordMetadata.finish_reason", "recordMetadata.stop_reason",
                                   "recordMetadata.stopReason", "recordMetadata.finish",
                                   "responseMetadata.finish_reason"]),
        ("response_id", "TEXT", ["recordMetadata.response_id", "recordMetadata.responseId"]),
        ("message_id", "TEXT", ["recordMetadata.message_id", "recordMetadata.assistant_message_id"]),
        ("parent_id", "TEXT", ["recordMetadata.parentId", "recordMetadata.parent_id", "recordMetadata.parentID"]),
        ("root_turn_id", "TEXT", ["recordMetadata.root_turn_id"]),
        ("attempt_index", "INTEGER", ["recordMetadata.attempt_index"]),
        ("api_kind", "TEXT", ["recordMetadata.api"]),
        ("provider_reported", "TEXT", ["recordMetadata.provider", "recordMetadata.provider_id",
                                       "recordMetadata.providerID"]),
        ("ttft_ms", "REAL", ["ttft_ms", "recordMetadata.ttft", "recordMetadata.time_to_first_token_ms"]),
        ("tokens_per_second", "REAL", ["tokens_per_sec"]),
        ("max_mode", "TEXT", ["\"Max Mode\""]),
        ("project_path", "TEXT", ["recordMetadata.cwd", "recordMetadata.path.cwd"]),
        ("git_branch", "TEXT", ["recordMetadata.gitBranch", "recordMetadata.git.branch",
                                "recordMetadata.git_branch"]),
        ("git_commit", "TEXT", ["recordMetadata.git.commit_hash"]),
        ("git_repository", "TEXT", ["recordMetadata.git.repository_url"]),
        ("client_version", "TEXT", ["recordMetadata.version", "recordMetadata.cli_version"]),
        ("client_entrypoint", "TEXT", ["recordMetadata.entrypoint", "recordMetadata.originator"]),
        ("is_sidechain", "INTEGER", ["recordMetadata.isSidechain"]),
        ("service_tier", "TEXT", ["service_tier", "recordMetadata.responseServiceTier"]),
        ("inference_geo", "TEXT", ["inference_geo"]),
        ("api_error_status", "INTEGER", ["recordMetadata.apiErrorStatus", "recordMetadata.errorStatus"]),
        ("is_error", "INTEGER", ["recordMetadata.isError", "recordMetadata.isApiErrorMessage"]),
        ("agent_name", "TEXT", ["recordMetadata.agentName"]),
        ("agent_mode", "TEXT", ["recordMetadata.agent_mode", "recordMetadata.agent", "recordMetadata.mode"])
    ].map { column, type, paths in
        let source = "(\(sourceUsageExpression))"
        let options = paths.map { "json_extract(\(source),'$.\($0)')" }
        let value = options.count == 1 ? options[0] : "COALESCE(\(options.joined(separator: ",")))"
        return DerivedColumn(name: column, type: type,
                             expression: "CASE WHEN json_valid(\(source)) THEN \(value) END")
    }

    static func createSchema(_ database: OpaquePointer) throws {
        try execute(
            database,
            """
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

    static func upgradeSchema(_ database: OpaquePointer) throws {
        try execute(database, "BEGIN IMMEDIATE")
        var migrated = false
        defer { if !migrated { rollback(database) } }
        if !(try columns(database, table: "usage_events")).contains("legacy_import") {
            try execute(database, "ALTER TABLE usage_events ADD COLUMN legacy_import TEXT")
        }
        try execute(
            database,
            """
            CREATE TABLE IF NOT EXISTS usage_legacy_imports(path TEXT PRIMARY KEY,stamp TEXT NOT \
            NULL,warning TEXT,snapshot BLOB)
            """
        )
        if !(try columns(database, table: "usage_legacy_imports")).contains("warning") {
            try execute(database, "ALTER TABLE usage_legacy_imports ADD COLUMN warning TEXT")
        }
        if !(try columns(database, table: "usage_legacy_imports")).contains("snapshot") {
            try execute(database, "ALTER TABLE usage_legacy_imports ADD COLUMN snapshot BLOB")
        }
        try execute(database, "PRAGMA user_version=2; COMMIT")
        migrated = true
    }
}
