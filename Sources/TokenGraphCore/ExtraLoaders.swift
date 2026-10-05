import Foundation

enum ExtraJSONLLoader {
    struct LoadResult {
        var events: [TokenEvent] = []
        var undatedEventCount = 0
    }

    static func eventsFromValue(
        _ value: Any, tool: ToolID, fallback: Date? = nil, onUndated: (() -> Void)? = nil
    ) -> [TokenEvent] {
        do { return try checkedEventsFromValue(value, tool: tool, fallback: fallback, onUndated: onUndated) }
        catch { AppLog.loader.error("Metadados de consumo invalidos: \(error.localizedDescription, privacy: .public)"); return [] }
    }

    static func checkedEventsFromValue(
        _ value: Any, tool: ToolID, fallback: Date? = nil, onUndated: (() -> Void)? = nil
    ) throws -> [TokenEvent] {
        var events: [TokenEvent] = []
        try collectValue(value, tool: tool, context: SessionContext(date: fallback), onUndated: onUndated, into: &events)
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
                      previous.total == event.total, previous.model == event.model, previous.provider == event.provider else {
                    throw LoaderError.message("Consumo divergente para a mesma identidade de origem.")
                }
            } else { identities[id] = event; result.append(event) }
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
            if let loaderError = underlying as? LoaderError { return "\(file.path): \(loaderError.localizedDescription)" }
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
                let session = extracted.metadata?.sessionID ?? SessionContext.sessionKey(of: object) ?? context.sessionID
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
        SessionContext(date: nil, model: model, provider: provider, fallback: fallback, qualified: qualified, sessionID: sessionID, modelOrigin: modelOrigin)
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

enum TokenExtractor {
    private static let inputKeys = [
        "input_tokens", "inputTokens", "input", "prompt_tokens", "promptTokens",
        "prompt_token_count", "promptTokenCount", "num_input_tokens"
    ]
    private static let outputKeys = [
        "output_tokens", "outputTokens", "output", "completion_tokens", "completionTokens",
        "candidates_token_count", "candidatesTokenCount", "num_output_tokens"
    ]
    private static let cacheKeys = [
        "cached", "cached_tokens", "cachedTokens", "cache_tokens", "cachedContentTokenCount",
        "cached_content_token_count"
    ]
    private static let totalKeys = [
        "total_tokens", "totalTokens", "totalTokenCount", "total_token_count", "total", "token_count"
    ]
    private static let labelledTotalKeys = totalKeys.filter { $0 != "total" }
    private static let rawTokenKeys = inputKeys + outputKeys + labelledTotalKeys + [
        "cache_read_input_tokens", "cache_creation_input_tokens", "cacheRead", "cacheWrite"
    ]
    private static let dateKeys = [
        "timestamp", "time", "created_at", "createdAt", "updated_at", "started_at",
        "startedAt", "date", "datetime"
    ]

