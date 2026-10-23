import Foundation

struct UsageLoadResult: Sendable {
    var events: [TokenEvent]
    var status: ToolStatus
    var fileRanges: [String: Range<Int>] = [:]
    var codexModernFiles: Set<String> = []
    /// Trechos reaproveitados sem alteracao do snapshot anterior (posicoes la e aqui).
    var archivedSpans: [UsageSnapshot.ArchivedSpan] = []
    /// Assinaturas por linha do Devin para a proxima recarga (so o proprio Devin preenche).
    var devinRows: [String: String]?
    /// Registros copiados do pai por sessoes filhas do Codex, descartados nesta leitura.
    var replayedIDs: [String] = []
    /// Fonte inativa (Cursor sem login): a recarga preserva os eventos anteriores, sem erro.
    var inactive = false
}

enum UsageLoaders {
    static func load(
        _ tool: ToolID, previous: UsageSnapshot? = nil,
        stamps: [String: FileStamp] = [:], force: Bool = true, customRoots: [URL] = [],
        historicalEvents: [TokenEvent] = []
    ) -> UsageLoadResult {
        let context = LoadContext(
            previous: previous, stamps: stamps, force: force,
            customRoots: customRoots, historicalEvents: historicalEvents)
        return result(tool) { try withTimeoutRetry(tool.rawValue) { try attempt(tool, context: context) } }
    }

    /// Resultado de uma leitura: fonte inativa (Cursor sem login) vira `inactive`, sem aviso; outro
    /// erro vira aviso (dados anteriores preservados pela recarga).
    static func result(_ tool: ToolID, _ body: () throws -> UsageLoadResult) -> UsageLoadResult {
        do {
            return try body()
        } catch LoaderError.inactive {
            return UsageLoadResult(
                events: [], status: ToolStatus(tool: tool, available: false, eventCount: 0), inactive: true)
        } catch {
            return failure(tool, error)
        }
    }

    static let timeoutRetryScale = 4

    /// Fonte que cresceu ou esta ocupada: tempo limite ganha uma segunda
    /// tentativa com prazos `timeoutRetryScale` vezes maiores antes de falhar.
    static func withTimeoutRetry<T>(_ name: String, _ body: () throws -> T) throws -> T {
        do {
            return try body()
        } catch where SQLite.isTimeout(error) {
            AppLog.loader.notice("\(name, privacy: .public): tempo limite, nova tentativa com prazo maior")
            return try SQLite.$timeoutScale.withValue(timeoutRetryScale) { try body() }
        }
    }

    private static func attempt(_ tool: ToolID, context: LoadContext) throws -> UsageLoadResult {
        var loaded = try collect(tool: tool, context: context)
        UsageOrigin.annotate(&loaded.events)
        return UsageLoadResult(
            events: loaded.events,
            status: try summarize(tool, events: loaded.events, detail: loaded.detail),
            fileRanges: loaded.fileRanges,
            codexModernFiles: loaded.codexModernFiles,
            archivedSpans: loaded.archivedSpans,
            devinRows: loaded.devinRows,
            replayedIDs: loaded.replayedIDs
        )
    }

    private static func failure(_ tool: ToolID, _ error: Error) -> UsageLoadResult {
        UsageLoadResult(
            events: [],
            status: ToolStatus(tool: tool, available: false, eventCount: 0, warning: error.localizedDescription))
    }

    /// Resultado intermediario da coleta por ferramenta.
    private struct CollectedLoad {
        var events: [TokenEvent] = []
        var detail: String?
        var fileRanges: [String: Range<Int>] = [:]
        var codexModernFiles: Set<String> = []
        var archivedSpans: [UsageSnapshot.ArchivedSpan] = []
        var devinRows: [String: String]?
        var replayedIDs: [String] = []
        var customRootsCovered = false
    }

    private struct LoadContext {
        let previous: UsageSnapshot?
        let stamps: [String: FileStamp]
        let force: Bool
        let customRoots: [URL]
        let historicalEvents: [TokenEvent]
    }

