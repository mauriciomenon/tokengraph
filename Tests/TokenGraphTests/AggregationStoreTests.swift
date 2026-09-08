import Foundation
import Testing
@testable import TokenGraphCore

extension AggregationTests {
    @Test @MainActor func disabledToolsAreExcludedEverywhere() {
        let store = UsageStore(settings: AppSettings())
        let start = store.range.lowerBound.addingTimeInterval(3600)
        store.events = [
            TokenEvent(date: start, tool: .codex, model: "gpt-5", input: 10, output: 1, total: 11),
            TokenEvent(date: start, tool: .claude, model: "sonnet", input: 20, output: 2, total: 22)
        ]
        store.statuses = UsageStore.makeStatuses(from: store.events)
        let range = start...start.addingTimeInterval(3600)
        #expect(store.totals(range: range, tools: [.codex, .claude]).total == 33)
        #expect(store.isToolEnabled(.codex))
        store.setToolEnabled(.codex, enabled: false)
        #expect(!store.isToolEnabled(.codex))
        #expect(store.totals(range: range, tools: [.codex, .claude]).total == 22)
        #expect(store.buckets(range: range, tools: [.codex, .claude]).count == 1)
        store.setToolEnabled(.codex, enabled: true)
        #expect(store.totals(range: range, tools: [.codex, .claude]).total == 33)
    }

    @Test @MainActor func zeroAndNotInstalledToolsAreOffByDefault() {
        let store = UsageStore(settings: AppSettings())
        let inRange = store.range.lowerBound.addingTimeInterval(3600)
        let outside = Date(timeIntervalSince1970: 1_000_000)
        store.events = [
            TokenEvent(date: inRange, tool: .codex, model: "gpt-5", input: 10, output: 1, total: 11),
            TokenEvent(date: outside, tool: .claude, model: "sonnet", input: 20, output: 2, total: 22)
        ]
        store.statuses = UsageStore.makeStatuses(from: store.events)
        #expect(store.isToolEnabled(.codex))
        #expect(!store.isToolEnabled(.claude))
        #expect(!store.isToolEnabled(.piCLI))
        store.setToolEnabled(.piCLI, enabled: true)
        #expect(!store.isToolEnabled(.piCLI) || ToolID.piCLI.isPresentOnDisk)
        if !ToolID.piCLI.isPresentOnDisk {
            #expect(!store.settings.enabledTools.contains("pi"))
        }
        store.setToolEnabled(.claude, enabled: true)
        #expect(store.isToolEnabled(.claude))
        #expect(store.settings.enabledTools.contains("claude"))
        store.setToolEnabled(.claude, enabled: false)
        #expect(!store.isToolEnabled(.claude))
        #expect(!store.settings.enabledTools.contains("claude"))
    }

    @Test @MainActor func periodInventoryKeepsDisabledToolAndIgnoresOutsideRange() {
        let store = UsageStore(settings: AppSettings())
        let inRange = store.range.lowerBound.addingTimeInterval(3600)
        store.events = [
            TokenEvent(date: inRange, tool: .codex, input: 10, output: 4, total: 14),
            TokenEvent(date: Date(timeIntervalSince1970: 1), tool: .claude, input: 99, output: 1, total: 100)
        ]
        #expect(store.periodInventoryByTool[.codex]?.total == 14)
        #expect(store.periodInventoryByTool[.claude] == nil || store.periodInventoryByTool[.claude]?.total == 0)
        store.setToolEnabled(.codex, enabled: false)
        #expect(store.periodInventoryByTool[.codex]?.total == 14)
        #expect((store.totalsByTool(range: store.range)[.codex]?.total ?? 0) == 0)
        let ordered = ToolOrder.sorted([.claude, .codex], mode: .usage, custom: []) {
            store.periodInventoryByTool[$0]?.total ?? 0
        }
        #expect(ordered.first == .codex)
    }

