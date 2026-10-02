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
        #expect(store.preset == .last7d)
        let days = store.range.upperBound.timeIntervalSince(store.range.lowerBound) / 86400
        #expect(days > 6 && days < 8)
    }

    @Test @MainActor func presetSwitchUpdatesGlobalRangeConsistently() {
        let store = UsageStore(settings: AppSettings())
        store.applyPreset(.last30d)
        let monthDays = store.range.upperBound.timeIntervalSince(store.range.lowerBound) / 86400
        #expect(monthDays > 27 && monthDays < 32)
        store.applyPreset(.last365d)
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

    @Test @MainActor func injectedSettingsDoNotWriteUserSettingsFile() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("settings-\(UUID()).json")
        let before = try JSONEncoder().encode(AppSettings())
        try before.write(to: url)
        defer {
            do {
                try FileManager.default.removeItem(at: url)
            } catch {
                Issue.record("Falha ao remover preferencias temporarias: \(error)")
            }
        }
        let store = UsageStore(settings: AppSettings(), installedTools: [.codex, .piCLI])
        store.settingsDestination = url
        store.setToolEnabled(.codex, enabled: false)
        store.setToolEnabled(.piCLI, enabled: true)
        store.saveSettings()
        #expect(store.settings.disabledTools.contains(ToolID.codex.rawValue))
        #expect(store.settings.enabledTools.contains(ToolID.piCLI.rawValue))
        let after = try Data(contentsOf: url)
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
    @Test @MainActor func panelEditsSurviveBootstrap() async throws {
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        let id = try #require(store.panels.first?.id)
        store.editPanel(id, keyPath: \.title, value: "Meu painel")
        store.editPanel(id, keyPath: \.kind, value: .bar)
        store.editPanel(id, keyPath: \.logScale, value: true)
        store.editPanel(id, keyPath: \.isCollapsed, value: true)
        store.editPanel(id, keyPath: \.scalePreset, value: .custom)
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let end = start.addingTimeInterval(3600)
        store.editPanel(id, keyPath: \.scaleFrom, value: start)
        store.editPanel(id, keyPath: \.scaleTo, value: end)
        store.editPanel(id, keyPath: \.usesCustomScale, value: true)
        let expected = store.panels
        let now = Date()
        let snapshot = UsageSnapshot(savedAt: now, stamps: [:], events: [], statuses: [],
                                     cursorSavedAt: now, fileRanges: [:])
        store.refreshIO.loadCache = { snapshot }
        store.refreshIO.stamps = { _ in .empty }
        store.refreshIO.size = { 0 }
        store.refreshIO.save = { _ in Issue.record("Bootstrap com cache fresco nao deve gravar") }
        store.refreshIO.load = { tool, _, _, _, _ in
            Issue.record("Bootstrap com cache fresco nao deve carregar fontes")
            return UsageLoadResult(events: [], status: ToolStatus(tool: tool, available: false, eventCount: 0),
                                   fileRanges: [:])
        }
        await store.bootstrap()
        #expect(store.userChangedPanels)
        #expect(store.panels == expected)
        #expect(store.lastError == nil)
        #expect(store.loadedFromCache)
    }

    @Test @MainActor func painelRetiradoNaoVoltaNaSessaoSeguinte() async throws {
        let settings = AppSettings()
        let first = UsageStore(settings: settings, installedTools: [])
        let victim = try #require(first.panels.last)
        first.closePanel(victim.id)
        let survivor = try #require(first.panels.first)
        first.editPanel(survivor.id, keyPath: \.title, value: "Painel que ficou")
        let expectedPanels = first.panels
        let expectedClosed = first.closedPanels
        first.flushPanelLayout()

        let second = UsageStore(settings: first.settings, installedTools: [])
        #expect(second.panels == expectedPanels)
        #expect(second.closedPanels == expectedClosed)
        second.refreshIO.loadCache = { nil }
        second.refreshIO.stamps = { _ in .empty }
        second.refreshIO.size = { 0 }
        second.refreshIO.save = { _ in }
        second.refreshIO.load = { tool, _, _, _, _ in
            UsageLoadResult(events: [], status: ToolStatus(tool: tool, available: false, eventCount: 0))
        }
        await second.bootstrap()
        #expect(second.panels == expectedPanels)
        #expect(second.closedPanels == expectedClosed)
        #expect(!second.panels.contains { $0.id == victim.id })
    }

    @Test @MainActor func semLayoutPersonalizadoSemeiaLayoutPadrao() {
        let settings = AppSettings()
        let store = UsageStore(settings: settings, installedTools: [])
        #expect(settings.panelLayout == nil)
        #expect(store.panels.count == ChartKind.allCases.count)
        let next = UsageStore(settings: settings, installedTools: [])
        #expect(next.panels.count == ChartKind.allCases.count)
    }

    @Test @MainActor func undoTambemGravaLayoutParaAProximaSessao() throws {
        let settings = AppSettings()
        let store = UsageStore(settings: settings, installedTools: [])
        let victim = try #require(store.panels.last)
        store.closePanel(victim.id)
        store.undo()
        store.flushPanelLayout()
        let next = UsageStore(settings: store.settings, installedTools: [])
        #expect(next.panels.count == ChartKind.allCases.count)
        #expect(next.closedPanels.isEmpty)
        #expect(next.panels.contains { $0.id == victim.id })
    }

    @Test @MainActor func ferramentaNovaEntraNosPaineisRestaurados() {
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        let firstID = store.panels[0].id
        store.editPanel(firstID, keyPath: \.title, value: "Principal")
        store.setToolsOnAllPanels([.claude])
        store.flushPanelLayout()
        var nextSettings = store.settings
        nextSettings.panelLayout?.knownAvailableTools = [.claude]
        nextSettings.enabledTools = ["codex"]

        let next = UsageStore(settings: nextSettings, installedTools: [])
        #expect(next.panels.allSatisfy { !$0.tools.contains(.codex) })
        next.statuses = [ToolStatus(tool: .codex, available: true, eventCount: 3)]
        next.seedPanelsIfNeeded()
        #expect(next.panels.allSatisfy { $0.tools.contains(.codex) })
        #expect(next.panels.first { $0.id == firstID }?.title == "Principal")
    }

    @Test @MainActor func globalEditCaptureDoesNotPreventPanelSeeding() {
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        let originalIDs = store.panels.map(\.id)
        store.captureBeforeEdit()
        store.applyPreset(.last30d)
        #expect(!store.userChangedPanels)
        store.seedPanelsIfNeeded()
        #expect(store.panels.map(\.id) != originalIDs)
        #expect(store.preset == .last30d)
    }

    @Test @MainActor func panelTitleUndoGroupsEditsAndIgnoresUnchangedValues() throws {
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        let panel = try #require(store.panels.first)
        store.editPanel(panel.id, keyPath: \.title, value: panel.title)
        #expect(!store.userChangedPanels)
        #expect(!store.canUndo)
        store.editPanel(panel.id, keyPath: \.title, value: "Meu")
        store.editPanel(panel.id, keyPath: \.title, value: "Meu painel", captureUndo: false)
        #expect(store.undoStack.count == 1)
        store.undo()
        #expect(store.panels.first == panel)
    }

    @Test @MainActor func activatingRelativePanelPeriodUsesCurrentDate() throws {
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        let stale = Date(timeIntervalSince1970: 1_700_000_000)
        let now = stale.addingTimeInterval(86400 * 100)
        for preset in PeriodPreset.allCases where preset != .custom {
            let panel = ChartPanel(title: "Periodo", kind: .line, tools: [], colorMode: .brand,
                                   scalePreset: preset, scaleFrom: stale, scaleTo: stale)
            store.panels = [panel]
            store.editPanel(panel.id, keyPath: \.usesCustomScale, value: true, now: now)
            let edited = try #require(store.panels.first)
            #expect(edited.scaleTo == now)
            #expect(edited.scaleFrom == Aggregation.range(preset: preset, from: now, to: now, now: now).lowerBound)
            #expect(store.resolvedRange(panel: edited) == edited.scaleFrom...now)
            store.undo()
            #expect(store.panels == [panel])
        }
    }

    @Test @MainActor func panelPresetAndRefreshSlideOnlyActiveRelativeDates() throws {
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        let stale = Date(timeIntervalSince1970: 1_700_000_000)
        let now = stale.addingTimeInterval(86400 * 100)
        let relative = ChartPanel(title: "Relativo", kind: .line, tools: [], colorMode: .brand,
                                  usesCustomScale: true, scaleFrom: stale, scaleTo: stale)
        let custom = ChartPanel(title: "Custom", kind: .line, tools: [], colorMode: .brand,
                                scalePreset: .custom, scaleFrom: stale, scaleTo: stale.addingTimeInterval(3600))
        let inactive = ChartPanel(title: "Global", kind: .line, tools: [], colorMode: .brand,
                                  scaleFrom: stale, scaleTo: stale)
        store.panels = [relative, custom, inactive]
        store.editPanel(relative.id, keyPath: \.scalePreset, value: .last30d, now: now)
        #expect(store.panels[0].scaleTo == now)
        #expect(store.panels[0].scaleFrom == Aggregation.range(
            preset: .last30d, from: now, to: now, now: now
        ).lowerBound)
        store.editPanel(custom.id, keyPath: \.usesCustomScale, value: true, now: now)
        #expect(store.panels[1].scaleFrom == custom.scaleFrom)
        #expect(store.panels[1].scaleTo == custom.scaleTo)
        let later = now.addingTimeInterval(3600)
        store.slideCustomScalePanels(now: later)
        #expect(store.panels[0].scaleTo == later)
        #expect(store.panels[1].scaleFrom == custom.scaleFrom)
        #expect(store.panels[1].scaleTo == custom.scaleTo)
        #expect(store.panels[2] == inactive)
        store.editPanel(custom.id, keyPath: \.usesCustomScale, value: false, now: later)
        #expect(store.panels[1] == custom)
        store.editPanel(relative.id, keyPath: \.scalePreset, value: .custom, now: later)
        let fixed = try #require(store.panels.first)
        store.slideCustomScalePanels(now: later.addingTimeInterval(3600))
        #expect(store.panels.first == fixed)
    }

    @Test @MainActor func enablingToolPutsItBackOnEveryPanel() {
        let store = UsageStore(settings: AppSettings())
        store.panels = ChartPanel.defaultLayout(available: [.codex])
        store.setToolsOnAllPanels([.codex])
        store.events = [TokenEvent(date: Date(timeIntervalSince1970: 1), tool: .claude, input: 1, output: 0, total: 1)]
        store.setToolEnabled(.claude, enabled: true)
        #expect(store.panels.allSatisfy { $0.tools.contains(.claude) })
    }
    @Test @MainActor func collectivePanelEditsPreventBootstrapReplacement() throws {
        for operation in 0..<4 {
            let store = UsageStore(settings: AppSettings(), installedTools: [])
            let first = try #require(store.panels.first)
            switch operation {
            case 0: store.setToolsOnAllPanels([.claude])
            case 1: store.setPanelsCollapsed(true)
            case 2: store.setPanelCollapsed(first.id, collapsed: true)
            default: store.replacePanels([first])
            }
            let expected = store.panels
            store.seedPanelsIfNeeded()
            #expect(store.userChangedPanels)
            #expect(store.panels == expected)
        }
    }

}
