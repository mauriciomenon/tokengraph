import Foundation
import Testing
@testable import TokenGraphCore

struct StoreIntegrityTests {
    @Test @MainActor func instalacaoRealNaoSeConfundeComHistoricoENaoApagaConsumo() async {
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        store.events = [TokenEvent(date: store.range.lowerBound, tool: .claude, input: 100, output: 0, total: 100)]
        let detections = [
            ToolDetection(tool: .agy, dataPaths: [], programPaths: ["/fixture/bin/agy"]),
            ToolDetection(tool: .claude, dataPaths: ["/fixture/.claude"], programPaths: []),
        ]
        await store.refreshToolDetection { detections }
        #expect(store.toolGroups(range: store.range).installed == [.agy])
        #expect(store.toolGroups(range: store.range).other.contains(.claude))
        #expect(store.isToolInstalled(.agy))
        #expect(!store.isToolInstalled(.claude))
        #expect(store.isToolEnabled(.claude))
        #expect(!store.isToolEnabled(.agy))
        #expect(store.periodTotals.total == 100)
        store.setToolEnabled(.agy, enabled: true)
        #expect(store.isToolEnabled(.agy))
        await store.refreshToolDetection { [] }
        #expect(store.toolGroups(range: store.range).installed.isEmpty)
        #expect(!store.isToolEnabled(.agy))
        #expect(store.isToolEnabled(.claude))
        #expect(store.periodTotals.total == 100)
    }

    @Test func zeradosPadraoEMigracaoPreservamEscolhaExplicita() throws {
        let decoder = JSONDecoder()
        #expect(AppSettings().hideZeroTools)
        #expect(try decoder.decode(AppSettings.self, from: Data("{}".utf8)).hideZeroTools)
        let oldSettings = Data("{\"hideZeroTools\":false,\"showNotInstalled\":true}".utf8)
        let restored = try decoder.decode(AppSettings.self, from: oldSettings)
        #expect(!restored.hideZeroTools)
        let encodedSettings = try JSONEncoder().encode(restored)
        let settingsObject = try #require(JSONSerialization.jsonObject(with: encodedSettings) as? [String: Any])
        #expect(settingsObject["showNotInstalled"] == nil)
        var panel = ChartPanel(title: "Linha", kind: .line, tools: [.codex], colorMode: .brand)
        #expect(panel.hideZeroTools)
        for explicit in [false, true] {
            panel.hideZeroTools = explicit
            let encoded = try JSONEncoder().encode(panel)
            #expect(try decoder.decode(ChartPanel.self, from: encoded).hideZeroTools == explicit)
            var legacy = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
            legacy.removeValue(forKey: "hideZeroTools")
            #expect(try decoder.decode(ChartPanel.self, from: JSONSerialization.data(withJSONObject: legacy)).hideZeroTools)
        }
    }

    @Test @MainActor func padroesAplicamAoIniciarEAdicionarSemAlterarPaineisExistentes() throws {
        let settings = AppSettings(defaultColorMode: .fire, defaultBestFit: true, defaultChartKind: .models, hideZeroTools: false)
        let store = UsageStore(settings: settings, installedTools: [.codex])
        #expect(store.panels.map(\.kind) == ChartKind.allCases)
        #expect(store.panels.allSatisfy { $0.colorMode == .fire && $0.bestFit && !$0.hideZeroTools })
        store.setToolsOnAllPanels([])
        let existing = store.panels
        store.settings.defaultColorMode = .ice
        store.settings.defaultBestFit = false
        store.settings.hideZeroTools = true
        #expect(store.panels == existing)
        store.addPanel()
        let added = try #require(store.panels.last)
        #expect(added.kind == .models)
        #expect(added.tools.isEmpty)
        #expect(added.colorMode == .ice && !added.bestFit && added.hideZeroTools)
        #expect(Array(store.panels.dropLast()) == existing)
        store.undo()
        #expect(store.panels == existing)
        store.addPanel(kind: .bar)
        #expect(store.panels.last?.kind == .bar)
    }

