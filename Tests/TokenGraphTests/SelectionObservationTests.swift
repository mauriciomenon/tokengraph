import Foundation
import Observation
import os
import Testing
@testable import TokenGraphCore

struct SelectionObservationTests {
    @Test @MainActor func periodoAmpliadoPreservaSelecaoRestauradaSemReligarConhecidos() {
        let original = UsageStore(settings: AppSettings(), installedTools: [.codex, .claude])
        original.setToolsOnAllPanels([.codex])
        let store = UsageStore(settings: original.settings, installedTools: [.codex, .claude])
        let now = store.range.upperBound
        store.events = [
            TokenEvent(date: now.addingTimeInterval(-3600), tool: .codex, input: 10, output: 0, total: 10),
            TokenEvent(date: now.addingTimeInterval(-15 * 86400), tool: .claude, input: 20, output: 0, total: 20)
        ]
        store.knownAvailableTools = Set(ToolID.allCases)
        store.applyPreset(.last30d)
        #expect(store.sharedTools == [.codex])
        #expect(store.periodInventoryByTool[.claude]?.total == 20)
        #expect(store.settings.panelLayout?.panels.first?.tools == store.sharedTools)
        store.undo()
        #expect(store.sharedTools == [.codex])
        #expect(store.preset == .last7d)
        store.redo()
        #expect(store.sharedTools == [.codex])
        store.setToolEnabled(.claude, enabled: false)
        store.applyPreset(.last365d)
        #expect(!store.isToolEnabled(.claude))
        #expect(store.panels.allSatisfy { store.plottedTools(in: $0, range: store.range) == [.codex] })
    }

    @Test @MainActor func todosOsCachesMantemObservacaoDosEventos() throws {
        let store = UsageStore(settings: AppSettings(), installedTools: [.codex])
        let range = store.range
        let panel = try #require(store.panels.first)
        let readers: [(String, () -> Void)] = [
            ("totals", { _ = store.totals(range: range, tools: [.codex]) }),
            ("byTool", { _ = store.totalsByTool(range: range) }),
            ("inventory", { _ = store.inventoryByTool(range: range) }),
            ("models", { _ = store.modelBars(range: range, tools: [.codex], limit: 12) }),
            ("allModels", { _ = store.allModelStats(range: range, tools: [.codex]) }),
            ("buckets", { _ = store.buckets(range: range, tools: [.codex]) }),
            ("dense", { _ = store.denseBuckets(range: range, tools: [.codex]) }),
            ("cumulative", { _ = store.denseCumulative(range: range, tools: [.codex]) }),
            ("modelBuckets", { _ = store.modelBuckets(range: range, tools: [.codex], limit: 12) }),
            ("denseModels", { _ = store.denseModelBuckets(range: range, tools: [.codex], limit: 12) }),
            ("modelTotal", { _ = store.modelGrandTotal(range: range, tools: [.codex]) }),
            ("modelInventory", { _ = store.inventoryByModel(range: range) }),
            ("heatmap", { _ = store.heatmapCells(range: range, tools: [.codex]) }),
            ("insights", { _ = store.insights(range: range, tools: [.codex]) }),
            ("resolved", { _ = store.resolvedRange(panel: panel) }),
            ("colors", { _ = store.canonicalModelHexes() }),
            ("active", { _ = store.activeEvents })
        ]
        for (name, read) in readers {
            store.settings.disabledTools = ["claude"]
            read()
            let notified = OSAllocatedUnfairLock(initialState: false)
            withObservationTracking { read() } onChange: { notified.withLock { $0 = true } }
            store.events = [TokenEvent(date: range.upperBound, tool: .codex, input: 10, output: 0, total: 10)]
            #expect(notified.withLock { $0 }, "Cache sem dependencia de eventos: \(name)")
            store.events = []
        }
    }

    @Test @MainActor func filtroDeSkillsPreservaAliasMimoESelecaoVazia() async {
        let store = UsageStore(settings: AppSettings(), installedTools: [.mimo])
        let range = store.range
        let date = range.upperBound
        store.skillEventsLoader = { [SkillEvent(skill: "commit", model: "fixture", date: date, tool: "mimocode")] }
        _ = await store.ensureSkillEvents()
        #expect(store.skillStats(range: range, kind: .skillUsage, tools: [.mimo]).first?.calls == 1)
        #expect(store.skillStats(range: range, kind: .skillUsage, tools: []).isEmpty)
        store.setToolEnabled(.mimo, enabled: false)
        #expect(store.skillStats(range: range, kind: .skillUsage, tools: [.mimo]).isEmpty)
    }

