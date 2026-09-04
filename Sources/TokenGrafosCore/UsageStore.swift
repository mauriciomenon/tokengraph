import Foundation
import Observation

@MainActor
@Observable
public final class UsageStore {
    public var events: [TokenEvent] = []
    public var statuses: [ToolStatus] = []
    public var isLoading = false
    public var lastError: String?
    public var preset: PeriodPreset = .year
    public var customFrom: Date = Calendar.current.date(byAdding: .year, value: -1, to: Date()) ?? Date()
    public var customTo: Date = Date()
    public var panels: [ChartPanel] = []
    private var didSeedPanels = false

    public var range: ClosedRange<Date> {
        Aggregation.range(preset: preset, from: customFrom, to: customTo)
    }

    public var availableTools: Set<ToolID> {
        Set(statuses.filter { $0.eventCount > 0 }.map(\.tool))
    }

    public init() {
        panels = ChartPanel.defaultLayout(available: Set(ToolID.allCases))
    }

    public func applyPreset(_ preset: PeriodPreset) {
        self.preset = preset
        if preset != .custom {
            let now = Date()
            customTo = now
            customFrom = Aggregation.range(preset: preset, from: now, to: now, now: now).lowerBound
        }
    }

    public func reload() async {
        isLoading = true
        lastError = nil
        let loaded = await Task.detached(priority: .userInitiated) {
            UsageLoaders.loadAll()
        }.value
        events = loaded.events
        statuses = loaded.statuses
        if !didSeedPanels {
            panels = ChartPanel.defaultLayout(available: availableTools.isEmpty ? Set(ToolID.allCases) : availableTools)
            didSeedPanels = true
        }
        isLoading = false
    }

    public func addPanel() {
        let tools = availableTools.isEmpty ? Set(ToolID.allCases.prefix(2)) : availableTools
        panels.append(
            ChartPanel(
                title: "Painel \(panels.count + 1)",
                kind: .line,
                tools: Set(tools.prefix(2)),
                colorMode: .brand
            )
        )
    }

    public func removePanel(_ id: UUID) {
        panels.removeAll { $0.id == id }
    }

    public func movePanel(from source: IndexSet, to destination: Int) {
        panels.move(fromOffsets: source, toOffset: destination)
    }
}
