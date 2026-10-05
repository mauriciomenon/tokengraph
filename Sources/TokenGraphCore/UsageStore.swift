import Foundation
import Observation

@MainActor
@Observable
public final class UsageStore {
    public var events: [TokenEvent] = [] {
        didSet {
            eventTools = Set(events.lazy.map(\.tool))
            enabledEventsCache = nil
            clearAggregationCaches()
        }
    }
    public var statuses: [ToolStatus] = [] {
        didSet { statusTools = Set(statuses.filter(\.available).map(\.tool)) }
    }
    var eventTools: Set<ToolID> = []
    var statusTools: Set<ToolID> = []
    internal(set) var diskTools: Set<ToolID> = []
    var programTools: Set<ToolID> = []
    public internal(set) var toolDetections: [ToolDetection] = []
    /// Agentes sem integracao encontrados como programas instalados.
    public internal(set) var unsupportedAgents: [String] = []
    /// Fontes candidatas da ultima varredura profunda do sistema.
    public internal(set) var deepScanFindings: [UsageDeepScan.Finding] = []
    public var isDeepScanning = false
    var detectionScan: (@Sendable () -> [ToolDetection])?
    var unsupportedScan: (@Sendable () -> [String])?
    public var isRefreshingDisk = false
    /// Eventos de skill (db.sqlite do zcode) carregados uma vez por sessao.
    /// O export precisa dos dados prontos: o ImageRenderer nao espera a tarefa
    /// assincrona da view, e a lista saia vazia no PNG.
    public private(set) var skillEvents: [SkillEvent]?

    /// Cache das estatisticas de skill por (kind, periodo). Invalidado quando os
    /// eventos chegam e nas trocas de periodo/ferramenta (clearAggregationCaches).
    var skillStatsCache: [String: [SkillUsageLoader.SkillStat]] = [:]

    /// Pedido de recarga forcada que chegou com uma recarga em andamento.
    var pendingForcedRefresh = false
    /// O pedido enfileirado pedia tambem a fonte remota (export do Cursor).
    var pendingRemoteRefresh = false
    /// Carga de skills em voo: chamadas concorrentes esperam a MESMA carga, em
    /// vez de abrir os bancos de novo (tres paineis de skill abrem juntos).
    var skillLoadTask: Task<[SkillEvent]?, Never>?
    /// Geracao das cargas de skill: a carga que chegou depois instala a propria
    /// Task e a anterior nao pode zero-a-la ao terminar (ver `ensureSkillEvents`).
    var skillLoadGeneration = 0
    var skillLoadForced = false
    /// Carga injetada (testes): o padrao le o banco do zcode e o cache de
    /// disco do usuario, que teste nenhum deve tocar.
    var skillEventsLoader: (@Sendable () async throws -> [SkillEvent])?
    public var loadedFromCache = false
    public var lastDiskRead: Date?
    public var lastError: String?
    @ObservationIgnored var settingsReadError: String?
    @ObservationIgnored var settingsWriteError: String?
    @ObservationIgnored var lastPersistedSettings: AppSettings?
    public var lastScanDuration: TimeInterval?
    public var lastScanUsedCache = false
    public var cacheByteCount: Int64 = 0
    public var preset: PeriodPreset = .last7d
    public var customFrom: Date = Calendar.current.date(byAdding: .day, value: -7, to: Date()) ?? Date() {
        didSet { clearAggregationCaches() }
    }
    public var customTo: Date = Date() {
        didSet { clearAggregationCaches() }
    }
    public var panels: [ChartPanel] = []
    public var closedPanels: [ChartPanel] = []
    public var settings: AppSettings {
        didSet {
            if settings.disabledTools != oldValue.disabledTools {
                enabledEventsCache = nil
            }
            if settings.disabledTools != oldValue.disabledTools || settings.enabledTools != oldValue.enabledTools {
                clearAggregationCaches()
            }
            if settings.disabledModels != oldValue.disabledModels {
                clearAggregationCaches()
            }
            if settings.customSources != oldValue.customSources {
                updateCustomRoots()
                pendingDetectionRefresh = true
            }
            // Cada mudanca e persistida para nao depender de uma pausa antes de encerrar.
            saveSettings()
        }
    }
    public var redrawToken = UUID()
    public var showingAbout = false
    public var lastAddedPanelID: UUID?
    var isRefreshingDetection = false
    private var didSeedPanels = false
    var userChangedPanels = false
    private var knownAvailableTools: Set<ToolID> = []
    var undoStack: [UISnapshot] = []
    var redoStack: [UISnapshot] = []
    @ObservationIgnored var refreshIO = UsageRefreshIO()
    @ObservationIgnored var diskSnapshot: UsageSnapshot?
    @ObservationIgnored var unpersistedSnapshot: UsageSnapshot?
    @ObservationIgnored var snapshotDisplayEvents: [TokenEvent]?
    @ObservationIgnored var snapshotDisplayStatuses: [ToolStatus]?
    @ObservationIgnored var snapshotReadError: String?
    @ObservationIgnored var refreshTask: Task<RefreshOutcome, Never>?
    @ObservationIgnored var bootstrapTask: Task<Void, Never>?
    @ObservationIgnored var refreshCancellationRequested = false
    @ObservationIgnored var cancelSnapshotLoad: (@Sendable () -> Void)?
    @ObservationIgnored var didLoadSnapshot = false
    private let persistSettings: Bool
    @ObservationIgnored var settingsDestination: URL?
    @ObservationIgnored var panelLayoutDirty = false
    /// Cache lido com status repetido: exige releitura completa uma vez.
    @ObservationIgnored var cacheWasCorrupt = false
    /// Fontes customizadas mudaram: a proxima deteccao roda mesmo em recarga leve.
    var pendingDetectionRefresh = false

