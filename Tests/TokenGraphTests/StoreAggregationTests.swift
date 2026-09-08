import Foundation
import Testing
@testable import TokenGraphCore

extension StoreIntegrityTests {
    @Test @MainActor func periodoProprioESelecaoCompartilhada() {
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        let now = store.range.upperBound
        let old = store.range.lowerBound.addingTimeInterval(-86400)
        store.events = [
            TokenEvent(date: old, tool: .codex, model: "modelo", input: 10, output: 0, total: 10),
            TokenEvent(
                date: old.addingTimeInterval(3600), tool: .codex, model: "modelo", input: 20, output: 0, total: 20)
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
            TokenEvent(
                date: start.addingTimeInterval(-60), tool: .codex, model: "modelo", input: 999, output: 0, total: 999),
            TokenEvent(
                date: start.addingTimeInterval(60), tool: .codex, model: "modelo", input: 10, output: 0, total: 10),
            TokenEvent(date: range.upperBound, tool: .codex, model: "modelo", input: 20, output: 0, total: 20)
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
            TokenEvent(
                date: start.addingTimeInterval(-1), tool: .codex, model: "modelo", input: 999, output: 0, total: 999),
            TokenEvent(date: start, tool: .codex, model: "modelo", input: 7, output: 0, total: 7)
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
            TokenEvent(date: now, tool: .codex, model: "zero", input: 0, output: 0, total: 0)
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
