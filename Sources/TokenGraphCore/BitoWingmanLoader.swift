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
            let rows = try SQLite.query(
                snapshot,
                sql: """
                    SELECT *
                    FROM llm_request_tracking
                    WHERE success = 1
                    ORDER BY timestamp
                    """)
            var events: [TokenEvent] = []
            for row in rows {
                let input = try DatabaseUsage.count(row["input_tokens"])
                let output = try DatabaseUsage.count(row["output_tokens"])
                let cacheCriado = try DatabaseUsage.count(row["cache_creation_input_tokens"])
                let cacheLido = try DatabaseUsage.count(row["cache_read_input_tokens"])
                let total = try DatabaseUsage.sum([input, output, cacheCriado, cacheLido])
                guard total > 0 else { continue }
                guard let date = DatabaseUsage.date(row["timestamp"]) else {
                    throw LoaderError.message("Bito: consumo sem data valida.")
                }
                let model = row["model"] ?? ""
                events.append(
                    TokenEvent(
                        date: date, tool: .bito, model: model,
                        input: try DatabaseUsage.sum([input, cacheCriado, cacheLido]), output: output,
                        cache: try DatabaseUsage.sum([cacheCriado, cacheLido]), total: total,
                        sourceEventID: row["id"],
                        metadata: try UsageMetadataCapture.capture(
                            usage: row.filter {
                                $0.key.contains("tokens") || $0.key.contains("cost") || $0.key.contains("duration")
                                    || $0.key.contains("latency") || $0.key == "currency"
                            }, record: row, model: model, source: database, dateField: "timestamp"))
                )
            }
            return (events, "Uso por requisicao reportado pelo Bito Wingman (llm_request_tracking).")
        }
    }
}
