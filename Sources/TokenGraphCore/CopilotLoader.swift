import Foundation

/// GitHub Copilot (CLI/agente) guarda o consumo de cada sessao em
/// `~/.copilot/data.db`, tabela `sessions`: `created_at`/`updated_at` em ISO8601,
/// `total_input_tokens`, `total_output_tokens`, `total_cached_tokens`,
/// `total_reasoning_tokens` e `model`.
///
/// Sao TOTAIS acumulados da sessao, sem horario por chamada — por isso sai um
/// evento por sessao, datado no inicio dela (mesma escolha do Hermes). O cache
/// vem SEPARADO do input (como Claude e Pi), entao entra no IN.
enum CopilotLoader {
    static func load(database: URL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent(".copilot/data.db")) throws -> (events: [TokenEvent], detail: String) {
        guard FileManager.default.fileExists(atPath: database.path) else {
            return ([], "Banco do Copilot ausente.")
        }
        // Banco vivo em WAL: leitura direta primeiro e, em falha, copia
        // consistente (mesma politica de MiMo, Devin, Hermes e Antigravity).
        return try SQLite.withSnapshot(of: database, timeout: .seconds(30)) { snapshot in
            let colunas = Set(
                try SQLite.query(snapshot, sql: "PRAGMA table_info(sessions)").compactMap { $0["name"] })
            guard colunas.isSuperset(of: ["created_at", "total_input_tokens", "total_output_tokens"]) else {
                throw LoaderError.message("Copilot: schema de sessions nao suportado.")
            }
            let campos = [
                "id", "model", "created_at", "updated_at", "total_input_tokens", "total_output_tokens",
                "total_cached_tokens", "total_reasoning_tokens"
            ]
            let selecao = campos.map { colunas.contains($0) ? $0 : "NULL AS \($0)" }.joined(separator: ",")
            let rows = try SQLite.query(snapshot, sql: """
                SELECT \(selecao) FROM sessions
                WHERE COALESCE(total_input_tokens, 0) > 0 OR COALESCE(total_output_tokens, 0) > 0
                """)
            var events: [TokenEvent] = []
            var semData = 0
            for row in rows {
                let entrada = Int(row["total_input_tokens"] ?? "") ?? 0
                let saida = Int(row["total_output_tokens"] ?? "") ?? 0
                let cache = Int(row["total_cached_tokens"] ?? "") ?? 0
                let raciocinio = Int(row["total_reasoning_tokens"] ?? "") ?? 0
                guard let data = JSONValue.date(row["created_at"]) ?? JSONValue.date(row["updated_at"]) else {
                    semData += 1
                    continue
                }
                let entradaComCache = entrada.addingReportingOverflow(cache)
                let saidaComRaciocinio = saida.addingReportingOverflow(raciocinio)
                let total = entradaComCache.partialValue.addingReportingOverflow(saidaComRaciocinio.partialValue)
                guard !entradaComCache.overflow, !saidaComRaciocinio.overflow, !total.overflow,
                      total.partialValue > 0 else { continue }
                events.append(TokenEvent(
                    date: data, tool: .copilot, model: row["model"] ?? "",
                    input: entradaComCache.partialValue, output: saidaComRaciocinio.partialValue,
                    cache: cache, total: total.partialValue))
            }
            events.sort { $0.date < $1.date }
            let detalhe = semData > 0
                ? "Totais por sessao do Copilot; \(semData) sessao(oes) sem data legivel."
                : "Totais por sessao do Copilot (acumulado, datado no inicio da sessao)."
            return (events, detalhe)
        }
    }
}
