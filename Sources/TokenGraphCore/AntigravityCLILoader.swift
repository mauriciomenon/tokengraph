import Foundation

/// Agy e o CLI do Antigravity. O consumo por passo fica no transcript de cada
/// conversa (`brain/<conversa>/.system_generated/logs/transcript.jsonl`), dentro
/// de uma pasta OCULTA — a varredura pula pasta oculta (`skipsHiddenFiles`), e
/// por isso a ferramenta aparecia instalada e sem consumo.
///
/// Este loader NAO usa o banco do CLI: ele varre `brain/` direto (com
/// `contentsOfDirectory`, que nao pula pasta oculta) e le o caminho canonico de
/// cada conversa. Assim nao depende de SQLite nem do indice estar atualizado —
/// o indice (`conversation_summaries.db`) serve so de carimbo da varredura.
///
/// Campo por passo (dado real): `created_at`, `input_tokens`, `output_tokens` e
/// `cache_read_tokens` SEPARADO do input, como Claude e Pi — o cache entra no IN
/// pelo `TokenExtractor`.
enum AntigravityCLILoader {
    static func load(root: URL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent(".gemini/antigravity-cli")) throws -> (events: [TokenEvent], detail: String) {
        let brain = root.appendingPathComponent("brain")
        let conversas: [String]
        do {
            conversas = try FileManager.default.contentsOfDirectory(atPath: brain.path)
        } catch {
            return ([], "Pasta de conversas do Antigravity CLI ausente.")
        }
        var events: [TokenEvent] = []
        var lidas = 0
        var semTranscript = 0
        for conversa in conversas.sorted() {
            let transcript = brain
                .appendingPathComponent(conversa)
                .appendingPathComponent(transcriptRelativePath)
            guard FileManager.default.fileExists(atPath: transcript.path) else {
                semTranscript += 1
                continue
            }
            lidas += 1
            try FileWalker.forEachJSONL(in: transcript) { linha in
                guard let objeto = JSONValue.object(
                    try JSONSerialization.jsonObject(with: Data(linha.utf8))),
                    let evento = TokenExtractor.event(tool: .agy, object: objeto) else { return }
                events.append(evento)
            }
        }
        events.sort { $0.date < $1.date }
        let detalhe: String
        if semTranscript > 0 {
            detalhe = "Consumo por passo do CLI do Antigravity; "
                + "\(lidas) conversa(s) lida(s), \(semTranscript) sem transcript."
        } else {
            detalhe = "Consumo por passo do CLI do Antigravity (transcript por conversa)."
        }
        return (events, detalhe)
    }

    /// Caminho canonico do transcript dentro de cada conversa.
    static let transcriptRelativePath = ".system_generated/logs/transcript.jsonl"
}