    static func event(
        tool: ToolID, object: [String: Any], fallbackDate: Date? = nil, fallbackModel: String = "",
        fallbackProvider: String? = nil, fallbackModelFallback: Bool? = nil, fallbackQualified: String = "", fallbackModelOrigin: String = "declared",
        includeMessageUsage: Bool = true, onUndated: (() -> Void)? = nil
    ) -> TokenEvent? {
        do {
            return try checkedEvent(tool: tool, object: object, fallbackDate: fallbackDate, fallbackModel: fallbackModel,
                fallbackProvider: fallbackProvider, fallbackModelFallback: fallbackModelFallback,
                fallbackQualified: fallbackQualified, fallbackModelOrigin: fallbackModelOrigin, includeMessageUsage: includeMessageUsage, onUndated: onUndated)
        } catch {
            AppLog.loader.error("Consumo invalido: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    static func checkedEvent(
        tool: ToolID, object: [String: Any], fallbackDate: Date? = nil, fallbackModel: String = "",
        fallbackProvider: String? = nil, fallbackModelFallback: Bool? = nil, fallbackQualified: String = "", fallbackModelOrigin: String = "declared",
        includeMessageUsage: Bool = true, onUndated: (() -> Void)? = nil
    ) throws -> TokenEvent? {
        let nestedUsage = usageObject(from: object, includeMessageUsage: includeMessageUsage)
        let usage = nestedUsage ?? object
        // Um total administrativo isolado nao identifica consumo de tokens.
        let explicitKeys = rawTokenKeys.filter { $0 != "input" && $0 != "output" }
        let numericIO = [object["input"], object["output"]].contains { value in
            value is NSNumber || (value as? String).flatMap(Double.init) != nil
        }
        guard nestedUsage != nil || numericIO || explicitKeys.contains(where: { object[$0] != nil })
        else { return nil }
        func counter(_ keys: [String], in values: [String: Any]) throws -> Int? {
            for key in keys where values[key] != nil && !(values[key] is NSNull) {
                return try DatabaseUsage.count(values[key])
            }
            return nil
        }
        var input = try counter(inputKeys, in: usage) ?? 0
        var output = try counter(outputKeys, in: usage) ?? 0
        let cacheRead = try counter( ["cache_read_input_tokens", "cacheRead", "cache_read_tokens"], in: usage)
        let cacheWrite = try counter( ["cache_creation_input_tokens", "cacheWrite", "cache_creation_tokens"], in: usage)
        let cache: Int
        if cacheRead != nil || cacheWrite != nil {
            // OMP/Pi, Claude e o CLI do Antigravity (agy) informam cache separado
            // do input sem cache.
            let cached = (cacheRead ?? 0).addingReportingOverflow(cacheWrite ?? 0)
            let combined = input.addingReportingOverflow(cached.partialValue)
            guard !cached.overflow, !combined.overflow else { throw LoaderError.message("Soma de tokens fora do limite.") }
            cache = cached.partialValue
            let explicit = try counter(totalKeys, in: usage) ?? counter(labelledTotalKeys, in: object)
            let base = try DatabaseUsage.sum([input, output])
            let exclusive = try DatabaseUsage.sum([combined.partialValue, output])
            if explicit == base, cache <= input {
                // TOTAL prova que IN ja inclui o cache neste registro.
            } else if [.claude, .piCLI, .agy, .omp].contains(tool)
                || usage["cache_read_input_tokens"] != nil || usage["cache_creation_input_tokens"] != nil
                || explicit == exclusive {
                input = combined.partialValue
            } else {
                throw LoaderError.message("Convencao de cache nao declarada nem reconciliavel com TOTAL.")
            }
        } else {
            // OpenAI/Gemini ja incluem o cache em input/prompt tokens.
            let details = JSONValue.object(usage["input_tokens_details"])
                ?? JSONValue.object(usage["prompt_tokens_details"]) ?? [:]
            cache = try counter(cacheKeys, in: usage)
                ?? counter(["cached_tokens"], in: details) ?? 0
        }
        let total: Int
        if let explicit = try counter(totalKeys, in: usage)
            ?? counter(labelledTotalKeys, in: object) {
            total = explicit
        } else {
            let sum = input.addingReportingOverflow(output)
            guard !sum.overflow else { throw LoaderError.message("Soma de tokens fora do limite.") }
            total = sum.partialValue
        }
        output = classifiedOutput(output, input: input, total: total, usage: usage)
        guard cache <= input else { throw LoaderError.message("Cache maior que IN na fonte de consumo.") }
        guard total > 0 else { return nil }
        guard let date = date(from: object) ?? JSONValue.date(fallbackDate) else {
            onUndated?()
            throw LoaderError.message("Consumo de tokens sem data valida.")
        }
        let ownModel = model(from: object) ?? ""
        // O rotulo continua sendo o nome do proprio consumo: guardar a rota e o
        // id completo da selecao nao pode renomear o modelo na tela, senao o
        // mesmo modelo vira duas linhas conforme a sessao tenha ou nao a troca.
        let model = ownModel.isEmpty ? fallbackModel : ownModel
        // Rota, id completo e marca de desvio da sessao valem quando o consumo
        // nao declara modelo proprio ou quando declara o MESMO modelo, apenas
        // menos qualificado. Modelo diferente nao empresta nada.
        let contextApplies =
            fallbackModel.isEmpty || ownModel.isEmpty || sameModel(ownModel, session: fallbackModel)
        let qualified = contextApplies && !fallbackQualified.isEmpty && fallbackQualified != model
            ? fallbackQualified : nil
        let role = JSONValue.string(object["role"]) ?? JSONValue.string(JSONValue.object(object["message"])?["role"])
        let responseType = JSONValue.string(object["type"]) ?? ""
        let reported = role == "assistant" || ["model_complete", "response", "response.completed", "assistant/message"].contains(responseType)
            || JSONValue.object(object["response"]) != nil
        let origin = ownModel.isEmpty ? fallbackModelOrigin : (reported ? "reported" : "declared")
        return TokenEvent(
            date: date,
            tool: tool,
            model: model,
            input: input,
            output: output,
            cache: cache,
            total: total,
            provider: provider(from: object) ?? (contextApplies ? fallbackProvider : nil),
            qualifiedModel: qualified,
            modelFallback: modelFallback(from: object) ?? (contextApplies ? fallbackModelFallback : nil),
            sourceEventID: JSONValue.firstString(object, keys: ["response_id", "requestId", "request_id", "id", "uuid"]),
            metadata: try UsageMetadataCapture.capture(usage: nestedUsage ?? usage.filter { rawTokenKeys.contains($0.key) || totalKeys.contains($0.key) }, record: object,
                model: model, origin: origin)
        )
    }

    private static func classifiedOutput(_ output: Int, input: Int, total: Int, usage: [String: Any]) -> Int {
        var output = output
        // Qwen tambem usa nomes Google para respostas OpenAI, cujo OUT ja
        // inclui raciocinio. So classificar pensamentos separados quando o
        // TOTAL informado confirma essa decomposicao, sem estimar consumo.
        if JSONValue.firstInt(usage, keys: ["candidatesTokenCount", "candidates_token_count"]) != nil,
           let thoughts = JSONValue.firstInt(usage, keys: ["thoughtsTokenCount", "thoughts_token_count"]),
           thoughts > 0 {
            let combined = output.addingReportingOverflow(thoughts)
            let expected = input.addingReportingOverflow(combined.partialValue)
            if !combined.overflow, !expected.overflow, total == expected.partialValue {
                output = combined.partialValue
            }
        }
        return output
    }

    static func date(from object: [String: Any]) -> Date? {
        for container in [object, JSONValue.object(object["message"]) ?? [:]] {
            for key in dateKeys {
                if let date = JSONValue.date(container[key]) { return date }
            }
        }
        return JSONValue.date(JSONValue.object(object["time"])?["created"])
    }

    static func model(from object: [String: Any]) -> String? {
        directModel(from: object) ?? JSONValue.string(JSONValue.object(object["message"])?["model"])
    }

    /// Modelo declarado no proprio registro, sem descer para `message`: serve
    /// para atualizar o contexto sem que o registro externo sobrescreva a rota
    /// da sessao com o nome que esta la dentro.
    static func directModel(from object: [String: Any]) -> String? {
        JSONValue.string(object["model"])
            ?? JSONValue.string(object["modelID"])
            ?? JSONValue.string(object["model_id"])
    }

    private static let providerKeys = [
        "providerID", "provider_id", "providerId", "provider", "modelProvider", "routeProvider"
    ]
    /// So chave especifica de substituicao de modelo: `isFallback` ou `fallback`
    /// genericos podem significar outra coisa (retry de transporte, fallback de
    /// ferramenta) e marcariam desvio onde nao houve.
    private static let fallbackKeys = ["resolvedModelIsFallback", "modelIsFallback"]

    /// Rota ou provedor que a ferramenta gravou junto do consumo.
    static func provider(from object: [String: Any]) -> String? {
        directProvider(from: object)
            ?? JSONValue.firstString(JSONValue.object(object["message"]) ?? [:], keys: providerKeys)
    }

    static func directProvider(from object: [String: Any]) -> String? {
        JSONValue.firstString(object, keys: providerKeys)
    }

    /// Sinal de redirecionamento declarado pela propria ferramenta.
    static func modelFallback(from object: [String: Any]) -> Bool? {
        directModelFallback(from: object)
            ?? JSONValue.firstBool(JSONValue.object(object["message"]) ?? [:], keys: fallbackKeys)
    }

    static func directModelFallback(from object: [String: Any]) -> Bool? {
        JSONValue.firstBool(object, keys: fallbackKeys)
    }

    /// O id da sessao e o MESMO modelo quando o nome do consumo e igual a ele ou
    /// quando difere apenas por build (`-0813`, `-0731`) ou por `:free`/`:beta`.
    /// Nome de produto ou de esforco (`-codex`, `-flash`, `-high`) e outro
    /// modelo: promover por hifen generico fundiria modelos distintos, que e
    /// exatamente o que a regra de agrupamento proibe.
    static func sameModel(_ own: String, session: String) -> Bool {
        guard !own.isEmpty, !session.isEmpty else { return false }
        let tail = session.split(separator: "/").last.map(String.init) ?? session
        if tail == own { return true }
        guard tail.hasPrefix(own) else { return false }
        let extra = String(tail.dropFirst(own.count))
        if extra == ":free" || extra == ":beta" { return true }
        guard extra.hasPrefix("-") else { return false }
        return extra.dropFirst().allSatisfy(\.isNumber)
    }

    private static func usageObject(from object: [String: Any], includeMessageUsage: Bool) -> [String: Any]? {
        JSONValue.object(object["usage"])
            ?? JSONValue.object(object["tokens"])
            ?? JSONValue.object(object["token_usage"])
            ?? JSONValue.object(object["tokenUsage"])
            ?? JSONValue.object(object["usage_metadata"])
            ?? JSONValue.object(object["usageMetadata"])
            ?? (includeMessageUsage ? JSONValue.object(JSONValue.object(object["message"])?["usage"]) : nil)
            ?? JSONValue.object(JSONValue.object(object["response"])?["usage"])
            ?? JSONValue.object(JSONValue.object(object["info"])?["tokens"])
    }
}