    @Test @MainActor func gruposOrdenamInventarioDoPeriodoSemConfundirAvisoComInstalacao() {
        let store = UsageStore(settings: AppSettings(), installedTools: [.codex, .claude, .cursor])
        let now = store.range.upperBound
        let old = store.range.lowerBound.addingTimeInterval(-86400)
        store.events = [
            TokenEvent(date: now, tool: .claude, input: 20, output: 0, total: 20),
            TokenEvent(date: now, tool: .codex, input: 10, output: 0, total: 10),
            TokenEvent(date: old, tool: .codex, input: 100, output: 0, total: 100),
        ]
        let unavailable = ToolStatus(tool: .aider, available: false, eventCount: 0, warning: "Sem dados", detail: "Fonte ausente")
        store.statuses = [unavailable, ToolStatus(tool: .cursor, available: true, eventCount: 0)]
        #expect(store.warningStatuses == [unavailable])
        #expect(store.warningStatuses.first?.warning == "Sem dados")
        #expect(store.warningStatuses.first?.detail == "Fonte ausente")
        #expect(store.toolGroups(range: store.range).installed == [.claude, .codex, .cursor])
        #expect(store.toolGroups(range: old...now).installed == [.codex, .claude, .cursor])
        store.settings.disabledTools = ["claude"]
        #expect(store.toolGroups(range: store.range).installed == [.claude, .codex, .cursor])
        store.settings.toolSort = .custom
        store.settings.customToolOrder = ["cursor", "codex", "claude", "aider"]
        let groups = store.toolGroups(range: store.range)
        #expect(groups.installed == [.cursor, .codex, .claude])
        #expect(groups.other.first == .aider)
        #expect(Set(groups.installed).isDisjoint(with: groups.other))
        #expect(Set(groups.installed + groups.other) == Set(ToolID.allCases))
        store.settings.toolSort = .alphabetical
        #expect(store.toolGroups(range: store.range).installed == [.claude, .codex, .cursor])
        store.events = []
        store.statuses = []
        #expect(store.toolGroups(range: store.range).installed == [.claude, .codex, .cursor])
    }

    @Test @MainActor func fecharReabrirRemoverPreservaConfiguracaoEUndo() throws {
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        var panel = try #require(store.panels.first)
        panel.title = "Painel personalizado"
        panel.logScale = true
        panel.isCollapsed = true
        store.panels = [panel]
        store.closePanel(panel.id)
        #expect(store.panels.isEmpty)
        #expect(store.closedPanels == [panel])
        store.reopenPanel(panel.id)
        #expect(store.panels == [panel])
        #expect(store.closedPanels.isEmpty)
        store.undo()
        #expect(store.closedPanels == [panel])
        store.removePanel(panel.id)
        #expect(store.closedPanels.isEmpty)
        store.undo()
        #expect(store.closedPanels == [panel])
        store.undo()
        #expect(store.panels == [panel])
        #expect(store.closedPanels.isEmpty)
        store.removePanel(panel.id)
        #expect(store.panels.isEmpty)
        #expect(store.closedPanels.isEmpty)
        store.undo()
        #expect(store.panels == [panel])
    }

    @Test @MainActor func reabrirPreservaFiltrosAtuaisEUndo() {
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        store.panels[0].tools = [.codex]
        let original = store.panels[0]
        store.closePanel(original.id)
        for tools: Set<ToolID> in [[.claude], []] {
            store.setToolsOnAllPanels(tools)
            let existing = store.panels
            store.reopenPanel(original.id)
            var expected = original
            expected.tools = tools
            #expect(store.panels == existing + [expected])
            #expect(store.sharedTools == tools)
            store.undo()
            #expect(store.panels == existing)
            #expect(store.closedPanels == [original])
        }
    }

    @Test @MainActor func reabrirSemPaineisMantemFerramentasSalvas() {
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        store.panels[0].tools = [.codex]
        let original = store.panels[0]
        store.panels = [original]
        store.closePanel(original.id)
        store.reopenPanel(original.id)
        #expect(store.panels == [original])
        #expect(store.sharedTools == [.codex])
        store.undo()
        #expect(store.panels.isEmpty)
        #expect(store.closedPanels == [original])
    }

