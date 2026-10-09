import Foundation
import Testing
@testable import TokenGraphCore

/// Fixados no painel: o menu mostra o efeito real de cada um, o clique so
/// alterna o item clicado e o numero desenhado acompanha corte e fixados.
@MainActor
struct PinStateTests {
    private let agora = Date(timeIntervalSince1970: 1_790_000_000)

    private func evento(_ modelo: String, _ total: Int, ferramenta: ToolID = .omp, dias: Double = 0) -> TokenEvent {
        TokenEvent(date: agora.addingTimeInterval(-dias * 86_400), tool: ferramenta, model: modelo,
                   input: total, output: 0, total: total, provider: "deepseek")
    }

    private func loja(_ eventos: [TokenEvent], kind: ChartKind = .models) -> (UsageStore, ChartPanel) {
        let store = UsageStore(settings: AppSettings(), installedTools: [.omp, .codex])
        store.events = eventos
        let panel = ChartPanel(title: "p", kind: kind, tools: [.omp, .codex], colorMode: .brand)
        store.panels = [panel]
        return (store, panel)
    }

    @Test func estadosDosFixadosRefletemOGrafico() {
        let eventos = [evento("grande", 1_000_000), evento("medio", 500_000), evento("pequeno", 100)]
        let (store, panel) = loja(eventos)
        var fixado = panel
        fixado.pinnedModels = ["grande", "pequeno", "sumido"]
        store.panels = [fixado]
        let range = agora.addingTimeInterval(-86_400)...agora
        let estados = Dictionary(uniqueKeysWithValues: store.modelPinEntries(panel: fixado, range: range, limit: 1)
            .map { ($0.name, $0.state) })
        #expect(estados["grande"] == .alreadyShown)
        #expect(estados["pequeno"] == .needed)
        #expect(estados["sumido"] == .noData)
        // Limite 3 desenha os 3 com consumo; limite 2 + fixado "pequeno" tambem da 3.
        #expect(store.drawnModelCount(panel: panel, range: range, limit: 3) == 3)
        #expect(store.drawnModelCount(panel: panel, range: range, limit: 2) == 2)
        #expect(store.drawnModelCount(panel: fixado, range: range, limit: 2) == 3)
    }

    @Test func cliqueAlternaSoOItemClicado() {
        let eventos = [evento("deepseek-v4-flash", 10, dias: 30), evento("deepseek-v4-flash", 10), evento("outro", 10)]
        let (store, panel) = loja(eventos)
        var fixado = panel
        fixado.pinnedModels = ["deepseek-v4-flash"]
        store.panels = [fixado]
        store.togglePinnedModel("outro", in: panel.id)
        #expect(store.panels[0].pinnedModels == ["deepseek-v4-flash", "outro"])
        store.togglePinnedModel("deepseek-v4.1-flash", in: panel.id)
        #expect(store.panels[0].pinnedModels == ["deepseek-v4.0-flash", "outro"])
        store.togglePinnedModel("outro", in: panel.id)
        #expect(store.panels[0].pinnedModels == ["deepseek-v4.0-flash"])
    }

    @Test func aliasSemEventoNaVersaoAntigaNaoGeraVersaoFantasma() {
        let eventos = [evento("deepseek-v4-flash", 10)]
        let resolvido = Aggregation.resolvedModelSelection(["deepseek-v4-flash"], events: eventos)
        #expect(resolvido == ["deepseek-v4.1-flash"])
        #expect(Aggregation.resolvedModelSelection(["deepseek-v4-flash"], events: []) == ["deepseek-v4.0-flash"])
    }

    @Test func trocaDeTipoSoltaFixadosDaOutraFamiliaESoltarTodosDesfaz() {
        let (store, panel) = loja([evento("m", 10)])
        var fixado = panel
        fixado.pinnedModels = ["m"]
        fixado.pinnedTools = [.codex]
        store.panels = [fixado]
        store.editPanel(panel.id, keyPath: \.kind, value: .line)
        #expect(store.panels[0].pinnedModels.isEmpty)
        #expect(store.panels[0].pinnedTools == [.codex])
        store.clearPins(in: panel.id)
        #expect(store.panels[0].pinnedTools.isEmpty)
        store.undo()
        #expect(store.panels[0].pinnedTools == [.codex])
    }

    @Test func estadosDasFerramentasFixadas() {
        let eventos = [evento("m", 1_000, ferramenta: .omp)]
        let (store, panel) = loja(eventos, kind: .line)
        var fixado = panel
        fixado.pinnedTools = [.omp, .codex]
        store.panels = [fixado]
        let range = agora.addingTimeInterval(-86_400)...agora
        let estados = Dictionary(uniqueKeysWithValues: store.toolPinEntries(panel: fixado, range: range, limit: 5)
            .map { ($0.name, $0.state) })
        #expect(estados["omp"] == .alreadyShown)
        #expect(estados["codex"] == .noData)
    }
}
