import Foundation

// MiMoCode (CLI mimo e Xiaomi MiMo AI) registra o consumo por passo na
// trajetoria: tabela part, registros "step-finish" com tokens e custo. O
// modelo solicitado vem da ultima mensagem do usuario da sessao (regra
// por-registro), porque as respostas nao carregam o proprio modelo.
enum MimoLoader {
    static func load(
        database: URL = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".local/share/mimocode/mimocode.db")
    ) throws -> (events: [TokenEvent], detail: String) {
        guard FileManager.default.fileExists(atPath: database.path) else { return ([], "Banco MiMoCode ausente.") }
        // Banco vivo em WAL: leitura direta primeiro e, em falha, copia
        // consistente (mesma politica do Devin).
        return try SQLite.withSnapshot(of: database, timeout: .seconds(30)) { snapshot in
            let partColumns = Set(
                try SQLite.query(snapshot, sql: "PRAGMA table_info(part)").compactMap { $0["name"] })
            let messageColumns = Set(
                try SQLite.query(snapshot, sql: "PRAGMA table_info(message)").compactMap { $0["name"] })
            guard partColumns.isSuperset(of: ["message_id", "session_id", "time_created", "data"]),
                messageColumns.isSuperset(of: ["id", "session_id", "time_created", "data"])
            else {
                throw LoaderError.message("MiMo: schema do banco nao suportado.")
            }
            let identityColumn = partColumns.contains("id") ? "p.id" : "json_extract(p.data, '$.id')"
            let rows = try SQLite.query(
                snapshot,
                sql: """
                    SELECT \(identityColumn) AS source_id, p.session_id AS session_id, p.message_id AS message_id,
                    p.time_created AS created_at,
                    json_extract(p.data, '$.tokens') AS raw_usage,
                    json_extract(p.data, '$.cost') AS cost,
                    json_extract(p.data, '$.tokens.input') AS input_tokens,
                    json_extract(p.data, '$.tokens.output') AS output_tokens,
                    json_extract(p.data, '$.tokens.reasoning') AS reasoning_tokens,
                    json_extract(p.data, '$.tokens.cache.read') AS cache_read_tokens,
                    json_extract(p.data, '$.tokens.cache.write') AS cache_write_tokens,
                    (SELECT json_extract(mu.data, '$.model')
                     FROM message mu
                     WHERE mu.session_id = p.session_id
                       AND json_valid(mu.data)
                       AND json_extract(mu.data, '$.role') = 'user'
                       AND json_extract(mu.data, '$.model.modelID') IS NOT NULL
                       AND mu.time_created <= p.time_created
                     ORDER BY mu.time_created DESC LIMIT 1) AS model_info
                    FROM part p
                    WHERE json_valid(p.data)
                    AND json_extract(p.data, '$.type') = 'step-finish'
                    ORDER BY p.time_created
                    """)
            return try events(from: rows, source: database)
        }
    }

    private static func events(from rows: [[String: String]], source: URL) throws -> (
        events: [TokenEvent], detail: String
    ) {
        var events: [TokenEvent] = []
        var withoutUse = 0
        var withoutDate = 0
        var withoutModel = 0
        for row in rows {
            let input = try DatabaseUsage.count(row["input_tokens"])
            let output = try DatabaseUsage.count(row["output_tokens"])
            let reasoning = try DatabaseUsage.count(row["reasoning_tokens"])
            let cacheRead = try DatabaseUsage.count(row["cache_read_tokens"])
            let cacheWrite = try DatabaseUsage.count(row["cache_write_tokens"])
            let cache = try DatabaseUsage.sum([cacheRead, cacheWrite])
            let fullInput = try DatabaseUsage.sum([input, cache])
            // Raciocinio e consumo gerado: soma ao OUT, como no OpenCode.
            let fullOutput = try DatabaseUsage.sum([output, reasoning])
            let total = try DatabaseUsage.sum([fullInput, fullOutput])
            guard total > 0 else { withoutUse += 1; continue }
            guard let date = DatabaseUsage.date(row["created_at"]) else { withoutDate += 1; continue }
            // Modelo e provedor saem da MESMA mensagem escolhida: em consultas
            // separadas a rota podia vir de uma mensagem e o modelo de outra.
            let info = row["model_info"].flatMap { JSONValue.parse(Data($0.utf8)) }.flatMap(JSONValue.object) ?? [:]
            let model = JSONValue.string(info["modelID"]) ?? ""
            let provider = JSONValue.string(info["providerID"])
            if model.isEmpty { withoutModel += 1 }
            events.append(
                TokenEvent(
                    date: date, tool: .mimo, model: model,
                    input: fullInput, output: fullOutput, cache: cache, total: total,
                    provider: provider,
                    sourceEventID: row["source_id"].map { "\(row["session_id"] ?? ""):\($0)" },
                    metadata: try UsageMetadataCapture.capture(
                        usage: row["raw_usage"].flatMap { JSONValue.parse(Data($0.utf8)) }.flatMap(JSONValue.object)
                            ?? [:],
                        record: row, model: model, origin: "selected", source: source, dateField: "created_at")
                ))
        }
        let detail =
            "Uso por passo do agente (step-finish) no banco do MiMoCode, compartilhado pelo CLI mimo "
            + "e pelo Xiaomi MiMo AI. Cache de leitura e de criacao entra no IN; raciocinio soma ao OUT. "
            + "Modelo solicitado pela ultima mensagem do usuario da sessao. "
            + "Passos sem consumo: \(withoutUse); sem data: \(withoutDate); sem modelo: \(withoutModel)."
        return (events.sorted { $0.date < $1.date }, detail)
    }
}