    @Test @MainActor func reabrirAtualizaPeriodoRelativoVencidoEUndo() throws {
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        let today = Date()
        let oldEnd = today.addingTimeInterval(-3 * 86400)
        var panel = store.panels[0]
        panel.tools = [.codex]
        panel.usesCustomScale = true
        panel.scalePreset = .week
        panel.scaleTo = oldEnd
        panel.scaleFrom = Aggregation.range(preset: .week, from: oldEnd, to: oldEnd, now: oldEnd).lowerBound
        store.panels = [panel]
        store.events = [TokenEvent(date: today, tool: .codex, input: 12, output: 3, total: 15)]
        #expect(store.totals(range: store.resolvedRange(panel: panel), tools: [.codex]).total == 0)
        store.closePanel(panel.id)
        let beforeReopen = Date()
        store.reopenPanel(panel.id)
        let reopened = try #require(store.panels.first)
        #expect(reopened.scaleTo >= beforeReopen)
        #expect(reopened.scaleTo <= Date())
        #expect(reopened.scaleFrom == Aggregation.range(
            preset: .week, from: reopened.scaleTo, to: reopened.scaleTo, now: reopened.scaleTo
        ).lowerBound)
        #expect(store.totals(range: store.resolvedRange(panel: reopened), tools: [.codex]).total == 15)
        var expected = panel
        expected.scaleFrom = reopened.scaleFrom
        expected.scaleTo = reopened.scaleTo
        #expect(reopened == expected)
        store.undo()
        #expect(store.panels.isEmpty)
        #expect(store.closedPanels == [panel])
    }

    @Test @MainActor func reabrirPreservaDatasCustomEDatasSemEscalaPropria() {
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        let oldEnd = Date().addingTimeInterval(-3 * 86400)
        var panel = store.panels[0]
        panel.scaleFrom = oldEnd.addingTimeInterval(-86400)
        panel.scaleTo = oldEnd
        for usesCustomScale in [true, false] {
            panel.usesCustomScale = usesCustomScale
            panel.scalePreset = usesCustomScale ? .custom : .week
            store.panels = [panel]
            store.closedPanels = []
            store.closePanel(panel.id)
            store.reopenPanel(panel.id)
            #expect(store.panels == [panel])
            store.undo()
            #expect(store.panels.isEmpty)
            #expect(store.closedPanels == [panel])
        }
    }

    @Test @MainActor func recolherTodosEIndividualComUndo() throws {
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        let id = try #require(store.panels.first?.id)
        store.setPanelsCollapsed(true)
        #expect(store.panels.allSatisfy { $0.isCollapsed })
        store.setPanelCollapsed(id, collapsed: false)
        #expect(store.panels.first?.isCollapsed == false)
        store.undo()
        #expect(store.panels.allSatisfy { $0.isCollapsed })
        store.undo()
        #expect(store.panels.allSatisfy { !$0.isCollapsed })
    }

    @Test func modelosCodableRetrocompativeis() throws {
        var panel = ChartPanel.defaultLayout(available: [.codex])[0]
        panel.isCollapsed = true
        let encoder = JSONEncoder()
        let decoder = JSONDecoder()
        let encoded = try encoder.encode(panel)
        #expect(try decoder.decode(ChartPanel.self, from: encoded) == panel)
        var legacy = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        legacy.removeValue(forKey: "isCollapsed")
        #expect(try decoder.decode(ChartPanel.self, from: JSONSerialization.data(withJSONObject: legacy)).isCollapsed == false)
        let status = ToolStatus(tool: .cursor, available: true, eventCount: 3, detail: "Linhas sem tokens")
        #expect(try decoder.decode(ToolStatus.self, from: encoder.encode(status)) == status)
        var oldStatus = try #require(JSONSerialization.jsonObject(with: encoder.encode(status)) as? [String: Any])
        oldStatus.removeValue(forKey: "detail")
        let restored = try decoder.decode(ToolStatus.self, from: JSONSerialization.data(withJSONObject: oldStatus))
        #expect(restored.detail == nil)
        #expect(restored.warning == nil)
    }

    @Test @MainActor func periodoProprioESelecaoCompartilhada() {
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        let now = store.range.upperBound
        let old = store.range.lowerBound.addingTimeInterval(-86400)
        store.events = [
            TokenEvent(date: old, tool: .codex, model: "modelo", input: 10, output: 0, total: 10),
            TokenEvent(date: old.addingTimeInterval(3600), tool: .codex, model: "modelo", input: 20, output: 0, total: 20),
        ]
        store.panels[0].tools = [.codex]
        var panel = store.panels[1]
        panel.tools = [.claude]
        panel.usesCustomScale = true
        panel.scalePreset = .custom
        panel.scaleFrom = old.addingTimeInterval(-3600)
        panel.scaleTo = now
        panel.bestFit = true
        let range = store.resolvedRange(panel: panel)
        #expect(range.lowerBound == old)
        #expect(!store.isToolEnabled(.codex))
        #expect(store.isToolEnabled(.codex, range: range))
        #expect(store.plottedTools(in: panel, range: range) == [.codex])
        #expect(store.totals(range: range, tools: [.codex]).total == 30)
        store.setToolEnabled(.codex, enabled: false)
        #expect(store.activeEvents.isEmpty)
        #expect(store.plottedTools(in: panel, range: range).isEmpty)
        store.undo()
        #expect(store.totals(range: range, tools: [.codex]).total == 30)
        store.panels[0].tools = []
        #expect(store.plottedTools(in: panel, range: range).isEmpty)
        #expect(store.resolvedRange(panel: panel).lowerBound == panel.scaleFrom)
        store.setToolEnabled(.codex, enabled: true)
        #expect(store.settings.enabledTools.contains("codex"))
        store.undo()
        #expect(store.settings.enabledTools.isEmpty)
        #expect(store.sharedTools.isEmpty)
    }

    @Test @MainActor func bucketsParciaisDensosEInvalidacao() {
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        let start = Calendar.current.startOfDay(for: Date()).addingTimeInterval(10.5 * 3600)
        let range = start...start.addingTimeInterval(7200)
        store.events = [
            TokenEvent(date: start.addingTimeInterval(-60), tool: .codex, model: "modelo", input: 999, output: 0, total: 999),
            TokenEvent(date: start.addingTimeInterval(60), tool: .codex, model: "modelo", input: 10, output: 0, total: 10),
            TokenEvent(date: range.upperBound, tool: .codex, model: "modelo", input: 20, output: 0, total: 20),
        ]
        let sparse = store.buckets(range: range, tools: [.codex])
        #expect(sparse.first?.date == start)
        let dense = store.denseBuckets(range: range, tools: [.codex])
        #expect(dense.count == 3)
        #expect(dense.map(\.tokens) == [10, 0, 20])
        #expect(dense.allSatisfy { range.contains($0.date) })
        #expect(store.denseBuckets(range: range, tools: [.codex]) == dense)
        let models = store.denseModelBuckets(range: range, tools: [.codex], limit: 12)
        #expect(models.map(\.tokens) == [10, 0, 20])
        #expect(models.first?.date == start)
        #expect(store.denseModelBuckets(range: range, tools: [.codex], limit: 12) == models)
        let cumulative = Aggregation.denseCumulative(from: sparse, range: range)
        #expect(cumulative.first?.date == start)
        #expect(cumulative.map(\.tokens) == [10, 10, 30])
        store.setToolEnabled(.codex, enabled: false)
        #expect(store.denseBuckets(range: range, tools: [.codex]).allSatisfy { $0.tokens == 0 })
        #expect(store.denseModelBuckets(range: range, tools: [.codex], limit: 12).isEmpty)
        store.undo()
        #expect(store.denseBuckets(range: range, tools: [.codex]) == dense)
        store.events = []
        #expect(store.denseBuckets(range: range, tools: [.codex]).allSatisfy { $0.tokens == 0 })
        #expect(store.denseModelBuckets(range: range, tools: [.codex], limit: 12).isEmpty)
    }

    @Test @MainActor func inventarioAtualizaPorEventosEStatusSemDisco() {
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        #expect(!store.isToolAvailable(.cursor))
        let partial = ToolStatus(tool: .cursor, available: true, eventCount: 0, detail: "Dados parciais")
        store.statuses = [partial]
        #expect(store.isToolAvailable(.cursor))
        #expect(store.warningStatuses == [partial])
        #expect(store.warningStatuses.first?.warning == nil)
        store.statuses = []
        #expect(!store.isToolAvailable(.cursor))
        #expect(store.warningStatuses.isEmpty)
        store.events = [TokenEvent(date: store.range.lowerBound, tool: .codex, input: 1, output: 0, total: 1)]
        #expect(store.isToolAvailable(.codex))
        #expect(store.isToolEnabled(.codex))
        store.events = []
        #expect(!store.isToolAvailable(.codex))
        #expect(!store.isToolEnabled(.codex))
    }

    @Test func bucketDiarioParcialPreservaFiltro() {
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: Date()).addingTimeInterval(10 * 3600)
        let range = start...start.addingTimeInterval(100 * 86400)
        let events = [
            TokenEvent(date: start.addingTimeInterval(-1), tool: .codex, model: "modelo", input: 999, output: 0, total: 999),
            TokenEvent(date: start, tool: .codex, model: "modelo", input: 7, output: 0, total: 7),
        ]
        let buckets = Aggregation.buckets(events: events, range: range, tools: [.codex])
        let dense = Aggregation.denseBuckets(from: buckets, range: range, tools: [.codex])
        #expect(dense.first?.date == start)
        #expect(dense.reduce(0) { $0 + $1.tokens } == 7)
        let points = Aggregation.modelBuckets(events: events, range: range, tools: [.codex], topModels: ["modelo"])
        let models = Aggregation.denseModelPoints(from: points, range: range, models: ["modelo"])
        #expect(models.first?.date == start)
        #expect(models.reduce(0) { $0 + $1.tokens } == 7)
    }

    @Test func corteUmPorCentoSemTruncamentoOuZerados() {
        let now = Date()
        let range = now...now
        let events = [
            TokenEvent(date: now, tool: .codex, model: "maior", input: 99, output: 0, total: 99),
            TokenEvent(date: now, tool: .codex, model: "menor", input: 1, output: 0, total: 1),
            TokenEvent(date: now, tool: .codex, model: "zero", input: 0, output: 0, total: 0),
        ]
        #expect(Aggregation.modelBars(events: events, range: range, tools: [.codex]).count == 2)
        let extra = TokenEvent(date: now, tool: .codex, model: "maior", input: 1, output: 0, total: 1)
        #expect(Aggregation.modelBars(events: events + [extra], range: range, tools: [.codex]).map(\.name) == ["maior"])
        #expect(Aggregation.modelBars(events: [events[2]], range: range, tools: [.codex]).isEmpty)
    }

    @Test func bucketsDiariosMantemPrimeiroPontoDentroDoPeriodo() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let start = try #require(calendar.date(from: DateComponents(year: 2026, month: 1, day: 2, hour: 10)))
        let end = start.addingTimeInterval(100 * 86400)
        let events = [
            TokenEvent(date: start.addingTimeInterval(60), tool: .codex, input: 10, output: 0, total: 10),
            TokenEvent(date: start.addingTimeInterval(86400), tool: .codex, input: 20, output: 0, total: 20)
        ]
        let points = Aggregation.buckets(events: events, range: start...end, tools: [.codex], calendar: calendar)
        #expect(points.first?.date == start)
        #expect(points.last?.date == calendar.startOfDay(for: events[1].date))
        let dense = Aggregation.denseBuckets(from: points, range: start...end, tools: [.codex], calendar: calendar)
        #expect(dense.allSatisfy { (start...end).contains($0.date) })
        #expect(dense.reduce(0) { $0 + $1.tokens } == 30)
    }

    @Test func eixoPreservaBordaSemRotuloColadoAMeiaNoite() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let start = try #require(calendar.date(from: DateComponents(year: 2026, month: 9, day: 6, hour: 23, minute: 2)))
        for duration in [86400.0, 7 * 86400.0, 120 * 86400.0] {
            let range = start...start.addingTimeInterval(duration)
            let ticks = Aggregation.axisTicks(for: range, calendar: calendar)
            #expect(ticks.first == start)
            #expect(ticks.count <= 13)
            for (previous, next) in zip(ticks, ticks.dropFirst()) {
                #expect(next.timeIntervalSince(previous) >= Aggregation.axisStep(for: range) / 2)
            }
        }
    }

}