    @Test @MainActor func customRangeChangeInvalidatesEnablementAndTotals() {
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        let now = Date()
        store.applyPreset(.custom)
        store.customFrom = now.addingTimeInterval(-3600)
        store.customTo = now
        store.events = [
            TokenEvent(date: now.addingTimeInterval(-86400 * 10), tool: .codex, input: 10, output: 0, total: 10)
        ]
        _ = store.activeEvents
        #expect(!store.isToolEnabled(.codex))
        #expect(store.activeEvents == store.events)
        #expect(store.totals(range: store.range, tools: [.codex]).total == 0)
        #expect(store.periodTotals.total == 0)

        store.customFrom = now.addingTimeInterval(-86400 * 20)
        #expect(store.isToolEnabled(.codex))
        #expect(store.activeEvents.count == 1)
        #expect(store.periodTotals.total == 10)

        store.customFrom = now.addingTimeInterval(-3600)
        #expect(!store.isToolEnabled(.codex))
        #expect(store.activeEvents == store.events)
        #expect(store.totals(range: store.range, tools: [.codex]).total == 0)
        #expect(store.periodTotals.total == 0)
    }

    @Test @MainActor func globalRangeIsStableAcrossCalls() {
        let store = UsageStore(settings: AppSettings())
        #expect(store.range == store.range)
    }

    @Test @MainActor func usageOrderPutsBiggerPeriodTotalFirst() {
        let store = UsageStore(settings: AppSettings())
        let date = store.customTo.addingTimeInterval(-60)
        store.events = [
            TokenEvent(date: date, tool: .zcode, model: "glm-5.2", input: 82_000_000, output: 0, total: 82_000_000),
            TokenEvent(date: date, tool: .qwen, model: "qwen3", input: 21_000_000, output: 0, total: 21_000_000)
        ]
        store.statuses = UsageStore.makeStatuses(from: store.events)
        let totals = store.totalsByTool(range: store.range)
        #expect((totals[.zcode]?.total ?? 0) > (totals[.qwen]?.total ?? 0))
        let ordered = ToolOrder.sorted([.qwen, .zcode], mode: .usage, custom: []) { totals[$0]?.total ?? 0 }
        #expect(ordered.first == .zcode)
    }

    @Test @MainActor func freshStoreHasNoUndoAndWeekRange() {
        let store = UsageStore(settings: AppSettings())
        #expect(!store.canUndo)
        #expect(store.preset == .week)
        let days = store.range.upperBound.timeIntervalSince(store.range.lowerBound) / 86400
        #expect(days > 6 && days < 8)
    }

    @Test @MainActor func presetSwitchUpdatesGlobalRangeConsistently() {
        let store = UsageStore(settings: AppSettings())
        store.applyPreset(.month)
        let monthDays = store.range.upperBound.timeIntervalSince(store.range.lowerBound) / 86400
        #expect(monthDays > 27 && monthDays < 32)
        store.applyPreset(.year)
        let yearDays = store.range.upperBound.timeIntervalSince(store.range.lowerBound) / 86400
        #expect(yearDays > 360 && yearDays < 370)
        store.applyPreset(.custom)
        store.customFrom = Date(timeIntervalSince1970: 1_700_000_000)
        store.customTo = Date(timeIntervalSince1970: 1_700_100_000)
        #expect(store.range.lowerBound == Date(timeIntervalSince1970: 1_700_000_000))
    }

    @Test @MainActor func memoizedAggregationsReturnSameValuesAndInvalidateOnEventsChange() {
        let store = UsageStore(settings: AppSettings())
        let start = store.range.lowerBound.addingTimeInterval(3600)
        store.events = [
            TokenEvent(date: start, tool: .codex, model: "gpt-5", input: 10, output: 1, total: 11),
            TokenEvent(date: start, tool: .claude, model: "sonnet", input: 20, output: 2, total: 22)
        ]
        store.statuses = UsageStore.makeStatuses(from: store.events)
        let range = start...start.addingTimeInterval(3600)
        let first = store.totals(range: range, tools: [.codex])
        let second = store.totals(range: range, tools: [.codex])
        #expect(first.total == 11)
        #expect(second.total == 11)
        let bucketsFirst = store.buckets(range: range, tools: [.codex, .claude])
        let bucketsSecond = store.buckets(range: range, tools: [.codex, .claude])
        #expect(bucketsFirst == bucketsSecond)
        #expect(bucketsFirst.count == 2)
        store.events = [TokenEvent(date: start, tool: .codex, model: "gpt-5", input: 99, output: 1, total: 100)]
        store.statuses = UsageStore.makeStatuses(from: store.events)
        let afterChange = store.totals(range: range, tools: [.codex])
        #expect(afterChange.total == 100)
    }

