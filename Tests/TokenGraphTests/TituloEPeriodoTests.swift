import Foundation
import Testing
@testable import TokenGraphCore

/// Guardas da 0.50: titulo de painel e um nome curto (slop de IA volta ao
/// nome do tipo do grafico) e o periodo escolhido sobrevive a reabertura e a
/// recargas de dados.
struct TituloEPeriodoTests {
    @Test @MainActor func colagemAcidentalNaoViraTituloDePainel() throws {
        // O slop de uma resposta de IA colada no campo de titulo nao vira
        // titulo: colagem que enche o limite e rejeitada e o painel volta ao
        // nome do proprio grafico. Truncar e manter o texto foi o incidente
        // real da 0.49, que deixou o slop como titulo do primeiro grafico.
        let slop = "omp e opencode (big-pickle) entregaram achados de verdade — incluindo um ALTA "
            + "e uma regressão real no meu fix C2. Triagem: resposta completa que segue por muitas linhas"
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        let panel = try #require(store.panels.first)
        store.editPanel(panel.id, keyPath: \.title, value: slop)
        #expect(store.panels.first { $0.id == panel.id }?.title == panel.kind.title)

        // Renomear com um nome curto continua valendo.
        store.editPanel(panel.id, keyPath: \.title, value: "API")
        #expect(store.panels.first?.title == "API")

        // O slop persistido no formato da 0.49 (80 caracteres truncados)
        // volta ao nome do grafico no carregamento, inclusive em fechados, e
        // a limpeza e gravada de volta nas preferencias.
        var layout = PanelLayout(panels: store.panels, closedPanels: store.closedPanels, knownAvailableTools: [])
        layout.panels[0].title = ChartPanel.sanitizedTitle(slop)
        #expect(layout.panels[0].title.count == 80)
        layout.closedPanels.append(
            ChartPanel(title: slop, kind: .heatmap, tools: [], colorMode: .brand))
        var reloadSettings = AppSettings()
        reloadSettings.panelLayout = layout
        let reloaded = UsageStore(settings: reloadSettings, installedTools: [])
        #expect(reloaded.panels.first?.title == reloaded.panels.first?.kind.title)
        #expect(reloaded.closedPanels.first?.title == "Mapa de calor")
        #expect(reloaded.settings.panelLayout?.panels.first?.title == reloaded.panels.first?.kind.title)
        #expect(reloaded.settings.panelLayout?.closedPanels.first?.title == "Mapa de calor")
    }

    @Test @MainActor func periodoEscolhidoSobreviveAAtualizacaoDeDadosEReabertura() {
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        store.applyPreset(.today)
        #expect(store.settings.periodPreset == .today)
        let reopened = UsageStore(settings: store.settings, installedTools: [])
        #expect(reopened.preset == .today)
        // Janela corrente reancora no dia atual: formato diario do heatmap
        // preservado, sem voltar ao padrao semanal.
        #expect(Calendar.current.isDate(reopened.range.lowerBound, inSameDayAs: Date()))
        #expect(reopened.range.upperBound >= Date().addingTimeInterval(-5))

        store.applyPreset(.custom)
        let from = Date().addingTimeInterval(-2 * 86400)
        let end = Date()
        store.setCustomPeriodFrom(from)
        store.setCustomPeriodTo(end)
        #expect(store.settings.customPeriodFrom == from)
        #expect(store.settings.customPeriodTo == end)
        let reopenedCustom = UsageStore(settings: store.settings, installedTools: [])
        #expect(reopenedCustom.preset == .custom)
        #expect(reopenedCustom.range.lowerBound == from)
        #expect(reopenedCustom.range.upperBound == end)
    }

    @Test @MainActor func undoDoPeriodoTambemGravaEscolha() {
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        store.applyPreset(.today)
        store.applyPreset(.last30d)
        #expect(store.settings.periodPreset == .last30d)
        store.undo()
        #expect(store.preset == .today)
        #expect(store.settings.periodPreset == .today)
    }

    @Test @MainActor func titulosAntigosGanhamDimensaoFerramentaAoCarregar() {
        // Layouts gravados antes da 0.62 trazem "Linha"/"Barras" sem a
        // dimensao ferramenta e o empilhado como "Barras por ferramenta";
        // o carregamento migra os titulos padrao e preserva os personalizados.
        let layout = PanelLayout(
            panels: [
                ChartPanel(title: "Linha", kind: .line, tools: [], colorMode: .brand),
                ChartPanel(title: "Barras", kind: .bar, tools: [], colorMode: .brand),
                ChartPanel(title: "Barras por ferramenta", kind: .stackedTools, tools: [], colorMode: .brand),
                ChartPanel(title: "Empilhado por ferramenta", kind: .stackedTools, tools: [], colorMode: .brand),
                ChartPanel(title: "Tokens por modelo", kind: .stackedModels, tools: [], colorMode: .brand),
                ChartPanel(title: "Minha linha", kind: .line, tools: [], colorMode: .brand)
            ],
            closedPanels: [], knownAvailableTools: [])
        var reloadSettings = AppSettings()
        reloadSettings.panelLayout = layout
        let reloaded = UsageStore(settings: reloadSettings, installedTools: [])
        #expect(reloaded.panels[0].title == "Linha por ferramenta")
        #expect(reloaded.panels[1].title == "Barras por ferramenta")
        #expect(reloaded.panels[2].title == "Empilhamento por ferramenta")
        #expect(reloaded.panels[3].title == "Empilhamento por ferramenta")
        #expect(reloaded.panels[4].title == "Empilhamento por modelo")
        #expect(reloaded.panels[5].title == "Minha linha")
    }
}

extension TituloEPeriodoTests {
    @Test @MainActor func trocaDeTipoRenomeiaTituloAutomatico() {
        // Trocar o tipo no seletor nao pode deixar o cabecalho com o nome do
        // grafico antigo (era o caso das tres skills): titulo automatico segue
        // o tipo novo; nome escrito pelo usuario fica onde esta.
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        store.replacePanels([
            ChartPanel(
                title: ChartKind.skillUsage.title,
                kind: .skillUsage,
                tools: [],
                colorMode: .brand
            )
        ])
        let id = try! #require(store.panels.first?.id)
        store.editPanel(id, keyPath: \.kind, value: ChartKind.skillByTool)
        #expect(store.panels.first?.title == ChartKind.skillByTool.title)
        store.editPanel(id, keyPath: \.kind, value: ChartKind.skillByModel)
        #expect(store.panels.first?.title == ChartKind.skillByModel.title)
        store.editPanel(id, keyPath: \.title, value: "Meu painel")
        store.editPanel(id, keyPath: \.kind, value: ChartKind.skillUsage)
        #expect(store.panels.first?.title == "Meu painel")
    }
}
