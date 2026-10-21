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

    /// Barras e blocos por modelo recortados do levantamento completo: iguais ao
    /// passe direto pelos eventos para qualquer limite e fixado abaixo do corte.
    @Test @MainActor func barrasEBlocosPorModeloRecortadosIguaisAoPasseDireto() {
        let store = UsageStore(settings: AppSettings())
        let start = store.range.lowerBound.addingTimeInterval(3600)
        store.events = (0..<60).map { indice in
            TokenEvent(
                date: start.addingTimeInterval(Double(indice) * 9_000), tool: indice % 3 == 0 ? .codex : .claude,
                model: indice % 7 == 0 ? "" : "modelo-\(indice % 9)", input: indice + 1, output: 1, total: indice + 2)
        }
        let range = store.range
        let tools: Set<ToolID> = [.codex, .claude]
        for (limite, fixados) in [(3, Set<String>()), (5, ["modelo-0"]), (1, ["modelo-1", "modelo-8"]), (0, [])] {
            let direto = Aggregation.modelBars(
                events: store.modelEvents, range: range, tools: tools, limit: limite, pinned: fixados,
                periodTotal: store.totals(range: range, tools: tools).total)
            #expect(store.modelBars(range: range, tools: tools, limit: limite, pinned: fixados) == direto)
            for intervalo in [SampleInterval.hours4, .days1] {
                let blocos = Aggregation.modelBuckets(
                    events: store.modelEvents, range: range, tools: tools,
                    topModels: Set(direto.map(\.name)), interval: intervalo)
                #expect(store.modelBuckets(
                    range: range, tools: tools, limit: limite, pinned: fixados, interval: intervalo) == blocos)
            }
        }
    }

    /// Series dos graficos com hover (lider, acumulado, empilhado com "Outros"):
    /// mesmo resultado da conta antiga feita no body e servidas do cache na repeticao.
    @Test @MainActor func seriesDoHoverSaoMemoizadasEIguaisAContaDireta() {
        let store = UsageStore(settings: AppSettings())
        let start = store.range.lowerBound.addingTimeInterval(3600)
        store.events = (0..<6).flatMap { dia in
            let data = start.addingTimeInterval(Double(dia) * 86_400)
            return [
                TokenEvent(date: data, tool: .codex, model: "gpt-5", input: 10 + dia, output: 1, total: 11 + dia),
                TokenEvent(date: data, tool: .claude, model: "sonnet", input: 20, output: 2, total: 22),
                TokenEvent(date: data, tool: .claude, model: "haiku", input: 3, output: 0, total: 3)
            ]
        }
        let range = store.range
        let tools: Set<ToolID> = [.codex, .claude]
        let leaders = store.leaderModelBuckets(range: range, tools: tools, interval: .days1)
        let todos = store.allModelBuckets(range: range, tools: tools, interval: .days1)
        #expect(leaders == Aggregation.leaderPerBucket(todos))
        #expect(leaders.count == 6 && leaders.allSatisfy { $0.model == "sonnet" })
        let cumulative = store.cumulativeModelBuckets(range: range, tools: tools, limit: 1, interval: .days1)
        #expect(cumulative == Aggregation.cumulativeByModel(
            store.denseModelBuckets(range: range, tools: tools, limit: 1, interval: .days1)))
        let stacked = store.stackedModelPoints(range: range, tools: tools, limit: 1, interval: .days1)
        let outros = stacked.filter { $0.model == "Outros" }
        // Top 1 e o sonnet (22/dia); o resto do dia (codex + haiku) vira "Outros".
        #expect(outros.map(\.tokens) == (0..<6).map { 14 + $0 })
        #expect(outros.map(\.date) == outros.map(\.date).sorted())
        let chaves = store.memo.count
        _ = store.leaderModelBuckets(range: range, tools: tools, interval: .days1)
        _ = store.cumulativeModelBuckets(range: range, tools: tools, limit: 1, interval: .days1)
        _ = store.stackedModelPoints(range: range, tools: tools, limit: 1, interval: .days1)
        #expect(store.memo.count == chaves)
    }
}
