import Foundation

// Devin registra o uso de tokens por resposta do agente no banco do CLI.
// As GUIs Devin.app e Devin - Next.app compartilham o mesmo motor e o mesmo
// banco; os state.vscdb delas guardam apenas estado de extensoes.
enum DevinLoader {
    static let readerVersion = 3

    static func load(
        database: URL = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".local/share/devin/cli/sessions.db"),
        historicalEvents: [TokenEvent] = []
    ) throws -> (events: [TokenEvent], detail: String) {
        guard FileManager.default.fileExists(atPath: database.path) else { return ([], "Banco Devin ausente.") }
        // Banco grande e frequentemente vivo: leitura direta primeiro e, em
        // falha, copia consistente, com prazo proporcional ao tamanho.
        return try SQLite.withSnapshot(of: database) { snapshot in
            var loaded = try events(from: readRows(snapshot), source: database)
            loaded.events = try reconcileMessages(loaded.events, historicalEvents: historicalEvents)
            try validateIdentityPromotion(events: loaded.events, historicalEvents: historicalEvents)
            let reconciled = Set(loaded.events.flatMap { $0.metadata?.supersededLegacyFingerprints ?? [] })
            var unresolved = 0
            var ambiguous = 0
            for event in historicalEvents where event.tool == .devin && event.sourceEventID == nil {
                if JSONValue.string(event.metadata?.requestID) == nil {
                    unresolved += 1
                } else if !reconciled.contains(try UsageIdentity.fingerprint(event)) {
                    ambiguous += 1
                }
            }
            if unresolved > 0 {
                loaded.detail += " Historico sem identidade/horario proprio recuperavel preservado: \(unresolved)."
            }
            if ambiguous > 0 {
                loaded.detail += " Historico com request ausente ou ambiguo, sem correspondencia comprovada: "
                    + "\(ambiguous); consumo historico preservado."
            }
            return loaded
        }
    }

    private static func readRows(_ snapshot: SQLite.ReadSession) throws -> [[String: String]] {
        let messageColumns = Set(
            try SQLite.query(snapshot, sql: "PRAGMA table_info(message_nodes)").compactMap { $0["name"] })
        let sessionColumns = Set(
            try SQLite.query(snapshot, sql: "PRAGMA table_info(sessions)").compactMap { $0["name"] })
        guard messageColumns.isSuperset(of: ["session_id", "chat_message", "created_at"]),
            sessionColumns.isSuperset(of: ["id", "model"])
        else {
            throw LoaderError.message("Devin: schema do banco nao suportado.")
        }
        let identityColumn =
            ["id", "node_id"].first(where: messageColumns.contains).map { "m.\($0)" } ?? "NULL"
        // Contexto da sessao, quando o schema traz: pasta, modo do agente e backend.
        let sessionContext = [("working_directory", "cwd"), ("agent_mode", "agent_mode"),
                              ("backend_type", "backend_type")]
            .map { column, alias in sessionColumns.contains(column) ? "s.\(column) AS \(alias)," : "" }
            .joined(separator: " ")
        let nodeMetadata = messageColumns.contains("metadata")
            ? "CASE WHEN json_valid(m.metadata) THEN json_remove(m.metadata,'$.extensions') END" : "NULL"
        return try SQLite.query(
            snapshot,
            sql: """
                SELECT \(identityColumn) AS source_id, m.session_id AS session_id, m.created_at AS created_at,
                json_extract(m.chat_message, '$.message_id') AS message_id,
                json_extract(m.chat_message, '$.metadata.created_at') AS response_created_at,
                json_type(m.chat_message, '$.metadata.created_at') AS response_date_type,
                json_extract(m.chat_message, '$.metadata.started_generation_at') AS started_generation_at,
                json_extract(m.chat_message, '$.metadata.metrics') AS raw_usage,
                json_extract(m.chat_message, '$.metadata.request_id') AS request_id,
                json_extract(m.chat_message, '$.metadata.metrics.input_tokens') AS input_tokens,
                json_extract(m.chat_message, '$.metadata.metrics.output_tokens') AS output_tokens,
                json_extract(m.chat_message, '$.metadata.metrics.cache_read_tokens') AS cache_read_tokens,
                json_extract(m.chat_message, '$.metadata.metrics.cache_creation_tokens') AS cache_creation_tokens,
                json_extract(m.chat_message, '$.metadata.generation_model') AS generation_model,
                CASE WHEN json_type(m.chat_message, '$.metadata.response_dimensions') IS NOT NULL
                  THEN json_quote(json_extract(m.chat_message, '$.metadata.response_dimensions'))
                  END AS response_dimensions,
                CASE WHEN json_type(m.chat_message, '$.metadata.finish_reason') IS NOT NULL
                  THEN json_quote(json_extract(m.chat_message, '$.metadata.finish_reason')) END AS finish_reason,
                CASE WHEN json_type(m.chat_message, '$.metadata.num_tokens') IS NOT NULL
                  THEN json_quote(json_extract(m.chat_message, '$.metadata.num_tokens')) END AS num_tokens,
                CASE WHEN json_type(m.chat_message, '$.metadata.telemetry') IS NOT NULL
                  THEN json_quote(json_extract(m.chat_message, '$.metadata.telemetry')) END AS telemetry,
                \(nodeMetadata) AS node_metadata, \(sessionContext)
                s.model AS session_model
                FROM message_nodes m LEFT JOIN sessions s ON s.id = m.session_id
                WHERE json_valid(m.chat_message)
                AND json_extract(m.chat_message, '$.metadata.metrics') IS NOT NULL
                """)
    }

    /// O papel auxiliar nao comprova o modelo da sessao.
    static let auxiliaryGenerators: Set<String> = ["compactor", "summarizer"]

    /// O modelo concreto vem da resposta. Sessao so e fallback sem generation_model.
    private static func effectiveModel(
        generation: String?, session: String?, dimensions: [[String: Any]]?
    ) -> (model: String, origin: String) {
        if let generation, !generation.isEmpty, !auxiliaryGenerators.contains(generation) {
            return (generation, "reported")
        }
        if let dimension = dimensions?.first(where: { $0["uid"] as? String == "model" }),
           let kind = JSONValue.object(dimension["kind"]),
           let metric = JSONValue.object(kind["Metric"]),
           let label = JSONValue.string(metric["value"]) {
            return (label, "response_dimensions")
        }
        if let generation, !generation.isEmpty { return (generation, "auxiliary") }
        return (session ?? "", "session")
    }

    private static func events(from rows: [[String: String]], source: URL) throws -> (
        events: [TokenEvent], detail: String
    ) {
        var events: [TokenEvent] = []
        var withoutUse = 0
        var withoutDate = 0
        var storageDates = 0
        var auxiliary = 0
        for row in rows {
            let input = try DatabaseUsage.count(row["input_tokens"])
            let output = try DatabaseUsage.count(row["output_tokens"])
            let cacheRead = try DatabaseUsage.count(row["cache_read_tokens"])
            let cacheCreation = try DatabaseUsage.count(row["cache_creation_tokens"])
            let cache = try DatabaseUsage.sum([cacheRead, cacheCreation])
            let fullInput = try DatabaseUsage.sum([input, cache])
            let total = try DatabaseUsage.sum([fullInput, output])
            guard total > 0 else { withoutUse += 1; continue }
            let responseDate = try responseDate(row)
            storageDates += responseDate == nil ? 1 : 0
            guard let date = responseDate ?? DatabaseUsage.date(row["created_at"]) else {
                withoutDate += 1
                continue
            }
            let generation = row["generation_model"]
            if let generation, auxiliaryGenerators.contains(generation) { auxiliary += 1 }
            let evidence = try responseEvidence(row, source: source, ownDate: responseDate != nil)
            events.append(
                TokenEvent(
                    date: date, tool: .devin, model: evidence.model,
                    input: fullInput, output: output, cache: cache, total: total,
                    sourceEventID: JSONValue.string(row["message_id"]).map {
                        "\(row["session_id"] ?? ""):message:\($0)"
                    } ?? row["source_id"].map { "\(row["session_id"] ?? ""):\($0)" }, metadata: evidence.metadata
                ))
        }
        let detail =
            "Uso por resposta unica do agente, no horario proprio da resposta, incluindo subagentes. "
            + "Copias de nodes da mesma mensagem nao sao chamadas adicionais. "
            + "As GUIs Devin e Devin - Next compartilham este banco do CLI. "
            + "Modelo por resposta (generation_model); auxiliares usam seu rotulo comprovado ou papel, "
            + "sem atribuir o consumo auxiliar ao modelo da sessao: \(auxiliary). "
            + "Cache de leitura e de criacao entra no IN, conforme a fonte. "
            + "Respostas sem consumo positivo: \(withoutUse); sem data valida: \(withoutDate). "
            + "Respostas sem horario proprio da resposta: \(storageDates), atribuidas apenas a gravacao."
        return (events, detail)
    }

    private static func responseEvidence(_ row: [String: String], source: URL, ownDate: Bool) throws
        -> (model: String, metadata: UsageMetadata) {
        var usage = row["raw_usage"].flatMap { JSONValue.parse(Data($0.utf8)) }.flatMap(JSONValue.object) ?? [:]
        var responseMetadata: [String: Any] = [:]
        for field in ["response_dimensions", "finish_reason", "num_tokens", "telemetry"] {
            if let encoded = row[field] {
                responseMetadata[field] = try JSONSerialization.jsonObject(
                    with: Data(encoded.utf8), options: [.fragmentsAllowed])
            }
        }
        if !responseMetadata.isEmpty { usage["responseMetadata"] = responseMetadata }
        if let encoded = row["node_metadata"],
           let node = JSONValue.object(JSONValue.parse(Data(encoded.utf8))) {
            let technical = node.filter { ["summarized_from", "num_tokens_preceding"].contains($0.key) }
            if !technical.isEmpty { usage["nodeMetadata"] = technical }
        }
        let evidence = effectiveModel(generation: row["generation_model"], session: row["session_model"],
                                      dimensions: responseMetadata["response_dimensions"] as? [[String: Any]])
        var metadata = try UsageMetadataCapture.capture(
            usage: usage, record: row, model: evidence.model, origin: evidence.origin,
            source: source, precision: ownDate ? "event" : "storage",
            dateField: ownDate ? "response_created_at" : "created_at")
        metadata.sessionModel = row["session_model"]
        return (evidence.model, metadata)
    }

    private static func responseDate(_ row: [String: String]) throws -> Date? {
        guard let value = row["response_created_at"] else { return nil }
        guard !["true", "false", "array", "object"].contains(row["response_date_type"] ?? ""),
              let date = JSONValue.date(value) ?? DatabaseUsage.date(value) else {
            throw LoaderError.message("Devin: horario proprio da resposta invalido; importacao interrompida.")
        }
        return date
    }
}
