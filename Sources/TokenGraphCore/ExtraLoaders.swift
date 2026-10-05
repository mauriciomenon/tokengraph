import Foundation

enum ExtraJSONLLoader {
    struct LoadResult {
        var events: [TokenEvent] = []
        var undatedEventCount = 0
    }

    static func eventsFromValue(
        _ value: Any, tool: ToolID, fallback: Date? = nil, onUndated: (() -> Void)? = nil
    ) -> [TokenEvent] {
        do { return try checkedEventsFromValue(value, tool: tool, fallback: fallback, onUndated: onUndated) } catch {
            AppLog.loader.error("Metadados de consumo invalidos: \(error.localizedDescription, privacy: .public)")
            return []
        }
    }

    static func checkedEventsFromValue(
        _ value: Any, tool: ToolID, fallback: Date? = nil, context: SessionContext? = nil,
        onUndated: (() -> Void)? = nil
    ) throws -> [TokenEvent] {
        var events: [TokenEvent] = []
        try collectValue(
            value, tool: tool, context: context ?? SessionContext(date: fallback), onUndated: onUndated, into: &events)
        return events
    }

    static func load(_ tool: ToolID) throws -> [TokenEvent] {
        try loadWithCoverage(tool).events
    }

    static func loadWithCoverage(
        _ tool: ToolID, roots: [URL]? = nil, skipInside: [URL] = []
    ) throws -> LoadResult {
        var result = LoadResult()
        var undated = 0
        // Extensoes do catalogo da ferramenta que este loader sabe ler: a lista
        // fixa fazia uma origem valida (`.json`, por exemplo) passar na validacao
        // e nao entrar na leitura.
        // Raizes EXPLICITAS (origens customizadas) valem para qualquer
        // ferramenta: o catalogo de uma ferramenta de banco nao tem json/jsonl e
        // a pasta declarada pelo usuario era aceita na tela e nao lida.
        let catalogo = UsageSources.extensions(for: tool).intersection(["json", "jsonl"])
        let lidas = roots != nil && catalogo.isEmpty ? Set(["json", "jsonl"]) : catalogo
        let gerenciador = FileManager.default
        // Subarvores cobertas por outro carregador (raiz canonica dentro de uma
        // origem declarada): puladas aqui para nao contar o mesmo arquivo 2x.
        let puladas = skipInside.map { $0.resolvingSymlinksInPath().path }
        func pulada(_ arquivo: URL) -> Bool {
            let caminho = arquivo.resolvingSymlinksInPath().path
            return puladas.contains { caminho == $0 || caminho.hasPrefix($0 + "/") }
        }
        for root in roots ?? tool.sessionRoots {
            guard !pulada(root) else { continue }
            var ehPasta: ObjCBool = false
            gerenciador.fileExists(atPath: root.path, isDirectory: &ehPasta)
            if !ehPasta.boolValue {
                // Raiz que e ARQUIVO: le pela extensao. Antes so `jsonl` tinha
                // caminho proprio e um `.json` (ou banco) validado derrubava a
                // ferramenta inteira na enumeracao.
                let ext = root.pathExtension.lowercased()
                if lidas.contains(ext) {
                    try collect(file: root, tool: tool, into: &result.events, onUndated: { undated += 1 })
                } else {
                    AppLog.loader.notice(
                        "origem em arquivo ignorada \(root.path, privacy: .public): extensao \(ext, privacy: .public)")
                }
                continue
            }
            for file in try FileWalker.filesChecked(
                in: root, extensions: lidas,
                excludingDirectories: UsageSources.excludedDirectories(for: tool)
            ) {
                guard !pulada(file) else { continue }
                guard UsageSources.accepts(file, tool: tool, in: root) else { continue }
                try collect(file: file, tool: tool, into: &result.events, onUndated: { undated += 1 })
            }
        }
        result.events = try uniqueEvents(result.events)
        result.undatedEventCount = undated
        return result
    }

    static func uniqueEvents(_ events: [TokenEvent]) throws -> [TokenEvent] {
        var identities: [String: TokenEvent] = [:]
        var result: [TokenEvent] = []
        for event in events {
            guard let id = event.sourceEventID else { result.append(event); continue }
            if let previous = identities[id] {
                guard previous.input == event.input, previous.output == event.output, previous.cache == event.cache,
                    previous.total == event.total, previous.model == event.model, previous.provider == event.provider
                else {
                    throw LoaderError.message("Consumo divergente para a mesma identidade de origem.")
                }
            } else {
                identities[id] = event; result.append(event)
            }
        }
        return result
    }

