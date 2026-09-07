import Foundation
import Observation

@MainActor
@Observable
public final class UsageStore {
    public var events: [TokenEvent] = [] {
        didSet { clearAggregationCaches() }
    }
    public var statuses: [ToolStatus] = []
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
    public var settings: AppSettings {
        didSet {
            if settings.disabledTools != oldValue.disabledTools || settings.enabledTools != oldValue.enabledTools {
                clearAggregationCaches()
            }
        }
    }
    public var redrawToken = UUID()
    public var showingSettings = false
    public var showingAbout = false
    public var lastAddedPanelID: UUID?
    public var isRedrawing = false
    private var didSeedPanels = false
    private var userChangedPanels = false
    private var knownAvailableTools: Set<ToolID> = []
    private var chipUndoOpen = false
    private var undoStack: [UISnapshot] = []
    private let persistSettings: Bool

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
    @ObservationIgnored private var periodToolsCache: (range: ClosedRange<Date>, totals: [ToolID: (input: Int, output: Int, total: Int)])?

    /// Totais do período global, sem filtro de ferramenta ligada. Inventário da sidebar.
    public var periodInventoryByTool: [ToolID: (input: Int, output: Int, total: Int)] {
        let current = range
        if let periodToolsCache, periodToolsCache.range == current {
            return periodToolsCache.totals
        }
        let totals = Aggregation.totalsByTool(events: events, range: current)
        periodToolsCache = (current, totals)
        return totals
    }

    /// Ferramentas com tokens no período global atual, sem olhar override.
    private var toolsWithPeriodTokens: Set<ToolID> {
        Set(periodInventoryByTool.filter { $0.value.total > 0 }.map(\.key))
    }

    public var activeEvents: [TokenEvent] {
        if let enabledEventsCache { return enabledEventsCache }
        let enabled = availableTools
        let result = events.filter { enabled.contains($0.tool) }
        enabledEventsCache = result
        return result
    }

    /// Instalada: tem sessão no disco, evento no store ou status disponível.
    public func isToolInstalled(_ tool: ToolID) -> Bool {
        if tool.isPresentOnDisk { return true }
        if events.contains(where: { $0.tool == tool }) { return true }
        return statuses.contains { $0.tool == tool && $0.available }
    }

    /// Padrão: ligada só se tem dados no período. Zerada ou não instalada nasce desligada.
    public func isToolEnabled(_ tool: ToolID) -> Bool {
        guard isToolInstalled(tool) else { return false }
        if settings.enabledTools.contains(tool.rawValue) { return true }
        if settings.disabledTools.contains(tool.rawValue) { return false }
        return toolsWithPeriodTokens.contains(tool)
    }

    public var sharedTools: Set<ToolID> {
        panels.first?.tools ?? []
    }

    public func setToolsOnAllPanels(_ tools: Set<ToolID>) {
        for index in panels.indices {
            panels[index].tools = tools
        }
    }

    public func setToolEnabled(_ tool: ToolID, enabled: Bool) {
        guard isToolInstalled(tool) else { return }
        let hasData = toolsWithPeriodTokens.contains(tool)
        settings.disabledTools.removeAll { $0 == tool.rawValue }
        settings.enabledTools.removeAll { $0 == tool.rawValue }
        if enabled != hasData {
            if enabled {
                settings.enabledTools.append(tool.rawValue)
            } else {
                settings.disabledTools.append(tool.rawValue)
            }
        }
        if enabled {
            for index in panels.indices {
                panels[index].tools.insert(tool)
            }
        }
        saveSettings()
    }

    public var canUndo: Bool { !undoStack.isEmpty }

    public var periodTotals: (input: Int, output: Int, total: Int) {
        totals(range: range, tools: Set(ToolID.allCases))
    }

    public var warningStatuses: [ToolStatus] {
        statuses.filter { $0.warning != nil }
    }

    public init(settings: AppSettings? = nil) {
        persistSettings = settings == nil
        panels = ChartPanel.defaultLayout(available: Set(ToolID.allCases))
        self.settings = settings ?? SettingsStore.load()
        preset = .week
        let now = Date()
        customTo = now
        customFrom = Aggregation.range(preset: .week, from: now, to: now, now: now).lowerBound
    }

