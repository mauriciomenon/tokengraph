import Foundation

/// Resultado da leitura completa de skills, guardado no cache para Ajustes.
public struct SkillDeepScanReport: Codable, Sendable, Equatable {
    public var date: Date
    public var seconds: Double
    /// Eventos de skill por ferramenta antes e depois da leitura.
    public var before: [String: Int]
    public var after: [String: Int]

    /// Chamadas novas por ferramenta, da maior para a menor (so as que cresceram).
    public var novas: [(tool: String, count: Int)] {
        after.compactMap { tool, total in
            let diferenca = total - (before[tool] ?? 0)
            return diferenca > 0 ? (tool, diferenca) : nil
        }
        .sorted { $0.count > $1.count || ($0.count == $1.count && $0.tool < $1.tool) }
    }
}

/// Leitura completa, so por pedido em Ajustes: rele do zero todas as fontes de
/// skill (carimbos zerados) e abre as fontes pesadas que o fluxo normal nao le,
/// o rollout do Zcode (dezenas de GB) e as transcricoes do Cursor.
extension SkillUsageLoader {
    /// Leitura normal e completa gravam o mesmo cache: uma de cada vez.
    static let carga = NSLock()

    public static func deepScan() throws -> SkillDeepScanReport {
        carga.lock()
        defer { carga.unlock() }
        // Leitura completa usa o levantamento do momento, nao o guardado.
        let indice = installedInjectionIndex(fresh: true)
        return try deepScan(
            cacheURL: cacheURL, sources: sources(), fileSources: fileSources(injection: indice),
            heavy: heavySources(injection: indice), mirror: AppPaths.archiveFile)
    }

    /// Ultima leitura completa gravada no cache (nil quando nunca rodou).
    public static func lastDeepScan() -> SkillDeepScanReport? {
        (try? loadCache(from: cacheURL, mirror: AppPaths.archiveFile))?.leituraCompleta
    }

    static func deepScan(
        cacheURL: URL, sources: [DatabaseSource], fileSources: [FileSkillSource],
        heavy: [FileSkillSource], mirror: URL?
    ) throws -> SkillDeepScanReport {
        let inicio = Date()
        var cache = try loadCache(from: cacheURL, mirror: mirror)
        let antes = contagemPorFerramenta(cache.events)
        // Carimbos zerados: cada fonte, normal ou pesada, e relida inteira. Os
        // eventos ficam; a releitura troca os mesmos (data e nome) sem duplicar.
        cache.stamps = [:]
        cache.stamp = nil
        cache.fileStamps = [:]
        try saveCache(cache, to: cacheURL, mirror: mirror)
        let eventos = try load(
            cacheURL: cacheURL, sources: sources, fileSources: fileSources + heavy, mirror: mirror)
        let relatorio = SkillDeepScanReport(
            date: inicio, seconds: Date().timeIntervalSince(inicio),
            before: antes, after: contagemPorFerramenta(eventos))
        var relida = try loadCache(from: cacheURL, mirror: mirror)
        relida.leituraCompleta = relatorio
        try saveCache(relida, to: cacheURL, mirror: mirror)
        return relatorio
    }

    private static func contagemPorFerramenta(_ eventos: [SkillEvent]) -> [String: Int] {
        eventos.reduce(into: [:]) { $0[$1.tool, default: 0] += 1 }
    }

    // MARK: - Fontes pesadas