    public var availableTools: Set<ToolID> {
        Set(ToolID.allCases.filter(isToolEnabled))
    }

    /// Eventos das ferramentas ligadas na barra lateral. Toda agregação usa isto.
    @ObservationIgnored private var enabledEventsCache: [TokenEvent]?
    @ObservationIgnored var periodToolsCache:
        (range: ClosedRange<Date>, totals: [ToolID: TokenTotals])?

    /// Totais do período global, sem filtro de ferramenta ligada. Inventário da sidebar.
    public var periodInventoryByTool: [ToolID: TokenTotals] {
        let current = range
        if let periodToolsCache, periodToolsCache.range == current {
            return periodToolsCache.totals
        }
        let totals = Aggregation.totalsByTool(events: events, range: current)
        periodToolsCache = (current, totals)
        return totals
    }

    public var activeEvents: [TokenEvent] {
        if settings.disabledTools.isEmpty { return events }
        if let enabledEventsCache { return enabledEventsCache }
        let disabled = Set(settings.disabledTools)
        let result = events.filter { !disabled.contains($0.tool.rawValue) }
        enabledEventsCache = result
        return result
    }

    public var periodTotals: TokenTotals {
        totals(range: range, tools: Set(ToolID.allCases))
    }

    public var warningStatuses: [ToolStatus] {
        statuses.filter { $0.warning != nil || $0.detail != nil }
    }

    public init(settings: AppSettings? = nil, installedTools: Set<ToolID>? = nil) {
        persistSettings = settings == nil
        if let settings {
            self.settings = settings
        } else {
            do { self.settings = try SettingsStore.loadChecked(from: AppPaths.settingsFile) }
            catch {
                self.settings = AppSettings()
                settingsReadError = "Falha ao ler preferencias: \(error.localizedDescription)"
                lastError = settingsReadError
            }
            refreshIO.history = { _ in try UsageArchive.events(at: AppPaths.archiveFile) }
            refreshIO.archiveWarnings = { try UsageArchive.legacyWarnings(at: AppPaths.archiveFile) }
            refreshIO.reconciliationHistory = {
                guard FileManager.default.fileExists(atPath: AppPaths.archiveFile.path) else { return [] }
                return try UsageArchive.events(
                    at: AppPaths.archiveFile, tools: [.dsh, .copilot, .opencode, .qwen, .hermes, .zcode]
                )
            }
            refreshIO.loadHistorical = { tool, previous, stamps, force, roots, historical in
                UsageLoaders.load(
                    tool, previous: previous, stamps: stamps, force: force,
                    customRoots: roots, historicalEvents: historical
                )
            }
        }
        lastPersistedSettings = self.settings
        restorePersistedLayout()
        if settingsReadError == nil { migrateNoPinkColors() }
        diskTools = installedTools ?? []
        programTools = installedTools ?? []
        restorePersistedPeriod()
        updateCustomRoots()
        if !persistSettings {
            // Modo injetado (testes): nao escrever nem ler NADA do usuario.
            // Sem isto um teste corrompe o cache real (ja aconteceu) e ainda
            // varre os bancos de todas as ferramentas para contar skills.
            refreshIO.save = { _ in }
            refreshIO.loadCache = { nil }
            detectionScan = { [] }
            unsupportedScan = { [] }
            skillEventsLoader = { [] }
        }
    }

