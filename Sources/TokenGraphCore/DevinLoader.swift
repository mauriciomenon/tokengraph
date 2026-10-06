import Foundation

// Devin registra o uso de tokens por resposta do agente no banco do CLI.
// As GUIs Devin.app e Devin - Next.app compartilham o mesmo motor e o mesmo
// banco; os state.vscdb delas guardam apenas estado de extensoes.
enum DevinLoader {
    static func load(
        database: URL = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".local/share/devin/cli/sessions.db"),
        historicalEvents: [TokenEvent] = []
    ) throws -> (events: [TokenEvent], detail: String) {
        guard FileManager.default.fileExists(atPath: database.path) else { return ([], "Banco Devin ausente.") }
        // Banco grande e frequentemente vivo: leitura direta primeiro e, em
        // falha, copia consistente com folga de tempo maior que o padrao.
        return try SQLite.withSnapshot(of: database, timeout: .seconds(30)) { snapshot in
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
            let rows = try SQLite.query(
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
                    s.model AS session_model
                    FROM message_nodes m LEFT JOIN sessions s ON s.id = m.session_id
                    WHERE json_valid(m.chat_message)
                    AND json_extract(m.chat_message, '$.metadata.metrics') IS NOT NULL
                    """)
            var loaded = try events(from: rows, source: database)
            loaded.events = try reconcileMessages(loaded.events, historicalEvents: historicalEvents)
            try validateIdentityPromotion(events: loaded.events, historicalEvents: historicalEvents)
            let unresolved = historicalEvents.filter {
                $0.tool == .devin && $0.sourceEventID == nil && $0.metadata?.requestID == nil
            }.count
            if unresolved > 0 {
                loaded.detail += " Historico sem identidade/horario proprio recuperavel preservado: \(unresolved)."
            }
            return loaded
        }
    }

    /// Geradores auxiliares do proprio Devin (compactacao e resumo de contexto):
    /// consumo real da conversa, atribuido ao modelo padrao da sessao.
    private static let auxiliaryGenerators: Set<String> = ["compactor", "summarizer"]

    /// O modelo efetivo e o da resposta (generation_model); sessions.model guarda
    /// o modelo com que a sessao nasceu e nao muda quando o seletor troca de
    /// modelo no meio da conversa, por isso serve apenas de fallback.
    private static func effectiveModel(generation: String?, session: String?) -> String {
        guard let generation, !generation.isEmpty, !auxiliaryGenerators.contains(generation) else {
            return session ?? ""
        }
        return generation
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
            let usage = row["raw_usage"].flatMap { JSONValue.parse(Data($0.utf8)) }.flatMap(JSONValue.object) ?? [:]
            let model = effectiveModel(generation: generation, session: row["session_model"])
            let reported = generation.map { !$0.isEmpty && !auxiliaryGenerators.contains($0) } ?? false
            var metadata = try UsageMetadataCapture.capture(
                usage: usage, record: row, model: model,
                origin: reported ? "reported" : "session",
                source: source, precision: responseDate == nil ? "storage" : "event",
                dateField: responseDate == nil ? "created_at" : "response_created_at")
            metadata.sessionModel = row["session_model"]
            events.append(
                TokenEvent(
                    date: date, tool: .devin, model: model,
                    input: fullInput, output: output, cache: cache, total: total,
                    sourceEventID: JSONValue.string(row["message_id"]).map {
                        "\(row["session_id"] ?? ""):message:\($0)"
                    } ?? row["source_id"].map { "\(row["session_id"] ?? ""):\($0)" }, metadata: metadata
                ))
        }
        let detail =
            "Uso por resposta unica do agente, no horario proprio da resposta, incluindo subagentes. "
            + "Copias de nodes da mesma mensagem nao sao chamadas adicionais. "
            + "As GUIs Devin e Devin - Next compartilham este banco do CLI. "
            + "Modelo efetivo por resposta (generation_model), com fallback para o modelo da sessao; "
            + "passos auxiliares (compactor, summarizer) contam no modelo da sessao: \(auxiliary). "
            + "Cache de leitura e de criacao entra no IN, conforme a fonte. "
            + "Respostas sem consumo positivo: \(withoutUse); sem data valida: \(withoutDate). "
            + "Respostas sem horario proprio da resposta: \(storageDates), atribuidas apenas a gravacao."
        return (events, detail)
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
