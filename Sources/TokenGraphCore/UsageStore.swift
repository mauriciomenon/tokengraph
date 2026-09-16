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
    private var eventTools: Set<ToolID> = []
    private var statusTools: Set<ToolID> = []
    private(set) var diskTools: Set<ToolID> = []
    private var programTools: Set<ToolID> = []
    public private(set) var toolDetections: [ToolDetection] = []
    /// Agentes sem integracao encontrados como programas instalados.
    public private(set) var unsupportedAgents: [String] = []
    var detectionScan: (@Sendable () -> [ToolDetection])?
    var unsupportedScan: (@Sendable () -> [String])?
    public var isRefreshingDisk = false
    public var loadedFromCache = false
    public var lastDiskRead: Date?
    public var lastError: String?
    public var lastScanDuration: TimeInterval?
    public var lastScanUsedCache = false
    public var cacheByteCount: Int64 = 0
    public var preset: PeriodPreset = .week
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
            if settings.customSources != oldValue.customSources {
                updateCustomRoots()
                pendingDetectionRefresh = true
            }
        }
    }
    public var redrawToken = UUID()
    public var showingSettings = false
    public var showingAbout = false
    public var lastAddedPanelID: UUID?
    public var isRedrawing = false
    private var didSeedPanels = false
    var userChangedPanels = false
    private var knownAvailableTools: Set<ToolID> = []
    var chipUndoOpen = false
    var undoStack: [UISnapshot] = []
    @ObservationIgnored var refreshIO = UsageRefreshIO()
    @ObservationIgnored var diskSnapshot: UsageSnapshot?
    @ObservationIgnored var didLoadSnapshot = false
    private let persistSettings: Bool
    @ObservationIgnored var settingsDestination: URL?
    @ObservationIgnored var panelLayoutDirty = false
    @ObservationIgnored var layoutPersistTask: Task<Void, Never>?
    /// Cache lido com status repetido: exige releitura completa uma vez.
    @ObservationIgnored var cacheWasCorrupt = false
    /// Fontes customizadas mudaram: a proxima deteccao roda mesmo em recarga leve.
    var pendingDetectionRefresh = false

    /// Intervalo estável: para presets não-custom usa as datas travadas em applyPreset
    /// (deslizadas a cada refresh), para não derivar a cada frame e manter o cache válido.
    public var range: ClosedRange<Date> {
        if preset == .custom {
            return min(customFrom, customTo)...max(customFrom, customTo)
        }
        return customFrom...customTo
    }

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

    /// Instalacao exige executavel ou aplicativo detectado.
    public func isToolInstalled(_ tool: ToolID) -> Bool {
        programTools.contains(tool)
    }

    /// Historicos continuam utilizaveis mesmo sem o programa instalado.
    public func isToolAvailable(_ tool: ToolID) -> Bool {
        isToolInstalled(tool) || diskTools.contains(tool) || eventTools.contains(tool) || statusTools.contains(tool)
    }

    public func refreshToolDetection(
        scan: (@Sendable () -> [ToolDetection])? = nil
    ) async {
        if let scan { detectionScan = scan }
        let custom = customRootsByTool
        let activeScan: @Sendable () -> [ToolDetection] =
            detectionScan ?? { ToolDetection.scan(roots: ToolDetection.dataRoots(custom: custom)) }
        let activeUnsupported: @Sendable () -> [String] =
            unsupportedScan ?? { ToolDetection.scanUnsupportedAgents() }
        async let detections = Task.detached(priority: .utility, operation: activeScan).value
        async let unsupported = Task.detached(priority: .utility, operation: activeUnsupported).value
        let (foundDetections, foundUnsupported) = await (detections, unsupported)
        guard !Task.isCancelled else { return }
        pendingDetectionRefresh = false
        toolDetections = foundDetections
        unsupportedAgents = foundUnsupported
        programTools = Set(foundDetections.lazy.filter { !$0.programPaths.isEmpty }.map(\.tool))
        diskTools = Set(foundDetections.lazy.filter { !$0.dataPaths.isEmpty }.map(\.tool))
    }

    public func toolGroups(range: ClosedRange<Date>) -> (installed: [ToolID], other: [ToolID]) {
        let inventory = inventoryByTool(range: range)
        let ordered = ToolOrder.sorted(
            Array(ToolID.allCases), mode: settings.toolSort, custom: settings.customToolOrder
        ) { inventory[$0]?.total ?? 0 }
        var installed: [ToolID] = []
        var other: [ToolID] = []
        for tool in ordered {
            if isToolInstalled(tool) {
                installed.append(tool)
            } else {
                other.append(tool)
            }
        }
        return (installed, other)
    }

    /// Ferramentas do menu da esquerda: instaladas e com consumo no periodo.
    /// Instaladas sem uso e nao instaladas ficam somente na janela de
    /// ferramentas, sem fila de linhas esmaecidas na sidebar.
    public func sidebarTools(range: ClosedRange<Date>) -> [ToolID] {
        let inventory = inventoryByTool(range: range)
        return toolGroups(range: range).installed.filter { (inventory[$0]?.total ?? 0) > 0 }
    }

    /// Ferramentas uteis em seletores: com consumo no periodo, entre as
    /// instaladas e as que tem historico reconhecido no disco.
    public func selectableTools(range: ClosedRange<Date>) -> [ToolID] {
        let inventory = inventoryByTool(range: range)
        let groups = toolGroups(range: range)
        let withData: (ToolID) -> Bool = { (inventory[$0]?.total ?? 0) > 0 }
        return groups.installed.filter(withData) + groups.other.filter { withData($0) && isToolAvailable($0) }
    }

    /// Padrão: ligada só se tem dados no período. Zerada ou não instalada nasce desligada.
    public func isToolEnabled(_ tool: ToolID) -> Bool {
        isToolEnabled(tool, range: range)
    }

    public func isToolEnabled(_ tool: ToolID, range: ClosedRange<Date>) -> Bool {
        guard isToolAvailable(tool), !settings.disabledTools.contains(tool.rawValue) else { return false }
        if settings.enabledTools.contains(tool.rawValue) { return true }
        return (inventoryByTool(range: range)[tool]?.total ?? 0) > 0
    }

    public var sharedTools: Set<ToolID> {
        panels.first?.tools ?? []
    }

    public func setToolEnabled(_ tool: ToolID, enabled: Bool) {
        guard isToolAvailable(tool) else { return }
        pushUndo()
        settings.disabledTools.removeAll { $0 == tool.rawValue }
        settings.enabledTools.removeAll { $0 == tool.rawValue }
        if enabled {
            settings.enabledTools.append(tool.rawValue)
        } else {
            settings.disabledTools.append(tool.rawValue)
        }
        if enabled {
            for index in panels.indices {
                panels[index].tools.insert(tool)
            }
            persistPanelLayout()
        }
        saveSettings()
    }

    public var canUndo: Bool { !undoStack.isEmpty }

    public var periodTotals: TokenTotals {
        totals(range: range, tools: Set(ToolID.allCases))
    }

    public var warningStatuses: [ToolStatus] {
        statuses.filter { $0.warning != nil || $0.detail != nil }
    }

    public init(settings: AppSettings? = nil, installedTools: Set<ToolID>? = nil) {
        persistSettings = settings == nil
        self.settings = settings ?? SettingsStore.load()
        if let layout = self.settings.panelLayout {
            // Layout personalizado persistido: restaura exatamente o que a
            // sessao anterior deixou, inclusive paineis fechados, e impede a
            // resemeadura no bootstrap.
            panels = layout.panels
            closedPanels = layout.closedPanels
            knownAvailableTools = layout.knownAvailableTools.isEmpty
                ? Set(ToolID.allCases) : layout.knownAvailableTools
            userChangedPanels = true
            didSeedPanels = true
        } else {
            panels = ChartPanel.defaultLayout(available: Set(ToolID.allCases), settings: self.settings)
        }
        diskTools = installedTools ?? []
        programTools = installedTools ?? []
        preset = .week
        let now = Date()
        customTo = now
        customFrom = Aggregation.range(preset: .week, from: now, to: now, now: now).lowerBound
        updateCustomRoots()
        if !persistSettings {
            // Modo injetado (testes): nao escrever nem ler o cache real do
            // usuario. Sem isto, um teste pode corromper o cache da maquina.
            refreshIO.save = { _ in }
            refreshIO.loadCache = { nil }
        }
    }

    /// Falso quando as preferencias vieram injetadas: nenhuma escrita em disco
    /// do usuario (settings ou cache) e permitida nesse modo.
    public var persistsUserData: Bool { persistSettings }

    /// Agenda a gravacao do layout. Edicoes de texto chegam a cada tecla e nao
    /// podem escrever o settings.json por caractere; a gravacao real acontece
    /// apos uma pausa curta ou no flush (saida de cena, encerramento).
    func persistPanelLayout() {
        panelLayoutDirty = true
        layoutPersistTask?.cancel()
        layoutPersistTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            self?.flushPanelLayout()
        }
    }

    /// Grava agora o layout pendente, somente quando houve mudanca real.
    public func flushPanelLayout() {
        layoutPersistTask?.cancel()
        layoutPersistTask = nil
        guard panelLayoutDirty else { return }
        panelLayoutDirty = false
        let layout = PanelLayout(
            panels: panels, closedPanels: closedPanels, knownAvailableTools: knownAvailableTools
        )
        guard settings.panelLayout != layout else { return }
        settings.panelLayout = layout
        saveSettings()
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

    public func applyPreset(_ preset: PeriodPreset) {
        chipUndoOpen = false
        pushUndo()
        self.preset = preset
        if preset != .custom {
            let now = Date()
            customTo = now
            customFrom = Aggregation.range(preset: preset, from: now, to: now, now: now).lowerBound
        }
        clearAggregationCaches()
    }

    public func redraw() {
        redrawToken = UUID()
        isRedrawing = true
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(350))
            isRedrawing = false
        }
    }

    public func saveSettings() {
        guard persistSettings else { return }
        do {
            try SettingsStore.save(settings, to: settingsDestination)
        } catch {
            lastError = "Falha ao gravar preferencias: \(error.localizedDescription)"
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

    func slideCustomScalePanels(only panelID: UUID? = nil, now: Date = Date()) {
        for index in panels.indices {
            if let panelID, panels[index].id != panelID { continue }
            guard panels[index].usesCustomScale, panels[index].scalePreset != .custom else { continue }
            panels[index].scaleTo = now
            panels[index].scaleFrom = Aggregation.range(
                preset: panels[index].scalePreset,
                from: now,
                to: now,
                now: now
            ).lowerBound
        }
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
        chipUndoOpen = false
        undoStack.append(UISnapshot(
            closedPanels: closedPanels,
            enabledTools: settings.enabledTools,
            disabledTools: settings.disabledTools,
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
    @ObservationIgnored var modelTotalCache: [String: Int] = [:]
    @ObservationIgnored var modelBucketsCache: [String: [ModelPoint]] = [:]
    @ObservationIgnored var heatmapCache:
        [String: HeatmapResult] = [:]
    @ObservationIgnored var insightsCache: [String: HeatmapInsights] = [:]
    @ObservationIgnored var resolvedCache: [String: ClosedRange<Date>] = [:]
    @ObservationIgnored var cumulativeCache: [String: [(date: Date, tokens: Int)]] = [:]
}

extension UsageStore {
    public func editPanel<Value: Equatable>(
        _ id: UUID, keyPath: WritableKeyPath<ChartPanel, Value>, value: Value,
        captureUndo: Bool = true, now: Date = Date()
    ) {
        guard let index = panels.firstIndex(where: { $0.id == id }),
              panels[index][keyPath: keyPath] != value else { return }
        userChangedPanels = true
        if captureUndo { captureBeforeEdit() }
        panels[index][keyPath: keyPath] = value
        if keyPath == \ChartPanel.usesCustomScale || keyPath == \ChartPanel.scalePreset {
            slideCustomScalePanels(only: id, now: now)
        }
        persistPanelLayout()
    }
}