    private static func collect(tool: ToolID, context: LoadContext) throws -> CollectedLoad {
        var collected = try canonicalLoad(tool: tool, context: context)
        if !collected.customRootsCovered, !context.customRoots.isEmpty {
            try appendCustomRoots(tool: tool, roots: context.customRoots, collected: &collected)
        }
        return collected
    }

    private static func canonicalLoad(tool: ToolID, context: LoadContext) throws -> CollectedLoad {
        let customRoots = context.customRoots
        let historicalEvents = context.historicalEvents
        if [.claude, .opencode, .piCLI, .gemini, .codex, .ccMirror, .qcoder].contains(tool) {
            return try fileLoad(tool: tool, context: context)
        }
        if [.qwen, .grok, .devin].contains(tool) { return try sessionLoad(tool, context: context) }
        if [.copilot, .dsh, .minimax, .codewhale].contains(tool) {
            return try stampRootsLoad(tool: tool, context: context)
        }
        var collected = CollectedLoad()
        var events: [TokenEvent]
        var detail: String?
        /// Os arm que ja varrem as origens customizadas (catch-all) marcam aqui,
        /// para o complemento abaixo nao contar a mesma pasta duas vezes.
        var customJaCobertas = false
        switch tool {
        case .cursor, .zcode, .hermes, .agy:
            return try measuredLoad(tool, historical: historicalEvents)
        case .mimo, .opencodex, .bito:
            let loaded = try databaseBackedEvents(tool)
            events = loaded.0
            detail = loaded.1
        case .omp, .antigravity, .codeamp, .freeamp, .vscode,
            .cursorAgent, .minicode, .kimi, .ccswitch, .openclaude, .cline, .continueAgent,
            .factory, .kiro, .openclaw, .roo, .aider, .kilocode,
            .augment, .codeium, .windsurf, .amp:
            let loaded = try extraUsage(tool, customRoots: customRoots)
            events = loaded.events
            detail = loaded.detail
            customJaCobertas = true
        case .claude, .opencode, .piCLI, .gemini, .codex, .qwen, .grok, .devin, .ccMirror, .qcoder,
            .copilot, .dsh, .minimax, .codewhale:
            preconditionFailure("Fonte de arquivo ja coletada.")
        }
        collected.events = events
        collected.detail = detail
        collected.customRootsCovered = customJaCobertas
        return collected
    }

    private static func measuredLoad(_ tool: ToolID, historical: [TokenEvent]) throws -> CollectedLoad {
        switch tool {
        case .cursor:
            let loaded = try CursorLoader.load()
            return CollectedLoad(events: loaded.events, detail: loaded.detail)
        case .zcode:
            let loaded = try ZcodeLoader.load(historicalEvents: historical)
            return CollectedLoad(events: loaded.events, detail: loaded.detail)
        case .hermes:
            let loaded = try HermesLoader.load(historicalEvents: historical)
            return CollectedLoad(events: loaded.events, detail: loaded.detail)
        case .agy:
            let loaded = try AntigravityCLILoader.load()
            return CollectedLoad(events: loaded.events, detail: loaded.detail)
        default:
            preconditionFailure("Fonte medida sem carregador.")
        }
    }

    private static func sessionLoad(_ tool: ToolID, context: LoadContext) throws -> CollectedLoad {
        let historical = context.historicalEvents
        switch tool {
        case .qwen:
            return CollectedLoad(
                events: try QwenLoader.load(historicalEvents: historical),
                detail: "Consumo do cliente Qwen, inclusive modelos de outros provedores. "
                    + "Registros de API prevalecem sobre chats da mesma sessao.")
        case .grok:
            return CollectedLoad(
                events: try GrokLoader.load(),
                detail: "Totais por prompt concluido, incluindo subagentes; atribuidos ao encerramento do prompt.")
        case .devin:
            let loaded = try DevinLoader.loadIncremental(
                historicalEvents: historical, previous: context.force ? nil : context.previous)
            return CollectedLoad(
                events: loaded.events, detail: loaded.detail, archivedSpans: loaded.archivedSpans,
                devinRows: loaded.rows)
        default:
            preconditionFailure("Fonte de sessao sem carregador.")
        }
    }