    public func bootstrap() async {
        let cached = await Task.detached(priority: .userInitiated) { () -> (UsageSnapshot, [ToolStatus])? in
            guard let cache = UsageCache.load() else { return nil }
            return (cache, UsageStore.makeStatuses(from: cache.events))
        }.value
        if let cached {
            events = cached.0.events
            statuses = cached.1
            loadedFromCache = true
            lastDiskRead = cached.0.savedAt
            cacheByteCount = UsageCache.sizeOnDisk()
            seedPanelsIfNeeded()
        }
        await refreshFromDisk(force: false)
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

    public func refreshFromDisk(force: Bool) async {
        guard !isRefreshingDisk else { return }
        isRefreshingDisk = true
        lastError = nil
        let started = Date()
        let outcome = await Task.detached(priority: .userInitiated) { () -> RefreshOutcome in
            let stamps = UsageCache.currentStamps()
            if !force, let cache = UsageCache.load(), UsageCache.canReuse(cache, stamps: stamps) {
                return RefreshOutcome(
                    events: cache.events,
                    statuses: UsageStore.makeStatuses(from: cache.events),
                    savedAt: cache.savedAt,
                    fromCache: true
                )
            }
            let loaded = UsageLoaders.loadAll()
            let failed = Set(loaded.statuses.compactMap { $0.warning == nil ? nil : $0.tool })
            let events = UsageCache.mergePreservingFailedTools(
                loaded: loaded.events,
                previous: UsageCache.load()?.events,
                failed: failed
            )
            let savedAt = Date()
            var cacheError: String?
            do {
                try UsageCache.save(UsageSnapshot(
                    savedAt: savedAt,
                    stamps: stamps,
                    events: events,
                    failedTools: failed.map(\.rawValue).sorted()
                ))
            } catch {
                cacheError = "Falha ao gravar cache: \(error.localizedDescription)"
            }
            return RefreshOutcome(events: events, statuses: loaded.statuses, savedAt: savedAt, fromCache: false, cacheError: cacheError)
        }.value
        if preset != .custom {
            let now = Date()
            customTo = now
            customFrom = Aggregation.range(preset: preset, from: now, to: now, now: now).lowerBound
        }
        slideCustomScalePanels()
        if !outcome.fromCache || events.isEmpty {
            events = outcome.events
        } else {
            clearAggregationCaches()
        }
        lastError = outcome.cacheError
        statuses = outcome.statuses
        loadedFromCache = outcome.fromCache
        lastDiskRead = outcome.savedAt
        seedPanelsIfNeeded()
        recordScan(started: started, usedCache: outcome.fromCache)
        isRefreshingDisk = false
        redraw()
    }

    public func addPanel(kind: ChartKind? = nil) {
        userChangedPanels = true
        pushUndo()
        let resolvedKind = kind ?? settings.defaultChartKind
        let tools: Set<ToolID>
        if let shared = panels.first?.tools, !shared.isEmpty {
            tools = shared
        } else if availableTools.isEmpty {
            tools = Set(ToolID.allCases.filter(\.isPresentOnDisk))
        } else {
            tools = availableTools
        }
        let panel: ChartPanel
        if tools.isEmpty {
            panel = ChartPanel(
                title: resolvedKind.title,
                kind: resolvedKind,
                tools: [],
                colorMode: settings.defaultColorMode,
                bestFit: settings.defaultBestFit,
                hideZeroTools: settings.hideZeroTools
            )
        } else {
            panel = ChartPanel(
                title: resolvedKind.title,
                kind: resolvedKind,
                tools: tools,
                colorMode: settings.defaultColorMode,
                bestFit: settings.defaultBestFit,
                hideZeroTools: settings.hideZeroTools
            )
        }
        panels.append(panel)
        lastAddedPanelID = panel.id
    }

    public func removePanel(_ id: UUID) {
        userChangedPanels = true
        pushUndo()
        panels.removeAll { $0.id == id }
    }

    public func replacePanels(_ newPanels: [ChartPanel]) {
        pushUndo()
        panels = newPanels
    }

    public func captureBeforeEdit() {
        chipUndoOpen = false
        pushUndo()
    }

    public func beginChipEdit() {
        guard !chipUndoOpen else { return }
        pushUndo()
        chipUndoOpen = true
    }

    public func undo() {
        guard let snapshot = undoStack.popLast() else { return }
        panels = snapshot.panels
        preset = snapshot.preset
        customFrom = snapshot.customFrom
        customTo = snapshot.customTo
        chipUndoOpen = false
        clearAggregationCaches()
    }

    public func saveSettings() {
        guard persistSettings else { return }
        SettingsStore.save(settings)
    }

    public func saveCurrentColors(name: String) {
        var collection = settings.activeCollection
        collection.id = UUID()
        collection.name = name
        settings.collections.append(collection)
        settings.activeCollectionID = collection.id
        saveSettings()
    }

    private func recordScan(started: Date, usedCache: Bool) {
        lastScanDuration = Date().timeIntervalSince(started)
        lastScanUsedCache = usedCache
        cacheByteCount = UsageCache.sizeOnDisk()
    }

    private func slideCustomScalePanels() {
        let now = Date()
        for index in panels.indices {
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

    private func seedPanelsIfNeeded() {
        if !didSeedPanels && !userChangedPanels {
            panels = ChartPanel.defaultLayout(available: availableTools.isEmpty ? Set(ToolID.allCases) : availableTools)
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

    private func pushUndo() {
        chipUndoOpen = false
        undoStack.append(UISnapshot(panels: panels, preset: preset, customFrom: customFrom, customTo: customTo))
        if undoStack.count > 5 {
            undoStack.removeFirst(undoStack.count - 5)
        }
    }

    // MARK: - Agregações memoizadas (invalidadas quando events muda)

    @ObservationIgnored private var totalsCache: [String: (input: Int, output: Int, total: Int)] = [:]
    @ObservationIgnored private var byToolCache: [String: [ToolID: (input: Int, output: Int, total: Int)]] = [:]
    @ObservationIgnored private var bucketsCache: [String: [TimeBucket]] = [:]
    @ObservationIgnored private var modelsCache: [String: [ModelStat]] = [:]
    @ObservationIgnored private var modelTotalCache: [String: Int] = [:]
    @ObservationIgnored private var modelBucketsCache: [String: [ModelPoint]] = [:]
    @ObservationIgnored private var heatmapCache: [String: (cells: [HeatmapCell], max: Int, rows: Int, columns: Int, rowLabels: [String])] = [:]
    @ObservationIgnored private var insightsCache: [String: HeatmapInsights] = [:]
    @ObservationIgnored private var resolvedCache: [String: ClosedRange<Date>] = [:]

    private func clearAggregationCaches() {
        enabledEventsCache = nil
        periodToolsCache = nil
        totalsCache.removeAll()
        byToolCache.removeAll()
        bucketsCache.removeAll()
        modelsCache.removeAll()
        modelTotalCache.removeAll()
        modelBucketsCache.removeAll()
        heatmapCache.removeAll()
        insightsCache.removeAll()
        resolvedCache.removeAll()
    }

    private func aggKey(_ kind: String, _ range: ClosedRange<Date>, _ tools: Set<ToolID>, _ extra: String = "") -> String {
        let toolKey = tools.map(\.rawValue).sorted().joined(separator: ",")
        return "\(kind)|\(range.lowerBound.timeIntervalSince1970)|\(range.upperBound.timeIntervalSince1970)|\(toolKey)|\(extra)"
    }

    public func totals(range: ClosedRange<Date>, tools: Set<ToolID>) -> (input: Int, output: Int, total: Int) {
        let key = aggKey("totals", range, tools)
        if let cached = totalsCache[key] { return cached }
        let value = Aggregation.totals(events: activeEvents, range: range, tools: tools)
        totalsCache[key] = value
        return value
    }

    public func totalsByTool(range: ClosedRange<Date>) -> [ToolID: (input: Int, output: Int, total: Int)] {
        let key = aggKey("byTool", range, [])
        if let cached = byToolCache[key] { return cached }
        let value = Aggregation.totalsByTool(events: activeEvents, range: range)
        byToolCache[key] = value
        return value
    }

    public func inventoryByTool(range: ClosedRange<Date>) -> [ToolID: (input: Int, output: Int, total: Int)] {
        if range == self.range { return periodInventoryByTool }
        let key = aggKey("inventory", range, [])
        if let cached = byToolCache[key] { return cached }
        let value = Aggregation.totalsByTool(events: events, range: range)
        byToolCache[key] = value
        return value
    }

    public func plottedTools(in panel: ChartPanel, range: ClosedRange<Date>) -> Set<ToolID> {
        let selected = (sharedTools.isEmpty ? panel.tools : sharedTools).intersection(availableTools)
        guard panel.hideZeroTools else { return selected }
        let totals = totalsByTool(range: range)
        return Set(selected.filter { (totals[$0]?.total ?? 0) > 0 })
    }

    public func buckets(range: ClosedRange<Date>, tools: Set<ToolID>) -> [TimeBucket] {
        let key = aggKey("buckets", range, tools)
        if let cached = bucketsCache[key] { return cached }
        let value = Aggregation.buckets(events: activeEvents, range: range, tools: tools)
        bucketsCache[key] = value
        return value
    }

    public func modelBars(range: ClosedRange<Date>, tools: Set<ToolID>, limit: Int) -> [ModelStat] {
        let key = aggKey("models", range, tools, "\(limit)")
        if let cached = modelsCache[key] { return cached }
        let value = Aggregation.modelBars(events: activeEvents, range: range, tools: tools, limit: limit)
        modelsCache[key] = value
        return value
    }

    public func modelBuckets(range: ClosedRange<Date>, tools: Set<ToolID>, limit: Int) -> [ModelPoint] {
        let key = aggKey("modelBuckets", range, tools, "\(limit)")
        if let cached = modelBucketsCache[key] { return cached }
        let topModels = Set(modelBars(range: range, tools: tools, limit: limit).map(\.name))
        let value = Aggregation.modelBuckets(events: activeEvents, range: range, tools: tools, topModels: topModels)
        modelBucketsCache[key] = value
        return value
    }

    public func modelGrandTotal(range: ClosedRange<Date>, tools: Set<ToolID>) -> Int {
        let key = aggKey("modelTotal", range, tools)
        if let cached = modelTotalCache[key] { return cached }
        let value = Aggregation.modelGrandTotal(events: activeEvents, range: range, tools: tools)
        modelTotalCache[key] = value
        return value
    }

    public func heatmapCells(
        range: ClosedRange<Date>,
        tools: Set<ToolID>,
        maxColumns: Int = 52
    ) -> (cells: [HeatmapCell], max: Int, rows: Int, columns: Int, rowLabels: [String]) {
        let key = aggKey("heatmap", range, tools, "\(maxColumns)")
        if let cached = heatmapCache[key] { return cached }
        let value = Aggregation.heatmapCells(
            events: activeEvents,
            range: range,
            tools: tools,
            maxColumns: maxColumns
        )
        heatmapCache[key] = value
        return value
    }

    public func insights(range: ClosedRange<Date>, tools: Set<ToolID>) -> HeatmapInsights {
        let dayStamp = Calendar.current.startOfDay(for: Date()).timeIntervalSince1970
        let key = aggKey("insights", range, tools, "\(dayStamp)")
        if let cached = insightsCache[key] { return cached }
        let value = Aggregation.insights(events: activeEvents, range: range, tools: tools)
        insightsCache[key] = value
        return value
    }

    public func resolvedRange(panel: ChartPanel) -> ClosedRange<Date> {
        let global = range
        let extra = "\(panel.id.uuidString)|\(panel.usesCustomScale)|\(panel.scalePreset.rawValue)|\(panel.scaleFrom.timeIntervalSince1970)|\(panel.scaleTo.timeIntervalSince1970)|\(panel.bestFit)"
        let key = aggKey("resolved", global, panel.tools, extra)
        if let cached = resolvedCache[key] { return cached }
        let value = Aggregation.resolvedRange(global: global, panel: panel, events: activeEvents)
        resolvedCache[key] = value
        return value
    }

    nonisolated static func makeStatuses(from events: [TokenEvent]) -> [ToolStatus] {
        var byTool: [ToolID: (count: Int, input: Int, output: Int, total: Int)] = [:]
        for event in events {
            var current = byTool[event.tool] ?? (0, 0, 0, 0)
            current.count += 1
            current.input += event.input
            current.output += event.output
            current.total += event.total
            byTool[event.tool] = current
        }
        return ToolID.allCases.map { tool in
            let aggregate = byTool[tool] ?? (0, 0, 0, 0)
            return ToolStatus(
                tool: tool,
                available: aggregate.count > 0 || tool.isPresentOnDisk,
                eventCount: aggregate.count,
                input: aggregate.input,
                output: aggregate.output,
                total: aggregate.total
            )
        }
    }
}

private struct RefreshOutcome: Sendable {
    var events: [TokenEvent]
    var statuses: [ToolStatus]
    var savedAt: Date
    var fromCache: Bool
    var cacheError: String? = nil
}
