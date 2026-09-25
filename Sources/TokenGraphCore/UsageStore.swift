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
    var detectionScan: (@Sendable () -> [ToolDetection])?
    var unsupportedScan: (@Sendable () -> [String])?
    public var isRefreshingDisk = false
    public var loadedFromCache = false
    public var lastDiskRead: Date?
    public var lastError: String?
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
        self.settings = settings ?? SettingsStore.load()
        if let layout = self.settings.panelLayout {
            // Layout personalizado persistido: restaura exatamente o que a
            // sessao anterior deixou, inclusive paineis fechados, e impede a
            // resemeadura no bootstrap.
            var restored = layout
            if !self.settings.migratedVerticalLog {
                // Migracao unica da 0.42: paineis verticais existentes abrem
                // com Log ligado; toggles posteriores do usuario persistem.
                self.settings.migratedVerticalLog = true
                for index in restored.panels.indices where restored.panels[index].kind == .modelsVertical {
                    restored.panels[index].logScale = true
                }
                self.settings.panelLayout = restored
                if persistSettings { try? SettingsStore.save(self.settings) }
            }
            panels = restored.panels
            closedPanels = restored.closedPanels
            knownAvailableTools = restored.knownAvailableTools.isEmpty
                ? Set(ToolID.allCases) : restored.knownAvailableTools
            userChangedPanels = true
            didSeedPanels = true
        } else {
            panels = ChartPanel.defaultLayout(available: Set(ToolID.allCases), settings: self.settings)
        }
        diskTools = installedTools ?? []
        programTools = installedTools ?? []
        preset = .last7d
        let now = Date()
        customTo = now
        customFrom = Aggregation.range(preset: .last7d, from: now, to: now, now: now).lowerBound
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