    private static func appendCustomRoots(tool: ToolID, roots: [URL], collected: inout CollectedLoad) throws {
        let extras = UsageSources.extraRoots(for: tool, custom: roots)
        // A origem pode CONTER a raiz canonica: nesse caso ela e lida, e a
        // subarvore canonica e pulada (os mesmos arquivos ja vieram do
        // carregador dedicado).
        let cobertas = UsageSources.coveredSubroots(for: tool, custom: roots)
        if !extras.isEmpty {
            let carregado = try ExtraJSONLLoader.loadWithCoverage(
                tool, roots: extras, skipInside: cobertas)
            collected.events.append(contentsOf: carregado.events)
            if collected.detail == nil, carregado.undatedEventCount > 0 {
                collected.detail = "\(carregado.undatedEventCount) eventos sem data ignorados."
            }
        }
    }

    private static func fileLoad(tool: ToolID, context: LoadContext) throws -> CollectedLoad {
        if tool != .codex {
            return CollectedLoad(events: try localEvents(tool, historicalEvents: context.historicalEvents))
        }
        let loaded = try CodexLoader.load(
            previous: context.previous, stamps: context.stamps, force: context.force,
            roots: UsageSources.stampRoots(for: tool, custom: context.customRoots))
        return CollectedLoad(
            events: loaded.events, fileRanges: loaded.fileRanges,
            codexModernFiles: loaded.modernFiles, archivedSpans: loaded.archivedSpans,
            replayedIDs: loaded.replayedIDs, customRootsCovered: true)
    }

}

extension UsageLoaders {
    /// Copilot, DSH, MiniMax e CodeWhale: leitores dedicados nas raizes de stamp
    /// (canonicas + custom), ja cobrindo as pastas extras.
    private static func stampRootsLoad(tool: ToolID, context: LoadContext) throws -> CollectedLoad {
        let roots = UsageSources.stampRoots(for: tool, custom: context.customRoots)
        let historical = context.historicalEvents
        let loaded: (events: [TokenEvent], detail: String?)
        switch tool {
        case .copilot:
            loaded = try CopilotLoader.load(roots: roots, historicalEvents: historical)
        case .dsh:
            loaded = try DSHLoader.load(roots: roots, historicalEvents: historical)
        case .minimax:
            loaded = try MiniMaxLoader.load(roots: roots, historicalEvents: historical)
        case .codewhale:
            loaded = try CodeWhaleLoader.load(roots: roots, historicalEvents: historical)
        default:
            preconditionFailure("Fonte de stamp roots sem carregador.")
        }
        return CollectedLoad(events: loaded.events, detail: loaded.detail, customRootsCovered: true)
    }

    private static func databaseBackedEvents(_ tool: ToolID) throws -> ([TokenEvent], String?) {
        switch tool {
        case .mimo:
            let loaded = try MimoLoader.load()
            return (loaded.events, loaded.detail)
        case .bito:
            return try BitoWingmanLoader.load()
        case .opencodex:
            return (
                try OpenCodexLoader.load(),
                "Uso por request reportado pelo provedor (usage.jsonl). "
                    + "IN e OUT ja incluem cache e raciocinio, preservados como detalhes."
            )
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
        // Gravam no formato do Claude Code (`message.usage` por bloco de resposta). Origens
        // customizadas seguem no leitor generico (`appendCustomRoots`), como antes.
        case .ccMirror, .qcoder: try ClaudeLoader.load(tool: tool, roots: tool.sessionRoots)
        default: preconditionFailure("Fonte local sem carregador.")
        }
    }

    private static func extraUsage(_ tool: ToolID, customRoots: [URL] = []) throws -> (
        events: [TokenEvent], detail: String?
    ) {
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
                !nextInput.overflow, !nextOutput.overflow, !nextTotal.overflow
            else {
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
            let coverage =
                "Historico importado: diferenca entre TOTAL e IN + OUT de "
                + "\(TokenFormat.people(difference)) tokens, conforme informado pela fonte."
            detail = [detail, coverage].compactMap { $0 }.joined(separator: " ")
        }
        return ToolStatus(
            tool: tool, available: !events.isEmpty || tool.isPresentOnDisk,
            eventCount: events.count, input: input, output: output, total: total, detail: detail)
    }
}