    /// Falso quando as preferencias vieram injetadas: nenhuma escrita em disco
    /// do usuario (settings ou cache) e permitida nesse modo.
    public var persistsUserData: Bool { persistSettings }

    /// Persiste o layout da edicao atual antes de retornar ao chamador.
    func persistPanelLayout() {
        panelLayoutDirty = true
        flushPanelLayout()
    }

    /// Grava agora o layout pendente, somente quando houve mudanca real.
    public func flushPanelLayout() {
        guard panelLayoutDirty else { return }
        panelLayoutDirty = false
        // Guarda de titulo tambem aqui: qualquer mutacao de layout conserta
        // titulo automatico que ficou apontando para outro grafico, sem
        // depender de a carga ter passado pela normalizacao.
        _ = normalizePanelTitles(&panels)
        _ = normalizePanelTitles(&closedPanels)
        let layout = PanelLayout(
            panels: panels, closedPanels: closedPanels, knownAvailableTools: knownAvailableTools
        )
        guard settings.panelLayout != layout else { return }
        settings.panelLayout = layout
    }

    /// Raizes extras por ferramenta, definidas pelo usuario na janela de ferramentas.
    @ObservationIgnored var customRootsByTool: [ToolID: [URL]] = [:]

    func updateCustomRoots() {
        var grouped: [ToolID: [URL]] = [:]
        for source in settings.customSources {
            let url = URL(fileURLWithPath: SourceScanner.expand(source.path))
            grouped[source.tool, default: []].append(url)
        }
        customRootsByTool = grouped
    }

    public func redraw() {
        redrawToken = UUID()
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(350))
        }
    }

    public func flushSettings() {
        saveSettings()
    }

    public func saveSettings() {
        guard persistSettings else { return }
        guard settingsReadError == nil else {
            lastError = settingsReadError
            return
        }
        guard settings != lastPersistedSettings else { return }
        do {
            try SettingsStore.save(settings, to: settingsDestination, expectedOriginal: lastPersistedSettings)
            lastPersistedSettings = settings
            if lastError == settingsWriteError { lastError = settingsReadError }
            settingsWriteError = nil
        } catch {
            settingsWriteError = "Falha ao gravar preferencias: \(error.localizedDescription)"
            lastError = settingsWriteError
        }
    }

    public func saveCurrentColors(name: String) {
        var collection = settings.activeCollection
        collection.id = UUID()
        collection.name = name
        settings.collections.append(collection)
        settings.activeCollectionID = collection.id
        saveSettings()
    }

    func seedPanelsIfNeeded() {
        if !didSeedPanels && !userChangedPanels {
            panels = ChartPanel.defaultLayout(available: availableTools, settings: settings)
            didSeedPanels = true
            knownAvailableTools = availableTools
            return
        }
        let newcomers = availableTools.subtracting(knownAvailableTools)
        knownAvailableTools = availableTools
        guard !newcomers.isEmpty else { return }
        for index in panels.indices {
            panels[index].tools.formUnion(newcomers)
        }
    }

    func pushUndo() {
        // Qualquer acao nova invalida o refazer (comportamento padrao de
        // desfazer/refazer).
        redoStack.removeAll()
        undoStack.append(UISnapshot(
            closedPanels: closedPanels,
            enabledTools: settings.enabledTools,
            disabledTools: settings.disabledTools,
            disabledModels: settings.disabledModels,
            panels: panels,
            preset: preset,
            customFrom: customFrom,
            customTo: customTo
        ))
        if undoStack.count > 5 {
            undoStack.removeFirst(undoStack.count - 5)
        }
    }

    // MARK: - Agregações memoizadas (invalidadas quando events muda)

    @ObservationIgnored var totalsCache: [String: TokenTotals] = [:]
    @ObservationIgnored var byToolCache: [String: [ToolID: TokenTotals]] = [:]
    @ObservationIgnored var bucketsCache: [String: [TimeBucket]] = [:]
    @ObservationIgnored var modelsCache: [String: [ModelStat]] = [:]
    @ObservationIgnored var visibleToolsCache: [String: [ToolID]] = [:]
    @ObservationIgnored var modelTotalCache: [String: Int] = [:]
    @ObservationIgnored var modelBucketsCache: [String: [ModelPoint]] = [:]
    @ObservationIgnored var heatmapCache:
        [String: HeatmapResult] = [:]
    @ObservationIgnored var insightsCache: [String: HeatmapInsights] = [:]
    @ObservationIgnored var modelInventoryCache: [String: [String: TokenTotals]] = [:]
    /// Mapa canonico modelo -> hex (0.67): compartilhado por graficos e
    /// sidebar; invalidado junto das agregacoes (muda com eventos).
    @ObservationIgnored var modelHexesCache: [String: UInt32]?
    /// Nomes crus cujo modelo normalizado esta desligado; invalidado junto
    /// das agregacoes (muda com eventos e com a lista de modelos desligados).
    @ObservationIgnored var disabledRawModelsCache: Set<String>?
    @ObservationIgnored var resolvedCache: [String: ClosedRange<Date>] = [:]
    @ObservationIgnored var cumulativeCache: [String: [(date: Date, tokens: Int)]] = [:]
}