    static func heavySources(injection: SkillInjectionIndex = .empty) -> [FileSkillSource] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return [
            FileSkillSource(
                id: "zcode-rollout", tool: ToolID.zcode.rawValue,
                roots: [home.appendingPathComponent(".zcode/cli/rollout")], extensions: ["jsonl"],
                accepts: { $0.lastPathComponent.hasPrefix("model-io-") }, parse: parseZcodeRollout,
                injection: injection),
            FileSkillSource(
                id: "cursor-transcripts", tool: ToolID.cursor.rawValue,
                roots: [home.appendingPathComponent(".cursor/projects")], extensions: ["jsonl"],
                needles: [cursorHooksOpen], accepts: { $0.path.contains("/agent-transcripts/") },
                parse: parseCursorTranscript, injection: injection)
        ]
    }

    /// Marca do contexto de hook no Zcode (mensagem do pedido, nao a descricao das ferramentas).
    static let zcodeHookMarker = "SessionStart hook additional context"
    /// Contexto de hooks no Cursor, dentro da mensagem do usuario.
    static let cursorHooksOpen = "<hooks_context"
    static let cursorHooksClose = "</hooks_context>"
    /// Quanto do texto depois da marca o reconhecimento olha. O bloco de hooks real passa de 36 KB
    /// (regras, MCPs, catalogo) com a skill no fim; o limite so protege de linha anormal.
    static let injectionWindow = 1024 * 1024

    private struct Parar: Error {}

    /// Rollout do Zcode: um arquivo por sessao, uma linha por pedido ao modelo,
    /// com o contexto inteiro (sessao de ate 14 GB). A skill injetada pelo hook
    /// ja esta no primeiro pedido: le so o comeco do arquivo e conta uma vez por
    /// sessao, com a data e o modelo desse pedido. So vale o texto do hook nas
    /// mensagens do pedido; a descricao das ferramentas tambem cita "full content of".
    static func parseZcodeRollout(_ file: URL, _ source: FileSkillSource) throws -> [SkillEvent] {
        var eventos: [SkillEvent] = []
        var linhas = 0
        do {
            try FileWalker.forEachJSONL(in: file, maxBytes: 64 * 1024 * 1024) { line in
                linhas += 1
                // Linha de varios MB: decodifica uma vez e so quando tem a marca do hook.
                let record = line.contains(zcodeHookMarker) ? object(line) : nil
                let skills = record.map { zcodeHookSkills($0, index: source.injection) } ?? []
                if !skills.isEmpty, let record,
                    let date = JSONValue.date(record["completedAt"]) ?? JSONValue.date(record["startedAt"]) {
                    let modelo = JSONValue.object(record["model"]).flatMap { JSONValue.string($0["modelId"]) }
                    eventos = skills.map {
                        SkillEvent(
                            skill: $0, model: modelo.map(Aggregation.normalizedModel) ?? "", date: date,
                            tool: source.tool)
                    }
                    throw Parar()
                }
                if linhas >= 20 { throw Parar() }
            }
        } catch is Parar {}
        return eventos
    }

    /// Skills no texto do hook das mensagens do pedido do Zcode (`request.body.messages` ou
    /// `request.messages`, conteudo em texto ou em partes `text`), depois da marca do hook.
    static func zcodeHookSkills(_ record: [String: Any], index: SkillInjectionIndex) -> [String] {
        let pedido = JSONValue.object(record["request"]) ?? [:]
        let corpo = JSONValue.object(pedido["body"]) ?? [:]
        let mensagens = ((corpo["messages"] as? [Any]) ?? []) + ((pedido["messages"] as? [Any]) ?? [])
        var nomes: [String] = []
        // `request.body.messages` e `request.messages` repetem as mesmas mensagens: cada texto uma vez.
        var vistos = Set<String>()
        for mensagem in mensagens.compactMap(JSONValue.object) {
            let partes = (mensagem["content"] as? [Any])?.compactMap {
                JSONValue.object($0).flatMap { JSONValue.string($0["text"]) }
            } ?? JSONValue.string(mensagem["content"]).map { [$0] } ?? []
            for texto in partes where vistos.insert(texto).inserted {
                guard let marca = texto.range(of: zcodeHookMarker) else { continue }
                let trecho = String(texto[marca.upperBound...].prefix(injectionWindow))
                nomes += injectedSkills(in: trecho, index: index).filter { !nomes.contains($0) }
            }
        }
        return nomes
    }

    /// Transcricao do Cursor (agent-transcripts): sem horario por linha; a
    /// skill injetada conta uma vez por conversa, na data de criacao do arquivo.
    /// So vale o trecho `<hooks_context>` das mensagens do usuario; pedido que
    /// cita uma skill nao e injecao.
    static func parseCursorTranscript(_ file: URL, _ source: FileSkillSource) throws -> [SkillEvent] {
        var nomes: [String] = []
        try FileWalker.forEachJSONL(in: file, requiring: source.needles.map { Data($0.utf8) }) { line in
            guard let record = object(line), JSONValue.string(record["role"]) == "user",
                let message = JSONValue.object(record["message"])
            else { return }
            let textos = (message["content"] as? [Any])?.compactMap {
                JSONValue.object($0).flatMap { JSONValue.string($0["text"]) }
            } ?? JSONValue.string(message["content"]).map { [$0] } ?? []
            for texto in textos {
                // Todos os blocos fechados; tag citada sem fechar (num pedido) nao e contexto de hook.
                var resto = texto[...]
                while let abre = resto.range(of: cursorHooksOpen),
                    let fim = resto[abre.upperBound...].range(of: cursorHooksClose) {
                    let bloco = String(resto[abre.upperBound..<fim.lowerBound].prefix(injectionWindow))
                    nomes += injectedSkills(in: bloco, index: source.injection)
                    resto = resto[fim.upperBound...]
                }
            }
        }
        guard !nomes.isEmpty else { return [] }
        let valores = try? file.resourceValues(forKeys: [.creationDateKey, .contentModificationDateKey])
        guard let date = valores?.creationDate ?? valores?.contentModificationDate else { return [] }
        var vistos = Set<String>()
        return nomes.filter { vistos.insert($0).inserted }
            .map { SkillEvent(skill: $0, model: "", date: date, tool: source.tool) }
    }
}
