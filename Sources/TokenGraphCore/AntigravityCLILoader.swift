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
    /// 1: a nota de troca de modelo passou a valer so no ultimo bloco `<USER_SETTINGS_CHANGE>` (antes, o primeiro
    /// " to " da mensagem). Um cache sem esta versao faz so o Agy ser relido; as linhas antigas saem por identidade.
    static let readerVersion = 1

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
        // O que a leitura antiga (primeiro " to " do texto) teria gravado: ver `modeloLegadoDaNota`.
        var modeloLegado = ""
        try FileWalker.forEachJSONL(in: transcript) { linha in
            guard
                let objeto = JSONValue.object(
                    try JSONSerialization.jsonObject(with: Data(linha.utf8)))
            else { return }
            if let texto = JSONValue.string(objeto["content"]) {
                if let trocado = Self.modeloDaNota(texto) { modelo = trocado }
                if let legado = Self.modeloLegadoDaNota(texto) { modeloLegado = legado }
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
            try Self.aposentarLinhaComModeloErrado(&evento, legado: modeloLegado)
            events.append(evento)
        }
        return events
    }

    /// Evento gravado antes da correcao tem o modelo errado na identidade (o modelo entra no fingerprint) e
    /// nao tem id da fonte: sem isto o corrigido entraria como linha nova e a antiga continuaria contando.
    /// O fingerprint da versao errada vai em `supersededLegacyFingerprints` e o gravador a aposenta.
    static func aposentarLinhaComModeloErrado(_ evento: inout TokenEvent, legado: String) throws {
        guard !legado.isEmpty, legado != evento.model else { return }
        var errado = evento
        errado.model = legado
        let antigo = try UsageIdentity.fingerprint(errado, normalizedModel: Aggregation.normalizedModel(legado))
        guard antigo != (try UsageIdentity.fingerprint(evento)) else { return }
        evento.metadata?.supersededLegacyFingerprints = [antigo]
    }

    /// Modelo a partir da nota de configuracao do transcript:
    /// "The user changed setting `Model Selection` from None to Gemini 3.8
    /// Flash (High)." O nome legivel vai ate o fim da FRASE — o corte e em ponto
    /// seguido de espaco, porque o nome tem ponto de versao ("3.8") no meio. O
    /// agrupamento de variantes do app cuida do sufixo de esforco.
    ///
    /// So vale a nota que o proprio CLI acrescenta no fim da mensagem, dentro do ultimo bloco
    /// `<USER_SETTINGS_CHANGE>`, e a frase exata "`Model Selection` from X to Y". O pedido do usuario pode
    /// citar esses marcadores e conter " to " (era o caso de um pedido que mandava ler este repositorio).
    static func modeloDaNota(_ texto: String) -> String? {
        guard let abre = texto.range(of: "<USER_SETTINGS_CHANGE>", options: .backwards) else { return nil }
        var bloco = texto[abre.upperBound...]
        if let fecha = bloco.range(of: "</USER_SETTINGS_CHANGE>") { bloco = bloco[..<fecha.lowerBound] }
        guard let marca = bloco.range(of: "`Model Selection` from "),
            let faixa = bloco[marca.upperBound...].range(of: " to ")
        else { return nil }
        let nome = nomeAteOFimDaFrase(bloco[faixa.upperBound...])
        guard !nome.isEmpty, nome.lowercased() != "none", ModelNameCheck.isPlausible(nome) else { return nil }
        return nome
    }

    private static func nomeAteOFimDaFrase(_ resto: Substring) -> String {
        let frase = resto.components(separatedBy: ". ").first ?? ""
        let linha = frase.split(separator: "\n").first.map(String.init) ?? frase
        return linha.trimmingCharacters(in: CharacterSet(charactersIn: " ."))
    }

    /// Leitura ANTERIOR a correcao (primeiro " to " depois dos marcadores, em qualquer lugar do texto). So
    /// serve para reencontrar a identidade das linhas ja gravadas com o modelo errado.
    static func modeloLegadoDaNota(_ texto: String) -> String? {
        guard texto.contains("<USER_SETTINGS_CHANGE>"), texto.contains("Model Selection"),
            let faixa = texto.range(of: " to ")
        else { return nil }
        let nome = nomeAteOFimDaFrase(texto[faixa.upperBound...])
        guard !nome.isEmpty, nome.lowercased() != "none" else { return nil }
        return nome
    }

    /// Caminho canonico do transcript dentro de cada conversa.
    static let transcriptRelativePath = ".system_generated/logs/transcript.jsonl"
}
