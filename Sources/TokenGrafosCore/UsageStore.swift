import Foundation
import Observation

@MainActor
@Observable
public final class UsageStore {
    public var events: [TokenEvent] = []
    public var statuses: [ToolStatus] = []
    public var isRefreshingDisk = false
    public var loadedFromCache = false
    public var lastDiskRead: Date?
    public var lastError: String?
    public var preset: PeriodPreset = .year
    public var customFrom: Date = Calendar.current.date(byAdding: .year, value: -1, to: Date()) ?? Date()
    public var customTo: Date = Date()
    public var panels: [ChartPanel] = []
    public var settings: AppSettings = SettingsStore.load()
    public var redrawToken = UUID()
    public var showingSettings = false
    public var showingAbout = false
    private var didSeedPanels = false
    private var undoStack: [UISnapshot] = []

    public var range: ClosedRange<Date> {
        Aggregation.range(preset: preset, from: customFrom, to: customTo)
    }

    public var availableTools: Set<ToolID> {
        Set(statuses.filter { $0.eventCount > 0 }.map(\.tool))
    }

    public var canUndo: Bool { !undoStack.isEmpty }

    public init() {
        panels = ChartPanel.defaultLayout(available: Set(ToolID.allCases))
        applyPreset(.year)
    }

    public func bootstrap() async {
        if let cache = UsageCache.load() {
            events = cache.events
            statuses = statuses(from: cache.events)
            loadedFromCache = true
            lastDiskRead = cache.savedAt
            seedPanelsIfNeeded()
        }
        await refreshFromDisk(force: false)
    }

    public func applyPreset(_ preset: PeriodPreset) {
        pushUndo()
        self.preset = preset
        if preset != .custom {
            let now = Date()
            customTo = now
            customFrom = Aggregation.range(preset: preset, from: now, to: now, now: now).lowerBound
        }
    }

    public func redraw() {
        redrawToken = UUID()
    }

    public func refreshFromDisk(force: Bool) async {
        isRefreshingDisk = true
        lastError = nil
        let stamps = UsageCache.currentStamps()
        if !force, let cache = UsageCache.load(), cache.stamps == stamps {
            events = cache.events
            statuses = statuses(from: cache.events)
            loadedFromCache = true
            lastDiskRead = cache.savedAt
            seedPanelsIfNeeded()
            isRefreshingDisk = false
            redraw()
            return
        }
        let loaded = await Task.detached(priority: .userInitiated) {
            UsageLoaders.loadAll()
        }.value
        events = loaded.events
        statuses = loaded.statuses
        loadedFromCache = false
        lastDiskRead = Date()
        UsageCache.save(UsageSnapshot(savedAt: lastDiskRead ?? Date(), stamps: stamps, events: loaded.events))
        seedPanelsIfNeeded()
        isRefreshingDisk = false
        redraw()
    }

    public func addPanel(kind: ChartKind = .line) {
        pushUndo()
        let tools = availableTools.isEmpty ? Set(ToolID.allCases.prefix(2)) : availableTools
        panels.append(
            ChartPanel(
                title: kind.title,
                kind: kind,
                tools: Set(Array(tools).prefix(kind == .heatmap || kind == .cumulative || kind == .stackedTools ? tools.count : 2)),
                colorMode: .brand
            )
        )
    }

    public func removePanel(_ id: UUID) {
        pushUndo()
        panels.removeAll { $0.id == id }
    }

    public func replacePanels(_ newPanels: [ChartPanel]) {
        pushUndo()
        panels = newPanels
    }

    public func captureBeforeEdit() {
        pushUndo()
    }

    public func undo() {
        guard let snapshot = undoStack.popLast() else { return }
        panels = snapshot.panels
        preset = snapshot.preset
        customFrom = snapshot.customFrom
        customTo = snapshot.customTo
        redraw()
    }

    public func saveSettings() {
        SettingsStore.save(settings)
        redraw()
    }

    public func saveCurrentColors(name: String) {
        var collection = settings.activeCollection
        collection.id = UUID()
        collection.name = name
        settings.collections.append(collection)
        settings.activeCollectionID = collection.id
        saveSettings()
    }

    private func seedPanelsIfNeeded() {
        if !didSeedPanels {
            panels = ChartPanel.defaultLayout(available: availableTools.isEmpty ? Set(ToolID.allCases) : availableTools)
            didSeedPanels = true
        }
    }

    private func pushUndo() {
        undoStack.append(UISnapshot(panels: panels, preset: preset, customFrom: customFrom, customTo: customTo))
        if undoStack.count > 5 {
            undoStack.removeFirst(undoStack.count - 5)
        }
    }

    private func statuses(from events: [TokenEvent]) -> [ToolStatus] {
        ToolID.allCases.map { tool in
            let subset = events.filter { $0.tool == tool }
            return ToolStatus(
                tool: tool,
                available: !subset.isEmpty,
                eventCount: subset.count,
                input: subset.reduce(0) { $0 + $1.input },
                output: subset.reduce(0) { $0 + $1.output },
                total: subset.reduce(0) { $0 + $1.total }
            )
        }
    }
}
