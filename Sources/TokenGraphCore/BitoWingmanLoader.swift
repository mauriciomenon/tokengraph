import Foundation

/// Uso do Bito Wingman: o proprio aplicativo guarda uma linha por requisicao em
/// `~/.bitowingman/data/bito-wingman.db`, tabela `llm_request_tracking`, com
/// entrada, saida e cache em tokens. O modelo vem preenchido quando existe; a
/// origem deixa os campos vazios, entao o evento sai sem modelo em vez de
/// receber um rotulo inventado.
enum BitoWingmanLoader {
    static func load(
        database: URL = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".bitowingman/data/bito-wingman.db")
    ) throws -> (events: [TokenEvent], detail: String?) {
        guard FileManager.default.fileExists(atPath: database.path) else {
            return ([], "Banco do Bito Wingman ausente.")
        }
        return try SQLite.withSnapshot(of: database, timeout: .seconds(30)) { snapshot in
            let rows = try SQLite.query(snapshot, sql: """
                SELECT timestamp, input_tokens, output_tokens,
                cache_creation_input_tokens, cache_read_input_tokens, model
                FROM llm_request_tracking
                WHERE success = 1
                ORDER BY timestamp
                """)
            var events: [TokenEvent] = []
            for row in rows {
                guard let date = DatabaseUsage.date(row["timestamp"]) else { continue }
                let input = Int(row["input_tokens"] ?? "") ?? 0
                let output = Int(row["output_tokens"] ?? "") ?? 0
                let cacheCriado = Int(row["cache_creation_input_tokens"] ?? "") ?? 0
                let cacheLido = Int(row["cache_read_input_tokens"] ?? "") ?? 0
                let total = input + output + cacheCriado + cacheLido
                guard total > 0 else { continue }
                let model = Aggregation.normalizedModel(row["model"] ?? "")
                events.append(
                    TokenEvent(
                        date: date, tool: .bito, model: model,
                        input: input + cacheCriado + cacheLido, output: output,
                        cache: cacheCriado + cacheLido, total: total)
                )
            }
            return (events, "Uso por requisicao reportado pelo Bito Wingman (llm_request_tracking).")
        }
    }
}
