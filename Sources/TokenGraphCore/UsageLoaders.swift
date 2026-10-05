import Foundation

struct UsageLoadResult: Sendable {
    var events: [TokenEvent]
    var status: ToolStatus
    var fileRanges: [String: Range<Int>] = [:]
    var codexModernFiles: Set<String> = []
}

enum UsageLoaders {
    static func loadAll() -> (events: [TokenEvent], statuses: [ToolStatus]) {
        var events: [TokenEvent] = []
        var statuses: [ToolStatus] = []
        for tool in ToolID.allCases {
            let result = load(tool)
            events.append(contentsOf: result.events)
            statuses.append(result.status)
        }
        return (events, statuses)
    }

    static func load(
        _ tool: ToolID, previous: UsageSnapshot? = nil,
        stamps: [String: FileStamp] = [:], force: Bool = true, customRoots: [URL] = [], historicalEvents: [TokenEvent] = []
    ) -> UsageLoadResult {
        do {
            let loaded = try collect(
                tool: tool, previous: previous, stamps: stamps, force: force, customRoots: customRoots, historicalEvents: historicalEvents)
            return UsageLoadResult(
                events: loaded.events,
                status: try summarize(tool, events: loaded.events, detail: loaded.detail),
                fileRanges: loaded.fileRanges,
                codexModernFiles: loaded.codexModernFiles
            )
        } catch {
            return UsageLoadResult(
                events: [],
                status: ToolStatus(tool: tool, available: false, eventCount: 0, warning: error.localizedDescription)
            )
        }
    }

    /// Resultado intermediario da coleta por ferramenta.
    private struct CollectedLoad {
        var events: [TokenEvent] = []
        var detail: String?
        var fileRanges: [String: Range<Int>] = [:]
        var codexModernFiles: Set<String> = []
    }

    private static func collect(
        tool: ToolID, previous: UsageSnapshot?, stamps: [String: FileStamp], force: Bool, customRoots: [URL], historicalEvents: [TokenEvent]
    ) throws -> CollectedLoad {
        var collected = CollectedLoad()
        var events: [TokenEvent]
        var detail: String?
        var fileRanges: [String: Range<Int>] = [:]
        var codexModernFiles: Set<String> = []
        /// Os arm que ja varrem as origens customizadas (catch-all) marcam aqui,
        /// para o complemento abaixo nao contar a mesma pasta duas vezes.
        var customJaCobertas = false
        switch tool {
            case .claude, .opencode, .piCLI, .gemini:
                events = try localEvents(tool, historicalEvents: historicalEvents)
            case .codex:
                let loaded = try CodexLoader.load(
                    previous: previous, stamps: stamps, force: force,
                    roots: UsageSources.stampRoots(for: tool, custom: customRoots))
                events = loaded.events
                fileRanges = loaded.fileRanges
                codexModernFiles = loaded.modernFiles
                customJaCobertas = true
            case .cursor:
                let export = try CursorLoader.load()
                events = export.events
                detail = export.detail
            case .zcode:
                let loaded = try ZcodeLoader.load(historicalEvents: historicalEvents)
                events = loaded.events
                detail = loaded.detail
            case .hermes:
                let loaded = try HermesLoader.load(historicalEvents: historicalEvents)
                events = loaded.events
                detail = loaded.detail
            case .qwen:
                events = try QwenLoader.load(historicalEvents: historicalEvents)
                detail = "Consumo do cliente Qwen, inclusive modelos de outros provedores. "
                    + "Registros de API prevalecem sobre chats da mesma sessao."
            case .grok:
                events = try GrokLoader.load()
                detail = "Totais por prompt concluido, incluindo subagentes; atribuidos ao encerramento do prompt."
            case .devin:
                let loaded = try DevinLoader.load()
                events = loaded.events
                detail = loaded.detail
            case .mimo, .opencodex, .bito:
                let loaded = try databaseBackedEvents(tool)
                events = loaded.0
                detail = loaded.1
            case .agy:
                let loaded = try AntigravityCLILoader.load()
                events = loaded.events
                detail = loaded.detail
            case .copilot:
                let loaded = try CopilotLoader.load(roots: UsageSources.stampRoots(for: tool, custom: customRoots), historicalEvents: historicalEvents)
                events = loaded.events
                detail = loaded.detail
                customJaCobertas = true
            case .dsh:
                let loaded = try DSHLoader.load(roots: UsageSources.stampRoots(for: tool, custom: customRoots), historicalEvents: historicalEvents)
                events = loaded.events
                detail = loaded.detail
                customJaCobertas = true
            case .omp, .codewhale, .antigravity, .codeamp, .freeamp, .vscode,
                .cursorAgent, .qcoder, .minicode, .kimi, .ccswitch, .openclaude, .cline, .continueAgent,
                .factory, .kiro, .openclaw, .roo, .aider, .kilocode,
                .minimax, .augment, .codeium, .ccMirror, .windsurf, .amp:
                let loaded = try extraUsage(tool, customRoots: customRoots)
                events = loaded.events
                detail = loaded.detail
                customJaCobertas = true
            }
            // Origens customizadas valem para TODA ferramenta: o loader dedicado
            // le o caminho canonico e as pastas declaradas entram pela varredura
            // generica. Antes elas eram aceitas na interface e descartadas aqui.
            if !customJaCobertas, !customRoots.isEmpty {
                // Direto no loader com as raizes EXTRAS: passar por `extraUsage`
                // traria as raizes canonicas de novo, e a varredura e recursiva,
                // entao uma origem acima de uma canonica tambem dobraria.
                let extras = UsageSources.extraRoots(for: tool, custom: customRoots)
                // A origem pode CONTER a raiz canonica: nesse caso ela e lida, e a
                // subarvore canonica e pulada (os mesmos arquivos ja vieram do
                // carregador dedicado).
                let cobertas = UsageSources.coveredSubroots(for: tool, custom: customRoots)
                if !extras.isEmpty {
                    let carregado = try ExtraJSONLLoader.loadWithCoverage(
                        tool, roots: extras, skipInside: cobertas)
                    events.append(contentsOf: carregado.events)
                    if detail == nil, carregado.undatedEventCount > 0 {
                        detail = "\(carregado.undatedEventCount) eventos sem data ignorados."
                    }
                }
            }
            collected.events = events
            collected.detail = detail
            collected.fileRanges = fileRanges
            collected.codexModernFiles = codexModernFiles
            return collected
    }