    static let excludedDirectories: Set<String> = [
        "node_modules", "extensions", "skills", "plugins", "installed-plugins",
        "marketplace-cache", "pkg", "hooks", "mcp-oauth-config", "tweakcc", "todos"
    ]
    private static let excludedFiles: Set<String> = [
        "argv.json", "config.json", "settings.json", "mcp-config.json", "tsconfig.json",
        "package.json", "package-lock.json", "variant.json"
    ]

    // Configuracoes e codigo de plugins nao sao fontes de consumo.
    static func isUsageFile(_ file: URL, in root: URL) -> Bool {
        let components = file.pathComponents.dropFirst(root.pathComponents.count)
        return !components.dropLast().contains(where: excludedDirectories.contains)
            && !excludedFiles.contains(file.lastPathComponent)
    }

    struct FileError: LocalizedError {
        let file: URL
        let underlying: any Error

        var errorDescription: String? {
            if let lineError = underlying as? FileWalker.JSONLError { return lineError.localizedDescription }
            if let loaderError = underlying as? LoaderError {
                return "\(file.path): \(loaderError.localizedDescription)"
            }
            if underlying is CancellationError { return "Importacao cancelada em \(file.path)." }
            let error = underlying as NSError
            // Dominio e codigo preservam o diagnostico sem expor conteudo do JSON.
            return "Falha ao carregar \(file.path): \(error.domain), codigo \(error.code)."
        }
    }

    static func collect(
        file: URL, tool: ToolID, into events: inout [TokenEvent], onUndated: (() -> Void)? = nil
    ) throws {
        let initialCount = events.count
        defer { for index in initialCount..<events.count { events[index].metadata?.sourcePath = file.path } }
        do {
            if file.pathExtension.lowercased() == "json" {
                let data = try Data(contentsOf: file)
                let parsed = try JSONSerialization.jsonObject(with: data)
                try collectValue(parsed, tool: tool, context: SessionContext(), onUndated: onUndated, into: &events)
                return
            }
            // O arquivo e cronologico: a troca de modelo vale para os consumos
            // seguintes da MESMA sessao, e o id completo gravado nela nao pode
            // ser descartado.
            var sessions = SessionTracker(fileKey: file.path)
            try FileWalker.forEachJSONL(in: file) { line in
                let parsed = try JSONSerialization.jsonObject(with: Data(line.utf8))
                guard let object = JSONValue.object(parsed) else {
                    try collectValue(parsed, tool: tool, context: SessionContext(), onUndated: onUndated, into: &events)
                    return
                }
                try collectValue(
                    object, tool: tool, context: sessions.context(for: object), onUndated: onUndated, into: &events)
            }
        } catch {
            throw FileError(file: file, underlying: error)
        }
    }

    private static func collectValue(
        _ value: Any, tool: ToolID, context: SessionContext,
        onUndated: (() -> Void)?, into events: inout [TokenEvent]
    ) throws {
        try Task.checkCancellation()
        if let object = JSONValue.object(value) {
            let date = TokenExtractor.date(from: object) ?? context.date
            // Contexto atualizado so pelo que o registro declara diretamente: o
            // modelo guardado dentro de `message` pertence ao evento, nao a rota
            // da sessao que veio da troca de modelo.
            let model = TokenExtractor.directModel(from: object) ?? context.model
            let provider = TokenExtractor.directProvider(from: object) ?? context.provider
            let fallback = TokenExtractor.directModelFallback(from: object) ?? context.fallback
            let extracted = try TokenExtractor.checkedEvent(
                tool: tool, object: object, fallbackDate: date, fallbackModel: context.model,
                fallbackProvider: context.provider, fallbackModelFallback: context.fallback,
                fallbackQualified: context.qualified, fallbackModelOrigin: context.modelOrigin,
                includeMessageUsage: false, onUndated: onUndated
            )
            if var extracted {
                let session =
                    extracted.metadata?.sessionID ?? SessionContext.sessionKey(of: object) ?? context.sessionID
                extracted.metadata?.sessionID = session
                if let id = extracted.sourceEventID, let session = extracted.metadata?.sessionID {
                    extracted.sourceEventID = "\(session):\(id)"
                }
                events.append(extracted)
                return
            }
            let nested = SessionContext(
                date: date, model: model, provider: provider, fallback: fallback,
                qualified: TokenExtractor.directModel(from: object) ?? context.qualified,
                sessionID: SessionContext.sessionKey(of: object) ?? context.sessionID,
                modelOrigin: TokenExtractor.directModel(from: object) == nil ? context.modelOrigin : "declared")
            for key in ["messages", "items", "entries", "turns", "history", "conversations", "chats"] {
                if let inner = object[key] {
                    try collectValue(inner, tool: tool, context: nested, onUndated: onUndated, into: &events)
                }
            }
            if let message = object["message"] {
                try collectValue(message, tool: tool, context: nested, onUndated: onUndated, into: &events)
            }
            return
        }
        if let array = value as? [Any] {
            for item in array {
                try collectValue(item, tool: tool, context: context, onUndated: onUndated, into: &events)
            }
        }
    }
}

