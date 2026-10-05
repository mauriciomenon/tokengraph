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
    static func load(
        root: URL = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".gemini/antigravity-cli")
    ) throws -> (events: [TokenEvent], detail: String) {
        let brain = root.appendingPathComponent("brain")
        let conversas: [String]
        do {
            conversas = try FileManager.default.contentsOfDirectory(atPath: brain.path)
        } catch CocoaError.fileReadNoSuchFile {
            return ([], "Pasta de conversas do Antigravity CLI ausente.")
        }
        var events: [TokenEvent] = []
        var lidas = 0
        var semTranscript = 0
        for conversa in conversas.sorted() {
            let transcript =
                brain
                .appendingPathComponent(conversa)
                .appendingPathComponent(transcriptRelativePath)
            guard FileManager.default.fileExists(atPath: transcript.path) else {
                semTranscript += 1
                continue
            }
            lidas += 1
            // O modelo NAO vem no passo: o CLI anota a troca de configuracao no
            // proprio transcript ("Model Selection ... to Gemini 3.8 Flash
            // (High)"). A nota vale do passo em diante — troca no meio da sessao
            // muda so os passos seguintes (regra por-registro), e sessao sem a
            // nota fica sem modelo.
            events.append(contentsOf: try conversationEvents(transcript, session: conversa))
        }
        events.sort { $0.date < $1.date }
        let detalhe: String
        if semTranscript > 0 {
            detalhe =
                "Consumo por passo do CLI do Antigravity; "
                + "\(lidas) conversa(s) lida(s), \(semTranscript) sem transcript."
        } else {
            detalhe = "Consumo por passo do CLI do Antigravity (transcript por conversa)."
        }
        return (events, detalhe)
    }

    private static func conversationEvents(_ transcript: URL, session conversa: String) throws -> [TokenEvent] {
        var events: [TokenEvent] = []
        var modelo = ""
        try FileWalker.forEachJSONL(in: transcript) { linha in
            guard
                let objeto = JSONValue.object(
                    try JSONSerialization.jsonObject(with: Data(linha.utf8)))
            else { return }
            if let texto = JSONValue.string(objeto["content"]),
                let trocado = Self.modeloDaNota(texto) {
                modelo = trocado
            }
            guard
                var evento = try TokenExtractor.checkedEvent(
                    tool: .agy, object: objeto, fallbackModel: modelo)
            else { return }
            evento.metadata?.requestedModel = modelo.isEmpty ? nil : modelo
            evento.metadata?.effectiveModel = nil
            evento.metadata?.modelOrigin = modelo.isEmpty ? nil : "selected"
            evento.metadata?.sessionID = conversa
            evento.metadata?.sourcePath = transcript.path
            events.append(evento)
        }
        return events
    }

    /// Modelo a partir da nota de configuracao do transcript:
    /// "The user changed setting `Model Selection` from None to Gemini 3.8
    /// Flash (High)." O nome legivel vai ate o fim da FRASE — o corte e em ponto
    /// seguido de espaco, porque o nome tem ponto de versao ("3.8") no meio. O
    /// agrupamento de variantes do app cuida do sufixo de esforco.
    static func modeloDaNota(_ texto: String) -> String? {
        guard texto.contains("<USER_SETTINGS_CHANGE>"), texto.contains("Model Selection"),
            let faixa = texto.range(of: " to ")
        else { return nil }
        let resto = texto[faixa.upperBound...]
        let frase = resto.components(separatedBy: ". ").first ?? ""
        let linha = frase.split(separator: "\n").first.map(String.init) ?? frase
        let nome = linha.trimmingCharacters(in: CharacterSet(charactersIn: " ."))
        guard !nome.isEmpty, nome.lowercased() != "none" else { return nil }
        return nome
    }

    /// Caminho canonico do transcript dentro de cada conversa.
    static let transcriptRelativePath = ".system_generated/logs/transcript.jsonl"
}