    private static func databaseBackedEvents(_ tool: ToolID) throws -> ([TokenEvent], String?) {
        switch tool {
        case .mimo:
            let loaded = try MimoLoader.load()
            return (loaded.events, loaded.detail)
        case .bito:
            return try BitoWingmanLoader.load()
        case .opencodex:
            return (try OpenCodexLoader.load(),
                    "Uso por request reportado pelo provedor (usage.jsonl). "
                        + "IN e OUT ja incluem cache e raciocinio, preservados como detalhes.")
        default:
            return ([], nil)
        }
    }

    private static func localEvents(_ tool: ToolID, historicalEvents: [TokenEvent]) throws -> [TokenEvent] {
        switch tool {
        case .claude: try ClaudeLoader.load()
        case .opencode: try OpenCodeLoader.load(historicalEvents: historicalEvents)
        case .piCLI: try PiLoader.load()
        case .gemini: try GeminiLoader.load()
        default: preconditionFailure("Fonte local sem carregador.")
        }
    }

    private static func extraUsage(_ tool: ToolID, customRoots: [URL] = []) throws -> (events: [TokenEvent], detail: String?) {
        var detail: String?
        let loaded = try ExtraJSONLLoader.loadWithCoverage(
            tool, roots: UsageSources.stampRoots(for: tool, custom: customRoots)
        )
        let events = loaded.events
        if loaded.undatedEventCount > 0 {
            detail =
                "\(loaded.undatedEventCount) registros com tokens sem data confiavel; fora dos totais por periodo."
        }
        // Vale para todo o catch-all sem loader dedicado: fonte presente no
        // disco, mas sem uso registravel localmente (ex.: apps que inferem no
        // servidor, configuracoes sem historico).
        if events.isEmpty, tool.isPresentOnDisk {
            let coverage = "Uso nao medido na fonte local; nao equivale a consumo zero."
            detail = [detail, coverage].compactMap { $0 }.joined(separator: " ")
        }
        return (events, detail)
    }