    @Test @MainActor func ampliarPeriodoIncluiFerramentaLigadaNoNovoIntervalo() throws {
        let store = UsageStore(settings: AppSettings(), installedTools: [.codex, .claude])
        let now = store.range.upperBound
        store.events = [
            TokenEvent(date: now.addingTimeInterval(-3600), tool: .codex, input: 10, output: 0, total: 10),
            TokenEvent(date: now.addingTimeInterval(-15 * 86400), tool: .claude, input: 20, output: 0, total: 20)
        ]
        store.seedPanelsIfNeeded()
        #expect(store.sharedTools == [.codex])
        store.applyPreset(.last30d)
        let panel = try #require(store.panels.first)
        let range = store.resolvedRange(panel: panel)
        #expect(store.isToolEnabled(.claude))
        #expect(store.plottedTools(in: panel, range: range).contains(.claude))
        #expect(store.totals(range: range, tools: store.plottedTools(in: panel, range: range)).total == 30)
    }

    @Test @MainActor func voltarAoPersonalizadoRestauraDatasEscolhidas() {
        let store = UsageStore(settings: AppSettings())
        let from = Date(timeIntervalSince1970: 1_700_000_000)
        let end = from.addingTimeInterval(3600)
        store.applyPreset(.custom)
        store.setCustomPeriodFrom(from)
        store.setCustomPeriodTo(end)
        store.applyPreset(.last24h)
        store.applyPreset(.custom)
        #expect(store.range == from...end)
        #expect(store.settings.customPeriodFrom == from)
        #expect(store.settings.customPeriodTo == end)
    }

    @Test @MainActor func modeloDesligadoNotificaGraficoComCacheQuente() {
        let store = UsageStore(settings: AppSettings(), installedTools: [.codex])
        let range = store.range
        store.events = [
            TokenEvent(date: range.upperBound, tool: .codex, model: "fixture", input: 10, output: 0, total: 10)
        ]
        _ = store.modelBars(range: range, tools: [.codex], limit: 12)
        let notified = OSAllocatedUnfairLock(initialState: false)
        withObservationTracking {
            #expect(store.modelBars(range: range, tools: [.codex], limit: 12).count == 1)
        } onChange: {
            notified.withLock { $0 = true }
        }
        store.setModelEnabled("fixture", enabled: false)
        #expect(notified.withLock { $0 }, "O grafico deve receber a mudanca mesmo com o cache preenchido")
        #expect(store.modelBars(range: range, tools: [.codex], limit: 12).isEmpty)
    }

    @Test @MainActor func eventosNovosNotificamTotaisComCacheQuente() {
        let store = UsageStore(settings: AppSettings(), installedTools: [.codex])
        let range = store.range
        _ = store.totals(range: range, tools: [.codex])
        let notified = OSAllocatedUnfairLock(initialState: false)
        withObservationTracking {
            #expect(store.totals(range: range, tools: [.codex]).total == 0)
        } onChange: {
            notified.withLock { $0 = true }
        }
        store.events = [TokenEvent(date: range.upperBound, tool: .codex, input: 10, output: 0, total: 10)]
        #expect(notified.withLock { $0 })
        #expect(store.totals(range: range, tools: [.codex]).total == 10)
    }

    @Test @MainActor func skillsRespeitamFerramentasEModelosDesligados() async {
        let store = UsageStore(settings: AppSettings(), installedTools: [.codex, .claude])
        let range = store.range
        let date = range.upperBound
        store.skillEventsLoader = {
            [SkillEvent(skill: "a", model: "fixture-a", date: date, tool: "codex"),
             SkillEvent(skill: "b", model: "fixture-b", date: date, tool: "claude")]
        }
        _ = await store.ensureSkillEvents()
        for kind in [ChartKind.skillUsage, .skillByTool, .skillByModel] {
            #expect(store.skillStats(range: range, kind: kind).reduce(0) { $0 + $1.calls } == 2)
        }
        store.setToolEnabled(.codex, enabled: false)
        for kind in [ChartKind.skillUsage, .skillByTool, .skillByModel] {
            #expect(store.skillStats(range: range, kind: kind).reduce(0) { $0 + $1.calls } == 1)
        }
        store.setModelEnabled("fixture-b", enabled: false)
        for kind in [ChartKind.skillUsage, .skillByTool, .skillByModel] {
            #expect(store.skillStats(range: range, kind: kind).isEmpty)
        }
    }
}
