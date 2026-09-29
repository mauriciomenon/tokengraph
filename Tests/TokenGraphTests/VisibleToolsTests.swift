import Foundation
import Testing
@testable import TokenGraphCore

/// Ferramentas desenhadas nos paineis por ferramenta: ordem de uso, corte pelo
/// numero exibido e fixadas entrando mesmo fora do corte (mesma mecanica dos
/// modelos fixados).
struct VisibleToolsTests {
    var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    @MainActor
    func store(_ events: [TokenEvent]) -> UsageStore {
        let store = UsageStore(settings: AppSettings(), installedTools: [.codex, .claude, .cursor])
        store.events = events
        return store
    }

    @MainActor
    func makePanel(_ kind: ChartKind = .toolsVertical) -> ChartPanel {
        ChartPanel(
            title: kind.title, kind: kind, tools: [.codex, .claude, .cursor], colorMode: .brand)
    }

    func event(_ tool: ToolID, tokens: Int) -> TokenEvent {
        TokenEvent(
            date: calendar.date(from: DateComponents(year: 2026, month: 9, day: 2, hour: 12))!,
            tool: tool, model: "glm-5.3", input: tokens, output: 0, total: tokens)
    }

    func range() -> ClosedRange<Date> {
        let start = calendar.date(from: DateComponents(year: 2026, month: 9, day: 1))!
        return start...calendar.date(byAdding: .day, value: 3, to: start)!
    }

    @Test @MainActor func ordemDeUsoComCorteNoNumeroExibido() {
        let store = store([
            event(.codex, tokens: 300),
            event(.claude, tokens: 500),
            event(.cursor, tokens: 100),
        ])
        let visiveis = store.visibleTools(range: range(), panel: makePanel(), limit: 2)
        #expect(visiveis == [.claude, .codex])
    }

    @Test @MainActor func fixadaEntraMesmoForaDoCorte() {
        let store = store([
            event(.codex, tokens: 300),
            event(.claude, tokens: 500),
            event(.cursor, tokens: 100),
        ])
        var panel = makePanel()
        panel.pinnedTools = [.cursor]
        // Corte de 2 itens + a fixada no fim, como nos modelos fixados.
        #expect(store.visibleTools(range: range(), panel: panel, limit: 2) == [.claude, .codex, .cursor])
    }

    @Test @MainActor func numeroZeroEscondeTudoMenosAsFixadas() {
        let store = store([
            event(.codex, tokens: 300),
            event(.claude, tokens: 500),
        ])
        var panel = makePanel()
        panel.pinnedTools = [.codex]
        #expect(store.visibleTools(range: range(), panel: panel, limit: 0) == [.codex])
    }

    @Test @MainActor func fixarSoValeEmPainelPorFerramenta() {
        // Guarda da mecanica: painel de modelo nao aceita fixar ferramenta.
        let store = store([event(.codex, tokens: 10)])
        let panel = makePanel(.models)
        store.panels = [panel]
        store.togglePinnedTool(.claude, in: panel.id)
        #expect(store.panels[0].pinnedTools.isEmpty)
    }

    @Test @MainActor func fixarEmPainelPorFerramentaLigaEDesliga() {
        let store = store([event(.codex, tokens: 10)])
        let panel = makePanel()
        store.panels = [panel]
        store.togglePinnedTool(.claude, in: panel.id)
        #expect(store.panels[0].pinnedTools == [.claude])
        store.togglePinnedTool(.claude, in: panel.id)
        #expect(store.panels[0].pinnedTools.isEmpty)
    }
}