/// Contexto de leitura de um arquivo de registros. A troca de modelo seleciona a
/// rota dos consumos seguintes e o nome curto da mensagem herda essa rota quando
/// e o mesmo modelo, para a identidade (provedor mais modelo) nao se perder no
/// caminho.
struct SessionContext {
    var date: Date?
    var model: String = ""
    var provider: String?
    var fallback: Bool?
    /// Id completo da selecao (rota, dono e build), guardado como evidencia sem
    /// trocar o rotulo do consumo.
    var qualified: String = ""
    var sessionID: String?
    var modelOrigin: String = "declared"

    /// Herda rota e modelo, mas nunca a data: cada consumo tem a sua, e um
    /// registro sem data nao deve ser datado pela troca de modelo anterior.
    func inherited() -> SessionContext {
        SessionContext(
            date: nil, model: model, provider: provider, fallback: fallback, qualified: qualified, sessionID: sessionID,
            modelOrigin: modelOrigin)
    }

    /// Registros que apenas selecionam o modelo (sem consumo) definem a rota dos
    /// registros seguintes.
    private static let selectionTypes: Set<String> = [
        "model_change", "model_switch", "model_selection", "model_update", "model_request",
        "session_init", "session_start", "init"
    ]

    private static func isSelection(_ type: String) -> Bool {
        if selectionTypes.contains(type) { return true }
        return type.contains("model")
            && (type.contains("change") || type.contains("switch") || type.contains("select"))
    }

    /// Chave da sessao dona do registro, quando ele a declara. Arquivo com mais
    /// de uma sessao nao pode emprestar rota de uma para a outra.
    static func sessionKey(of object: [String: Any]) -> String? {
        JSONValue.firstString(
            object, keys: ["sessionId", "session_id", "sessionID", "session", "conversationId", "conversation_id"])
    }

    /// Recomeca a selecao a cada registro de troca: o que o registro nao declara
    /// fica vazio. Sem isso, a rota de um provedor sobrevive a uma troca que so
    /// trouxe o modelo, e um desvio declarado uma vez contamina o resto do
    /// arquivo, inclusive modelos que nunca foram declarados como substituicao.
    mutating func applySelection(_ object: [String: Any]) {
        let type = (JSONValue.string(object["type"]) ?? "").lowercased()
        guard SessionContext.isSelection(type) else { return }
        let model = TokenExtractor.model(from: object)
        self.modelOrigin = "selected"
        self.model = model ?? ""
        self.provider = TokenExtractor.provider(from: object) ?? model.flatMap(SessionContext.routePrefix)
        self.qualified = model ?? ""
        self.fallback = TokenExtractor.modelFallback(from: object)
    }

    /// Rotas aparecem como `nvidia/deepseek-ai/deepseek-v4-pro-0813`: com dois ou
    /// mais segmentos o primeiro e a rota. Com um segmento so a barra pode ser a
    /// rota ou o namespace do dono do modelo, entao nao se afirma qual e.
    private static func routePrefix(of model: String) -> String? {
        let parts = model.split(separator: "/")
        guard parts.count >= 2 else { return nil }
        return String(parts[0])
    }
}

/// Um contexto por sessao dentro do arquivo: as linhas de sessoes diferentes
/// (log de proxy, subagente no mesmo arquivo) nao misturam rota nem desvio.
struct SessionTracker {
    private var contexts: [String: SessionContext] = [:]
    private let fileKey: String

    init(fileKey: String) {
        self.fileKey = fileKey
    }

    /// Atualiza a selecao da sessao dona do registro e devolve o contexto que
    /// vale para ele.
    mutating func context(for object: [String: Any]) -> SessionContext {
        let key = SessionContext.sessionKey(of: object) ?? fileKey
        var state = contexts[key] ?? SessionContext()
        state.sessionID = SessionContext.sessionKey(of: object) ?? state.sessionID
        state.applySelection(object)
        contexts[key] = state
        return state.inherited()
    }
}