extension UsageStore {
    /// Layout personalizado da sessao anterior: restaura paineis (inclusive
    /// fechados), normaliza titulos e impede a resemeadura no bootstrap.
    private func restorePersistedLayout() {
        guard var restored = self.settings.panelLayout else {
            panels = ChartPanel.defaultLayout(available: Set(ToolID.allCases), settings: self.settings)
            return
        }
        var normalized = false
        if !self.settings.migratedVerticalLog {
            // Migracao unica da 0.42: paineis verticais existentes abrem
            // com Log ligado; toggles posteriores do usuario persistem.
            self.settings.migratedVerticalLog = true
            for index in restored.panels.indices where restored.panels[index].kind == .modelsVertical {
                restored.panels[index].logScale = true
            }
            normalized = true
        }
        // Titulo e um nome curto: colagem longa persistida por versao
        // anterior volta ao titulo padrao do tipo do grafico, e a limpeza sai
        // do disco na mesma abertura. Titulos padrao antigos ganham a
        // dimensao ferramenta descrita (0.61: Linha/Barras/empilhado).
        if normalizePanelTitles(&restored.panels) { normalized = true }
        if normalizePanelTitles(&restored.closedPanels) { normalized = true }
        if normalized {
            self.settings.panelLayout = restored
            if persistSettings { saveSettings() }
        }
        panels = restored.panels
        closedPanels = restored.closedPanels
        knownAvailableTools = restored.knownAvailableTools.isEmpty
            ? Set(ToolID.allCases) : restored.knownAvailableTools
        userChangedPanels = true
        didSeedPanels = true
    }

    /// Carrega os eventos de skill uma unica vez (cache de disco do loader) e
    /// devolve o mesmo array nas chamadas seguintes: paineis, export de painel
    /// e export em lote compartilham os dados.
    @discardableResult
    public func ensureSkillEvents(force: Bool = false) async -> [SkillEvent] {
        if !force, let skillEvents { return skillEvents }
        if let emAndamento = skillLoadTask {
            let forced = skillLoadForced
            let generation = skillLoadGeneration
            let atual = await emAndamento.value
            if !force || forced { return atual ?? skillEvents ?? [] }
            if skillLoadGeneration != generation, let following = skillLoadTask {
                return await following.value ?? skillEvents ?? []
            }
        }
        guard !Task.isCancelled else { return skillEvents ?? [] }
        let loader = skillEventsLoader
        let task = Task { () -> [SkillEvent]? in
            do {
                let loaded: [SkillEvent]
                if let loader { loaded = try await loader() }
                else {
                    let worker = Task.detached(priority: .utility) { try SkillUsageLoader.load() }
                    loaded = try await withTaskCancellationHandler {
                        try await worker.value
                    } onCancel: {
                        worker.cancel()
                    }
                }
                return Task.isCancelled ? nil : loaded
            } catch is CancellationError {
                return nil
            } catch {
                let message = "Falha ao ler skills: \(error.localizedDescription)"
                lastError = [lastError, message].compactMap { $0 }.joined(separator: "\n")
                AppLog.refresh.error("\(message, privacy: .public)")
                return nil
            }
        }
        let geracao = skillLoadGeneration + 1
        skillLoadGeneration = geracao
        skillLoadTask = task
        skillLoadForced = force
        let loaded = await withTaskCancellationHandler {
            await task.value
        } onCancel: {
            task.cancel()
        }
        if skillLoadGeneration == geracao {
            skillLoadTask = nil
            if !Task.isCancelled, let loaded {
                skillEvents = loaded
                skillStatsCache.removeAll()
            }
        }
        return loaded ?? skillEvents ?? []
    }

