import Foundation
import Testing
@testable import TokenGraphCore

/// Organizacao automatica dos paineis (0.83): ordem canonica que cobre TODOS os
/// tipos implementados, acao de organizar, graficos principais e ordem
/// personalizada das Settings com persistencia.
struct OrdemDosGraficosTests {
    @Test func ordemPadraoCobreTodosOsTiposImplementados() {
        // Nenhum grafico pode ficar de fora da organizacao, inclusive os que
        // nao foram citados na descricao do usuario (acumulado e barras por
        // ferramenta entram no fim).
        let ordem = ChartKind.defaultOrganizationOrder
        #expect(Set(ordem) == Set(ChartKind.allCases))
        #expect(ordem.count == ChartKind.allCases.count)
        #expect(Array(ordem.prefix(4)) == ChartKind.mainPanels)
        #expect(ordem.suffix(2) == [.cumulative, .bar])
        #expect(ordem.last(where: { $0 == .line || $0 == .modelLines }) != nil)
        // Linha vem depois de empilhamento e skills.
        let linha = ordem.firstIndex(of: .line) ?? 0
        let skills = ordem.firstIndex(of: .skillUsage) ?? 0
        #expect(linha > skills)
    }

    @Test @MainActor func organizarPoeOsPaineisNaOrdemPadrao() {
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        store.replacePanels([
            painel(.line), painel(.cumulative), painel(.heatmap), painel(.stackedTools),
            painel(.models), painel(.skillUsage),
        ])
        store.organizePanels()
        #expect(store.panels.map(\.kind) == [.heatmap, .models, .skillUsage, .stackedTools, .line, .cumulative])
    }

    @Test @MainActor func abrirPrincipaisCriaOsQueFaltamEOrganiza() {
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        store.replacePanels([painel(.line), painel(.models)])
        store.openMainPanels()
        let kinds = store.panels.map(\.kind)
        #expect(kinds.prefix(4) == ChartKind.mainPanels[...])
        #expect(kinds.contains(.line))
        // Sem repetir painel de modelo ja existente.
        #expect(kinds.filter { $0 == .models }.count == 1)
        store.openMainPanels()
        #expect(store.panels.map(\.kind) == kinds)
    }

    @Test @MainActor func ordemPersonalizadaValeEPersistESemDeixarTipoDeFora() {
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        store.setCustomPanelOrder([.line, .heatmap])
        let ordem = store.organizationOrder
        #expect(ordem.prefix(2) == [.line, .heatmap])
        // Completada com todos os outros tipos, sem repetir.
        #expect(Set(ordem) == Set(ChartKind.allCases))
        #expect(ordem.count == ChartKind.allCases.count)
        store.replacePanels([painel(.heatmap), painel(.line)])
        store.organizePanels()
        #expect(store.panels.map(\.kind) == [.line, .heatmap])
        // Persistencia: sobrevive a outro store com os mesmos settings.
        let outro = UsageStore(settings: store.settings, installedTools: [])
        #expect(outro.organizationOrder.prefix(2) == [.line, .heatmap])
        // Restaurar volta ao padrao.
        store.setCustomPanelOrder([])
        #expect(store.organizationOrder == ChartKind.defaultOrganizationOrder)
    }

    @Test @MainActor func moverUmTipoGravaAOrdemCompleta() {
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        #expect(store.settings.customPanelOrder.isEmpty)
        store.movePanelKind(.models, up: true)
        #expect(store.settings.customPanelOrder.count == ChartKind.allCases.count)
        // Barras por modelo sobe uma posicao, trocando com barras verticais por modelo.
        #expect(store.organizationOrder.prefix(4) == [.heatmap, .toolsVertical, .models, .modelsVertical])
    }

    @Test @MainActor func menuReabrirSegueAOrdemDeOrganizacao() {
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        store.replacePanels([painel(.models), painel(.heatmap)])
        let modelos = store.panels.first { $0.kind == .models }?.id
        let heatmap = store.panels.first { $0.kind == .heatmap }?.id
        if let modelos { store.closePanel(modelos) }
        if let heatmap { store.closePanel(heatmap) }
        #expect(store.closedPanelsInOrganizationOrder.map(\.kind) == [.heatmap, .models])
    }

    @MainActor private func painel(_ kind: ChartKind) -> ChartPanel {
        ChartPanel(title: kind.defaultPanelTitle, kind: kind, tools: [], colorMode: .brand)
    }
}
