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
        // A ordem que o usuario montou no app (0.251).
        #expect(ordem == [
            .heatmap, .modelsVertical, .leaderModel, .toolsVertical, .skillUsage, .skillByModel, .skillByTool,
            .modelLines, .line, .cumulative, .cumulativeModels, .bar, .stackedTools, .stackedModels,
            .stackedOrigins, .stackedOriginDetails, .models
        ])
    }

    @Test @MainActor func organizarPoeOsPaineisNaOrdemPadrao() {
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        store.replacePanels([
            painel(.line), painel(.cumulative), painel(.heatmap), painel(.stackedTools),
            painel(.models), painel(.skillUsage)
        ])
        store.organizePanels()
        #expect(store.panels.map(\.kind) == [.heatmap, .skillUsage, .line, .cumulative, .stackedTools, .models])
    }

    @Test @MainActor func abrirPrincipaisCriaOsQueFaltamEOrganiza() {
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        store.replacePanels([painel(.line), painel(.models)])
        store.openMainPanels()
        let kinds = store.panels.map(\.kind)
        #expect(Set(ChartKind.mainPanels).isSubset(of: Set(kinds)))
        #expect(kinds == ChartKind.defaultOrganizationOrder.filter(kinds.contains))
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
        // Barras por modelo (ultimo) sobe uma posicao, trocando com empilhamento por origem detalhada.
        #expect(store.organizationOrder.suffix(2) == [.models, .stackedOriginDetails])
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

extension OrdemDosGraficosTests {
    @Test @MainActor func nenhumaAcaoDeAdicionarDuplicaGrafico() {
        // Nenhuma opcao pode abrir um segundo painel do mesmo tipo: com o tipo
        // ja aberto, adicionar leva ao painel existente (mesmo id).
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        let antes = store.panels.count
        for kind in ChartKind.allCases {
            store.addPanelOnce(kind: kind)
        }
        #expect(store.panels.count == antes)
        for kind in ChartKind.allCases {
            #expect(store.panels.filter { $0.kind == kind }.count == 1, "duplicou \(kind.rawValue)")
        }
        // Abrir os principais tambem nao duplica, com paineis fechados no meio.
        if let painel = store.panels.first(where: { $0.kind == .modelsVertical }) {
            store.closePanel(painel.id)
        }
        store.openMainPanels()
        #expect(store.panels.filter { $0.kind == .modelsVertical }.count == 1)
        #expect(store.panels.filter { $0.kind == .heatmap }.count == 1)
        #expect(store.closedPanels.filter { $0.kind == .modelsVertical }.isEmpty)
    }

    @Test @MainActor func fecharEAdicionarOMesmoTipoReabreEmVezDeCriarOutro() throws {
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        let mapa = try #require(store.panels.first { $0.kind == .heatmap })
        store.closePanel(mapa.id)
        #expect(store.closedPanelsInOrganizationOrder.contains { $0.kind == .heatmap })
        store.addPanelOnce(kind: .heatmap)
        #expect(store.panels.filter { $0.kind == .heatmap }.map(\.id) == [mapa.id])
        #expect(store.closedPanels.isEmpty)
        // Painel do mesmo tipo criado por outro caminho enquanto este esta fechado: reabrir nao duplica
        // e o menu Reabrir nao oferece o tipo que ja esta aberto.
        store.closePanel(mapa.id)
        store.addPanel(kind: .heatmap)
        store.reopenPanel(mapa.id)
        #expect(store.panels.filter { $0.kind == .heatmap }.count == 1)
        #expect(!store.closedPanelsInOrganizationOrder.contains { $0.kind == .heatmap })
    }

    @Test @MainActor func layoutAntigoComDoisDoMesmoTipoNaoEsvaziaOSeletor() throws {
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        store.addPanel(kind: .models)  // caminho antigo: duplicata
        let primeiro = try #require(store.panels.first { $0.kind == .models })
        #expect(store.kindsAvailable(for: primeiro.id) == [.models])
    }

    @Test @MainActor func trocarOTipoParaUmJaAbertoNaoDuplica() throws {
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        let modelos = try #require(store.panels.first { $0.kind == .models })
        // Com todos os tipos abertos, o painel so pode ficar com o proprio tipo.
        #expect(store.kindsAvailable(for: modelos.id) == [.models])
        store.editPanel(modelos.id, keyPath: \.kind, value: .heatmap)
        #expect(store.panels.first { $0.id == modelos.id }?.kind == .models)
        #expect(store.panels.filter { $0.kind == .heatmap }.count == 1)
        // Fechar e excluir outro painel libera o tipo dele.
        let mapa = try #require(store.panels.first { $0.kind == .heatmap })
        store.removePanel(mapa.id)
        #expect(store.kindsAvailable(for: modelos.id).contains(.heatmap))
        store.editPanel(modelos.id, keyPath: \.kind, value: .heatmap)
        #expect(store.panels.first { $0.id == modelos.id }?.kind == .heatmap)
    }

    @Test @MainActor func setaParaBaixoTrocaComOVizinhoESaiDoLimite() throws {
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        let ids = store.panels.map(\.id)
        try #require(ids.count >= 3)
        store.movePanelDown(ids[0])
        #expect(store.panels.map(\.id).prefix(3) == [ids[1], ids[0], ids[2]])
        store.movePanelUp(ids[0])
        #expect(store.panels.map(\.id) == ids)
        let ultimo = try #require(ids.last)
        store.movePanelDown(ultimo)
        #expect(store.panels.map(\.id) == ids)
    }

    @Test func ordensDoOrganizadorTrazemCadaTipoUmaVezSo() {
        #expect(Set(ChartKind.formOrder) == Set(ChartKind.allCases))
        #expect(ChartKind.formOrder.count == ChartKind.allCases.count)
        #expect(Set(ChartKind.dataOrder) == Set(ChartKind.allCases))
        #expect(ChartKind.dataOrder.count == ChartKind.allCases.count)
    }

    @Test @MainActor func menuReabrirSegueOCriterioEscolhidoNoOrganizador() {
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        for kind in [ChartKind.line, .skillUsage, .heatmap] {
            if let panel = store.panels.first(where: { $0.kind == kind }) { store.closePanel(panel.id) }
        }
        store.organizePanels(by: .form)
        let porForma = ChartKind.formOrder.filter { kind in store.closedPanels.contains { $0.kind == kind } }
        #expect(store.closedPanelsInOrganizationOrder.map(\.kind) == porForma)
        // Fechado depois do organizar tambem entra na ordem do criterio, nao no fim.
        if let barras = store.panels.first(where: { $0.kind == .toolsVertical }) { store.closePanel(barras.id) }
        let depois = ChartKind.formOrder.filter { kind in store.closedPanels.contains { $0.kind == kind } }
        #expect(store.closedPanelsInOrganizationOrder.map(\.kind) == depois)
        // Mexer na ordem das Configuracoes volta ao criterio das Configuracoes.
        store.setCustomPanelOrder(ChartKind.dataOrder)
        #expect(store.panelOrganization == .settings)
    }

    @Test @MainActor func organizadorAgrupaPorFormaEPorDadosEDesfaz() {
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        let original = store.panels.map(\.kind)
        store.organizePanels(by: .form)
        #expect(store.panels.map(\.kind) == ChartKind.formOrder.filter(original.contains))
        store.organizePanels(by: .data)
        #expect(store.panels.map(\.kind) == ChartKind.dataOrder.filter(original.contains))
        // Por dados: tudo de ferramenta antes de tudo de modelo.
        let tipos = store.panels.map(\.kind)
        let ultimaFerramenta = tipos.lastIndex { $0.usesTools } ?? -1
        let primeiroModelo = tipos.firstIndex { $0.usesModels } ?? Int.max
        #expect(ultimaFerramenta < primeiroModelo)
        // Por forma: as barras vem juntas, antes dos empilhados e das linhas.
        store.organizePanels(by: .form)
        let forma = store.panels.map(\.kind)
        let barras = forma.indices.filter { [.toolsVertical, .modelsVertical, .models, .bar].contains(forma[$0]) }
        let primeiroEmpilhado = forma.firstIndex { $0 == .stackedTools || $0 == .stackedModels } ?? Int.max
        #expect((barras.max() ?? -1) < primeiroEmpilhado)
        #expect(barras.count == (barras.max() ?? 0) - (barras.min() ?? 0) + 1)
        store.undo()
        #expect(store.panels.map(\.kind) == ChartKind.dataOrder.filter(original.contains))
    }
}
