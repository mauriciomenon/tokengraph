import Foundation

// Devin registra o uso de tokens por resposta do agente no banco do CLI.
// As GUIs Devin.app e Devin - Next.app compartilham o mesmo motor e o mesmo
// banco; os state.vscdb delas guardam apenas estado de extensoes.
enum DevinLoader {
    static func load(database: URL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent(".local/share/devin/cli/sessions.db")) throws -> (events: [TokenEvent], detail: String) {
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
            let rows = try SQLite.query(snapshot, sql: """
                SELECT m.created_at AS created_at,
                json_extract(m.chat_message, '$.metadata.metrics.input_tokens') AS input_tokens,
                json_extract(m.chat_message, '$.metadata.metrics.output_tokens') AS output_tokens,
                json_extract(m.chat_message, '$.metadata.metrics.cache_read_tokens') AS cache_read_tokens,
                json_extract(m.chat_message, '$.metadata.metrics.cache_creation_tokens') AS cache_creation_tokens,
                s.model AS model
                FROM message_nodes m LEFT JOIN sessions s ON s.id = m.session_id
                WHERE json_valid(m.chat_message)
                AND json_extract(m.chat_message, '$.metadata.metrics') IS NOT NULL
                """)
            return try events(from: rows)
        }
    }

    private static func events(from rows: [[String: String]]) throws -> (events: [TokenEvent], detail: String) {
        var events: [TokenEvent] = []
        var withoutUse = 0
        var withoutDate = 0
        for row in rows {
            let input = try DatabaseUsage.count(row["input_tokens"])
            let output = try DatabaseUsage.count(row["output_tokens"])
            let cacheRead = try DatabaseUsage.count(row["cache_read_tokens"])
            let cacheCreation = try DatabaseUsage.count(row["cache_creation_tokens"])
            let cache = try DatabaseUsage.sum([cacheRead, cacheCreation])
            let fullInput = try DatabaseUsage.sum([input, cache])
            let total = try DatabaseUsage.sum([fullInput, output])
            guard total > 0 else { withoutUse += 1; continue }
            guard let date = DatabaseUsage.date(row["created_at"]) else { withoutDate += 1; continue }
            events.append(TokenEvent(
                date: date, tool: .devin, model: row["model"] ?? "",
                input: fullInput, output: output, cache: cache, total: total
            ))
        }
        let detail =
            "Uso por resposta do agente, atribuido ao momento da mensagem, incluindo subagentes. "
            + "As GUIs Devin e Devin - Next compartilham este banco do CLI. "
            + "Cache de leitura e de criacao entra no IN, conforme a fonte. "
            + "Respostas sem consumo positivo: \(withoutUse); sem data valida: \(withoutDate)."
        return (events, detail)
    }
}