    @Test @MainActor func sharedToolsStayInSyncAcrossPanels() {
        let store = UsageStore(settings: AppSettings())
        store.panels = ChartPanel.defaultLayout(available: [.codex, .piCLI, .zcode])
        store.setToolsOnAllPanels([.codex, .piCLI])
        #expect(store.panels.allSatisfy { $0.tools == [.codex, .piCLI] })
        store.addPanel(kind: .line)
        #expect(store.panels.last?.tools == [.codex, .piCLI])
        #expect(store.sharedTools == [.codex, .piCLI])
    }

    @Test @MainActor func injectedSettingsDoNotWriteUserSettingsFile() {
        let url = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/TokenGraph/settings.json")
        let before = try? Data(contentsOf: url)
        let store = UsageStore(settings: AppSettings())
        store.statuses = UsageStore.makeStatuses(from: [
            TokenEvent(date: Date(), tool: .codex, input: 1, output: 0, total: 1)
        ])
        store.setToolEnabled(.codex, enabled: false)
        store.setToolEnabled(.piCLI, enabled: true)
        let after = try? Data(contentsOf: url)
        #expect(before == after)
    }

    @Test @MainActor func hideZeroToggleKeepsZeroToolsWhenOff() {
        let store = UsageStore(settings: AppSettings())
        let start = store.range.lowerBound.addingTimeInterval(3600)
        store.events = [
            TokenEvent(date: start, tool: .codex, input: 10, output: 0, total: 10),
            TokenEvent(date: Date(timeIntervalSince1970: 1), tool: .claude, input: 0, output: 0, total: 0)
        ]
        store.setToolEnabled(.claude, enabled: true)
        var panel = ChartPanel(
            title: "Linha", kind: .line, tools: [.codex, .claude], colorMode: .brand, hideZeroTools: false)
        store.panels = [panel]
        let shown = store.plottedTools(in: panel, range: store.range)
        #expect(shown.contains(.claude))
        #expect(shown.contains(.codex))
        panel.hideZeroTools = true
        store.panels = [panel]
        let hidden = store.plottedTools(in: panel, range: store.range)
        #expect(hidden.contains(.codex))
        #expect(!hidden.contains(.claude))
    }

    @Test @MainActor func emptyPanelDoesNotUsePrefixOfAllTools() {
        let installed: Set<ToolID> = [.codex, .claude, .cursor]
        let store = UsageStore(settings: AppSettings(), installedTools: installed)
        store.panels = []
        store.addPanel(kind: .line)
        #expect(store.panels.last?.tools == installed)
        let emptyStore = UsageStore(settings: AppSettings(), installedTools: [])
        emptyStore.panels = []
        emptyStore.addPanel(kind: .line)
        #expect(emptyStore.panels.last?.tools == [])
    }
}

extension AggregationTests {
    @Test @MainActor func enablingToolPutsItBackOnEveryPanel() {
        let store = UsageStore(settings: AppSettings())
        store.panels = ChartPanel.defaultLayout(available: [.codex])
        store.setToolsOnAllPanels([.codex])
        store.events = [TokenEvent(date: Date(timeIntervalSince1970: 1), tool: .claude, input: 1, output: 0, total: 1)]
        store.setToolEnabled(.claude, enabled: true)
        #expect(store.panels.allSatisfy { $0.tools.contains(.claude) })
    }
}
