import Foundation
import Testing
@testable import TokenGraphCore

struct SelectionContractTests {
    @Test @MainActor func limiteZeroNaoExibeModeloNaoFixado() {
        let store = UsageStore(settings: AppSettings(), installedTools: [.codex])
        let range = store.range
        store.events = [TokenEvent(date: range.upperBound, tool: .codex, model: "fixture",
                                   input: 10, output: 0, total: 10)]
        #expect(store.modelBars(range: range, tools: [.codex], limit: 0).isEmpty)
        #expect(store.modelBars(range: range, tools: [.codex], limit: 0, pinned: ["fixture"]).count == 1)
    }

    @Test @MainActor func zeradosChegamAListaDesenhadaQuandoSolicitados() throws {
        let store = UsageStore(settings: AppSettings(), installedTools: [.codex, .claude])
        store.events = [TokenEvent(date: store.range.upperBound, tool: .codex,
                                   input: 10, output: 0, total: 10)]
        store.setToolEnabled(.claude, enabled: true)
        store.setToolsOnAllPanels([.codex, .claude])
        var panel = try #require(store.panels.first)
        panel.hideZeroTools = false
        #expect(Set(store.visibleTools(range: store.range, panel: panel, limit: 12)) == [.codex, .claude])
        panel.hideZeroTools = true
        #expect(store.visibleTools(range: store.range, panel: panel, limit: 12) == [.codex])
        panel.hideZeroTools = false
        panel.pinnedTools = [.claude]
        #expect(Set(store.visibleTools(range: store.range, panel: panel, limit: 1)) == [.codex, .claude])
        store.setToolEnabled(.claude, enabled: false)
        #expect(store.visibleTools(range: store.range, panel: panel, limit: 12) == [.codex])
    }

    @Test @MainActor func skillsNaoHerdamPeriodoOcultoAoTrocarTipo() throws {
        let store = UsageStore(settings: AppSettings(), installedTools: [.codex])
        // Nao existem dois paineis do mesmo tipo: so este fica, para poder assumir cada tipo de skills.
        for outro in store.panels.dropFirst() { store.removePanel(outro.id) }
        let original = try #require(store.panels.first)
        store.editPanel(original.id, keyPath: \.usesCustomScale, value: true)
        store.editPanel(original.id, keyPath: \.scalePreset, value: .custom)
        let end = store.range.lowerBound.addingTimeInterval(-86400)
        store.editPanel(original.id, keyPath: \.scaleFrom, value: end.addingTimeInterval(-3600))
        store.editPanel(original.id, keyPath: \.scaleTo, value: end)
        let customPanel = try #require(store.panels.first)
        let customRange = store.resolvedRange(panel: customPanel)
        for kind in [ChartKind.skillUsage, .skillByTool, .skillByModel] {
            store.editPanel(original.id, keyPath: \.kind, value: kind)
            let panel = try #require(store.panels.first)
            #expect(store.resolvedRange(panel: panel) == store.range)
        }
        store.editPanel(original.id, keyPath: \.kind, value: original.kind)
        let restored = try #require(store.panels.first)
        #expect(restored.usesCustomScale)
        #expect(restored.scaleTo == end)
        #expect(store.resolvedRange(panel: restored) == customRange)
    }

    @Test @MainActor func hojeProprioReancoraMesmoComGlobalMovel() throws {
        let store = UsageStore(settings: AppSettings(), installedTools: [.codex])
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(secondsFromGMT: 0))
        let now = try #require(ISO8601DateFormatter().date(from: "2026-10-06T12:00:00Z"))
        let originalRange = store.range
        var panel = try #require(store.panels.first)
        panel.usesCustomScale = true
        panel.scalePreset = .today
        panel.scaleFrom = now.addingTimeInterval(-2 * 86400)
        panel.scaleTo = panel.scaleFrom.addingTimeInterval(3600)
        store.panels = [panel]
        store.slideCurrentPeriodIfNeeded(now: now, calendar: calendar)
        let updated = try #require(store.panels.first)
        #expect(updated.scaleFrom == calendar.startOfDay(for: now))
        #expect(updated.scaleTo == now)
        #expect(store.range == originalRange)
        #expect(store.settings.panelLayout?.panels.first?.scaleTo == now)
    }
}