    static func summarize(_ tool: ToolID, events: [TokenEvent], detail: String? = nil) throws -> ToolStatus {
        var input = 0
        var output = 0
        var total = 0
        for event in events {
            let nextInput = input.addingReportingOverflow(event.input)
            let nextOutput = output.addingReportingOverflow(event.output)
            let nextTotal = total.addingReportingOverflow(event.total)
            guard event.input >= 0, event.output >= 0, event.total >= 0, event.cache >= 0,
                  event.cache <= event.input,
                  !nextInput.overflow, !nextOutput.overflow, !nextTotal.overflow else {
                throw LoaderError.message("\(tool.title): contagem de tokens invalida ou fora do limite")
            }
            input = nextInput.partialValue
            output = nextOutput.partialValue
            total = nextTotal.partialValue
        }
        let classified = input.addingReportingOverflow(output)
        guard !classified.overflow else {
            throw LoaderError.message("\(tool.title): soma IN + OUT fora do limite")
        }
        let difference = total - classified.partialValue
        var detail = detail
        if difference != 0 {
            let coverage = "Historico importado: diferenca entre TOTAL e IN + OUT de "
                + "\(TokenFormat.people(difference)) tokens, conforme informado pela fonte."
            detail = [detail, coverage].compactMap { $0 }.joined(separator: " ")
        }
        return ToolStatus(tool: tool, available: !events.isEmpty || tool.isPresentOnDisk,
                          eventCount: events.count, input: input, output: output, total: total, detail: detail)
    }
}

enum ClaudeLoader {
    static func load(roots: [URL] = [
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude/projects"),
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".config/claude/projects")
    ]) throws -> [TokenEvent] {
        var events: [TokenEvent] = []
        for root in roots where FileManager.default.fileExists(atPath: root.path) {
            for file in try FileWalker.filesChecked(in: root, extensions: ["jsonl"]) {
                try FileWalker.forEachJSONL(in: file) { line in
                    guard let object = JSONValue.object(try JSONSerialization.jsonObject(with: Data(line.utf8))) else { return }
                    guard let message = JSONValue.object(object["message"]),
                          let usage = JSONValue.object(message["usage"]) else { return }
                    let cacheRead = try DatabaseUsage.count(usage["cache_read_input_tokens"])
                    let cacheWrite = try DatabaseUsage.count(usage["cache_creation_input_tokens"])
                    let input = try DatabaseUsage.sum([DatabaseUsage.count(usage["input_tokens"]), cacheRead, cacheWrite])
                    let output = try DatabaseUsage.count(usage["output_tokens"])
                    let total = try DatabaseUsage.sum([input, output])
                    guard total > 0 else { return }
                    guard let date = JSONValue.date(object["timestamp"]) else {
                        throw LoaderError.message("Claude: consumo sem data valida.")
                    }
                    events.append(
                            TokenEvent(
                                date: date,
                                tool: .claude,
                                model: JSONValue.string(message["model"]) ?? "",
                                input: input,
                                output: output,
                                cache: try DatabaseUsage.sum([cacheRead, cacheWrite]),
                                total: total, sourceEventID: JSONValue.string(message["id"]),
                                metadata: try UsageMetadataCapture.capture(usage: usage, record: object.merging(message) { _, rhs in rhs }, model: JSONValue.string(message["model"]) ?? "", source: file)
                            )
                        )
                }
            }
        }
        return try ExtraJSONLLoader.uniqueEvents(events)
    }
}

