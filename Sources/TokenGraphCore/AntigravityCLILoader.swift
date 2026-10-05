import Foundation

/// Agy e o CLI do Antigravity. O consumo por passo fica no transcript de cada
/// conversa (`brain/<conversa>/.system_generated/logs/transcript.jsonl`), que
/// esta dentro de uma pasta OCULTA — e a varredura pula pasta oculta
/// (`skipsHiddenFiles`), motivo pelo qual a ferramenta aparecia instalada e sem
/// consumo nenhum. O indice vem do `conversation_summaries.db` (visivel, no topo
/// da pasta do CLI), que lista as conversas; o transcript e lido direto pelo
/// caminho, sem varredura.
///
/// Campo por passo (dado real): `created_at`, `input_tokens`, `output_tokens` e
/// `cache_read_tokens` SEPARADO do input, como Claude e Pi — o cache entra no IN
/// pelo `TokenExtractor`.
enum AntigravityCLILoader {
    static func load(database: URL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent(".gemini/antigravity-cli/conversation_summaries.db")
    ) throws -> (events: [TokenEvent], detail: String) {
        guard FileManager.default.fileExists(atPath: database.path) else {
            return ([], "Banco do Antigravity CLI ausente.")
        }
        let cliRoot = database.deletingLastPathComponent()
        // Banco vivo do app: leitura direta primeiro e, em falha, copia
        // consistente (mesma politica de MiMo e Devin).
        return try SQLite.withSnapshot(of: database, timeout: .seconds(30)) { snapshot in
            let colunas = Set(
                try SQLite.query(snapshot, sql: "PRAGMA table_info(conversation_summaries)")
                    .compactMap { $0["name"] })
            guard colunas.contains("conversation_id") else {
                throw LoaderError.message("Antigravity CLI: schema do banco nao suportado.")
            }
            let rows = try SQLite.query(
                snapshot, sql: "SELECT conversation_id, app_data_dir FROM conversation_summaries")
            var events: [TokenEvent] = []
            var semTranscricao = 0
            var leram = 0
            for row in rows {
                guard let conversa = row["conversation_id"], !conversa.isEmpty else { continue }
                let transcript = transcriptURL(
                    conversation: conversa, appDataDir: row["app_data_dir"] ?? "", cliRoot: cliRoot)
                guard FileManager.default.fileExists(atPath: transcript.path) else {
                    semTranscricao += 1
                    continue
                }
                leram += 1
                try FileWalker.forEachJSONL(in: transcript) { linha in
                    guard let objeto = JSONValue.object(
                        try JSONSerialization.jsonObject(with: Data(linha.utf8))),
                        let evento = TokenExtractor.event(tool: .agy, object: objeto) else { return }
                    events.append(evento)
                }
            }
            events.sort { $0.date < $1.date }
            let detalhe: String
            if semTranscricao > 0 {
                detalhe = "Consumo por passo do CLI do Antigravity; "
                    + "\(leram) conversa(s) lida(s), \(semTranscricao) sem transcript."
            } else {
                detalhe = "Consumo por passo do CLI do Antigravity (transcript por conversa)."
            }
            return (events, detalhe)
        }
    }

    /// Caminho do transcript canonico de uma conversa. O indice pode trazer o
    /// diretorio de dados do app (`antigravity-cli`); o fallback e a propria
    /// pasta do CLI. Devolve o primeiro caminho que existir (ou o primeiro
    /// candidato, para quem so quer o caminho).
    static func transcriptURL(conversation: String, appDataDir: String, cliRoot: URL) -> URL {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let pasta = ".system_generated/logs/transcript.jsonl"
        var bases: [URL] = []
        if appDataDir.hasPrefix("/") {
            bases.append(URL(fileURLWithPath: appDataDir))
        } else if !appDataDir.isEmpty {
            bases.append(home.appendingPathComponent(".gemini/\(appDataDir)"))
        }
        bases.append(cliRoot)
        let candidatos = bases.map {
            $0.appendingPathComponent("brain/\(conversation)").appendingPathComponent(pasta)
        }
        return candidatos.first { FileManager.default.fileExists(atPath: $0.path) } ?? candidatos[0]
    }
}