    /// Migracao unica da 0.78: nenhuma colecao salva mantem rosa/magenta. O
    /// desenho ja ignora rosa em qualquer posicao (Palette.dePinked); migrar o
    /// valor guardado faz a paleta das preferencias mostrar a cor real.
    private func migrateNoPinkColors() {
        guard !self.settings.migratedNoPinkColors else { return }
        self.settings.migratedNoPinkColors = true
        for index in self.settings.collections.indices {
            let hexByTool = self.settings.collections[index].hexByTool
            for (tool, text) in hexByTool {
                guard let value = UInt32(text, radix: 16), Palette.isPinkHex(value) else { continue }
                self.settings.collections[index].hexByTool[tool] = String(
                    format: "%06X", Palette.dePinked(value))
            }
        }
        if persistSettings { saveSettings() }
    }

    /// Normaliza os titulos de uma lista de paineis: migracao de titulos
    /// padrao antigos (ganham a dimensao ferramenta) e guarda acceptedTitle
    /// (colagem longa/vazia volta ao titulo padrao do tipo). Devolve se algo
    /// mudou, para o chamador gravar o layout de volta.
    func normalizePanelTitles(_ panels: inout [ChartPanel]) -> Bool {
        var changed = false
        for index in panels.indices {
            let kind = panels[index].kind
            if let legacy = kind.legacyDefaultTitle, panels[index].title == legacy {
                panels[index].title = kind.title
                changed = true
            }
            if kind.renamedLegacyTitles.contains(panels[index].title) {
                panels[index].title = kind.title
                changed = true
            }
            // Titulo automatico de OUTRO grafico (painel trocou de tipo antes de
            // a troca renomear o cabecalho): volta ao nome do tipo do painel.
            if panels[index].title != kind.title,
               ChartKind.allCases.contains(where: { other in
                   other != kind && ChartPanel.isAutoTitle(panels[index].title, kind: other)
               })
            {
                panels[index].title = kind.title
                changed = true
            }
            let accepted = ChartPanel.acceptedTitle(panels[index].title, kind: kind)
            if accepted != panels[index].title {
                panels[index].title = accepted
                changed = true
            }
        }
        return changed
    }

    /// Periodo escolhido sobrevive a reabertura: abrir o app ou atualizar
    /// dados nao volta ao padrao de 1 semana (era o flip diario e semanal do
    /// heatmap). Correntes reancoram no instante atual; custom restaura as
    /// datas gravadas.
    private func restorePersistedPeriod() {
        preset = self.settings.periodPreset ?? .last7d
        let now = Date()
        customTo = now
        customFrom = Aggregation.range(preset: preset, from: now, to: now, now: now).lowerBound
        guard preset == .custom else { return }
        if let savedFrom = self.settings.customPeriodFrom { customFrom = savedFrom }
        if let savedTo = self.settings.customPeriodTo { customTo = savedTo }
    }

    public func editPanel<Value: Equatable>(
        _ id: UUID, keyPath: WritableKeyPath<ChartPanel, Value>, value: Value,
        captureUndo: Bool = true, now: Date = Date()
    ) {
        guard let index = panels.firstIndex(where: { $0.id == id }) else { return }
        // Titulo sempre sob guarda: colagem acidental de texto longo nao vira
        // titulo de grafico; texto que enche o limite ou vazio volta ao nome
        // padrao do tipo (guarda tambem aplicada no carregamento).
        let applied: Value
        if keyPath == \ChartPanel.title, let text = value as? String {
            applied = ChartPanel.acceptedTitle(text, kind: panels[index].kind) as? Value ?? value
        } else {
            applied = value
        }
        guard panels[index][keyPath: keyPath] != applied else { return }
        userChangedPanels = true
        if captureUndo { captureBeforeEdit() }
        let previousKind = panels[index].kind
        let previousTitle = panels[index].title
        panels[index][keyPath: keyPath] = applied
        // Titulo automatico acompanha a troca de tipo: quem sai de "Skills por
        // chamada" para "Skills por ferramenta" nao fica com o nome antigo no
        // cabecalho. Titulo escrito pelo usuario e preservado.
        if keyPath == \ChartPanel.kind, let newKind = applied as? ChartKind,
           previousKind != newKind,
           ChartPanel.isAutoTitle(previousTitle, kind: previousKind) {
            panels[index].title = newKind.defaultPanelTitle
        }
        if keyPath == \ChartPanel.usesCustomScale || keyPath == \ChartPanel.scalePreset {
            slideCustomScalePanels(only: id, now: now)
        }
        persistPanelLayout()
    }
}