enum PiLoader {
    static func load(root: URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".pi/agent/sessions")) throws -> [TokenEvent] {
        guard FileManager.default.fileExists(atPath: root.path) else { return [] }
        var events: [TokenEvent] = []
        for file in try FileWalker.filesChecked(in: root, extensions: ["jsonl"]) {
            try FileWalker.forEachJSONL(in: file) { line in
                guard let object = JSONValue.object(try JSONSerialization.jsonObject(with: Data(line.utf8))) else { return }
                guard JSONValue.string(object["type"]) == "message" else { return }
                let message = JSONValue.object(object["message"]) ?? object
                guard JSONValue.string(message["role"]) == "assistant",
                      let usage = JSONValue.object(message["usage"]) else { return }
                let cacheRead = try DatabaseUsage.count(usage["cacheRead"])
                let cacheWrite = try DatabaseUsage.count(usage["cacheWrite"])
                let input = try DatabaseUsage.sum([DatabaseUsage.count(usage["input"]), cacheRead, cacheWrite])
                let output = try DatabaseUsage.count(usage["output"])
                let total = try usage["totalTokens"].map { try DatabaseUsage.count($0) } ?? DatabaseUsage.sum([input, output])
                guard total > 0 else { return }
                guard let date = JSONValue.date(object["timestamp"]) ?? JSONValue.date(message["timestamp"]) else {
                    throw LoaderError.message("Pi: consumo sem data valida.")
                }
                events.append(
                    TokenEvent(
                        date: date,
                        tool: .piCLI,
                        model: JSONValue.string(message["model"]) ?? "",
                        input: input,
                        output: output,
                        cache: try DatabaseUsage.sum([cacheRead, cacheWrite]),
                        total: total,
                        provider: JSONValue.string(message["provider"]) ?? JSONValue.string(object["provider"]),
                        sourceEventID: JSONValue.string(object["id"]) ?? JSONValue.string(message["id"]),
                        metadata: try UsageMetadataCapture.capture(usage: usage, record: object.merging(message) { _, rhs in rhs }, model: JSONValue.string(message["model"]) ?? "", source: file)
                    )
                )
            }
        }
        return try ExtraJSONLLoader.uniqueEvents(events)
    }
}

enum GeminiLoader {
    static func load(root: URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".gemini/tmp"))
        throws -> [TokenEvent] {
        guard FileManager.default.fileExists(atPath: root.path) else { return [] }
        var events: [TokenEvent] = []
        var seen = Set<String>()
        for file in try FileWalker.filesChecked(in: root, extensions: ["json"]) {
            guard UsageSources.accepts(file, tool: .gemini, in: root) else { continue }
            guard let object = JSONValue.object(try JSONSerialization.jsonObject(with: Data(contentsOf: file))) else {
                throw LoaderError.message("Gemini: historico com JSON invalido.")
            }
            let sessionId = JSONValue.string(object["sessionId"]) ?? file.lastPathComponent
            let messages = object["messages"] as? [Any] ?? []
            for (index, item) in messages.enumerated() {
                guard let message = JSONValue.object(item), var event = try event(message) else { continue }
                let identity = JSONValue.string(message["id"]).map { "id:\($0)" } ?? "index:\(index)"
                let key = "\(sessionId)-\(identity)"
                event.sourceEventID = JSONValue.string(message["id"]).map { "\(sessionId):\($0)" }
                event.metadata?.sessionID = JSONValue.string(object["sessionId"])
                event.metadata?.sourcePath = file.path
                if seen.insert(key).inserted {
                    events.append(event)
                }
            }
        }
        return events
    }

    static func event(_ message: [String: Any]) throws -> TokenEvent? {
        guard JSONValue.string(message["type"]) == "gemini",
              let tokens = JSONValue.object(message["tokens"]) else { return nil }
        let input = try DatabaseUsage.count(tokens["input"])
        let output = try DatabaseUsage.sum([
            DatabaseUsage.count(tokens["output"]), DatabaseUsage.count(tokens["thoughts"])
        ])
        let cache = try DatabaseUsage.count(tokens["cached"])
        // promptTokenCount ja inclui cache. Tool-use nao e saida gerada.
        let reported = tokens["total"] is NSNull ? nil : tokens["total"]
        let total = try reported.map { try DatabaseUsage.count($0) } ?? DatabaseUsage.sum([input, output])
        guard total > 0 else { return nil }
        guard let date = JSONValue.date(message["timestamp"]) else {
            throw LoaderError.message("Gemini: consumo sem data valida.")
        }
        return TokenEvent(date: date, tool: .gemini, model: JSONValue.string(message["model"]) ?? "",
                          input: input, output: output, cache: cache, total: total,
                          metadata: try UsageMetadataCapture.capture(usage: tokens, record: message, model: JSONValue.string(message["model"]) ?? ""))
    }
}

enum LoaderError: LocalizedError {
    case message(String)

    var errorDescription: String? {
        switch self {
        case .message(let text): text
        }
    }
}
