import Foundation
import Testing
@testable import TokenGraphCore

/// Botoes, contadores e graficos contam a mesma historia: o numero ao lado de
/// "Visivel" e o que o grafico desenha, e desfazer devolve um periodo que bate
/// com o rotulo do preset.
@MainActor
struct SincroniaTests {
    private let agora = Date()

    private func evento(_ ferramenta: ToolID, _ total: Int) -> TokenEvent {
        TokenEvent(date: agora.addingTimeInterval(-3_600), tool: ferramenta, model: "m",
                   input: total, output: 0, total: total)
    }

    /// Ferramenta ligada sem consumo no periodo nao tem coluna no vertical; o
    /// contador "N no grafico" nao pode conta-la.
    @Test func contadorDeFerramentasBateComColunasDoVertical() {
        var settings = AppSettings()
        settings.enabledTools = [ToolID.codex.rawValue]
        let store = UsageStore(settings: settings, installedTools: [.omp, .codex])
        store.events = [evento(.omp, 100)]
        let range = agora.addingTimeInterval(-86_400)...agora
        var vertical = ChartPanel(title: "v", kind: .toolsVertical, tools: [.omp, .codex], colorMode: .brand)
        vertical.hideZeroTools = false
        var linha = vertical
        linha.kind = .line
        store.panels = [vertical, linha]
        #expect(store.drawnToolCount(panel: vertical, range: range, limit: 6) == 1)
        #expect(store.drawnTools(panel: vertical, range: range, limit: 6) == [.omp])
        // Linha desenha a serie zerada (reta no zero) quando "Esconder zerados" esta desligado.
        #expect(store.drawnToolCount(panel: linha, range: range, limit: 6) == 2)
    }

    /// Desfazer volta o preset movel ancorado em agora, nao nas datas de quando
    /// o desfazer foi gravado (o rotulo "7 dias" com uma janela velha).
    @Test func desfazerReancoraPresetMovel() {
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        store.applyPreset(.last7d)
        let velho = agora.addingTimeInterval(-7_200)
        store.customTo = velho
        store.customFrom = velho.addingTimeInterval(-7 * 86_400)
        store.applyPreset(.last30d)
        store.undo()
        #expect(store.preset == .last7d)
        #expect(abs(store.customTo.timeIntervalSinceNow) < 60)
    }

    /// O mesmo vale para o "Periodo proprio" movel de um painel.
    @Test func desfazerReancoraPeriodoProprioMovel() {
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        var painel = ChartPanel(title: "p", kind: .line, tools: [], colorMode: .brand)
        painel.usesCustomScale = true
        painel.scalePreset = .last7d
        painel.scaleTo = agora.addingTimeInterval(-7_200)
        painel.scaleFrom = painel.scaleTo.addingTimeInterval(-7 * 86_400)
        store.panels = [painel]
        store.closePanel(painel.id)
        store.undo()
        #expect(abs(store.panels[0].scaleTo.timeIntervalSinceNow) < 60)
    }

    /// Escolher o preset que ja esta ativo nao grava um desfazer vazio.
    @Test func mesmoPresetNaoGravaDesfazer() {
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        #expect(store.preset == .last7d)
        store.applyPreset(.last7d)
        #expect(!store.canUndo)
    }
}

/// Politica unica de acoes: os ajustes dos botoes entram no desfazer e uma
/// acao composta volta inteira com um desfazer.
@MainActor
struct PoliticaDeAcoesTests {
    @Test func contadoresVisiveisEntramNoDesfazer() {
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        let antes = store.settings.toolVisibleCount
        store.perform { store.settings.toolVisibleCount = antes + 3 }
        #expect(store.canUndo)
        store.undo()
        #expect(store.settings.toolVisibleCount == antes)
        store.redo()
        #expect(store.settings.toolVisibleCount == antes + 3)
    }

    @Test func acaoSemMudancaNaoGravaDesfazer() {
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        store.perform { store.settings.toolVisibleCount = store.settings.toolVisibleCount }
        store.setPanelsCollapsed(false)
        store.organizePanels()
        #expect(!store.canUndo)
    }

    @Test func abrirPrincipaisVoltaInteiroComUmDesfazer() {
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        store.panels = []
        store.openMainPanels()
        #expect(store.panels.count == ChartKind.mainPanels.count)
        store.undo()
        #expect(store.panels.isEmpty)
    }
}

/// Cor por ferramenta: mesma resposta para o mesmo conjunto, qualquer que
/// seja a ordem em que o chamador entrega (nos modos de rampa a cor e o degrau
/// da posicao).
struct CorPorFerramentaTests {
    @Test func ordemDoChamadorNaoMudaCor() {
        let tools: [ToolID] = [.codex, .claude, .devin, .zcode]
        for mode in ColorMode.allCases {
            let direta = Palette.toolColors(for: tools, mode: mode, settings: AppSettings(), scheme: .light)
            let invertida = Palette.toolColors(
                for: tools.reversed(), mode: mode, settings: AppSettings(), scheme: .light)
            #expect(direta == invertida, "modo \(mode.rawValue)")
        }
    }
}

/// Limite de modelos por tipo de painel: uma regra so para grafico, contador e menu.
struct LimiteDeModelosTests {
    @Test func tipoDecideQualAjusteVale() {
        var settings = AppSettings()
        settings.modelVisibleCount = 3
        settings.modelBarLimit = 9
        #expect(VisibleLimits.models(for: .models, settings) == 3)
        #expect(VisibleLimits.models(for: .modelsVertical, settings) == 3)
        #expect(VisibleLimits.models(for: .modelLines, settings) == 9)
        #expect(VisibleLimits.models(for: .stackedModels, settings) == 9)
        // O seletor do cabecalho escreve o mesmo campo que o grafico le.
        #expect(VisibleLimits.modelSetting(for: .modelLines) == \AppSettings.modelBarLimit)
        #expect(VisibleLimits.modelSetting(for: .models) == \AppSettings.modelVisibleCount)
        #expect(VisibleLimits.minimumModels(for: .stackedModels) == VisibleLimits.minimumModelSeries)
        #expect(VisibleLimits.minimumModels(for: .modelsVertical) == 0)
    }
}

/// Ordem de uso das ferramentas: painel e sidebar concordam, inclusive no empate.
@MainActor
struct OrdemDeUsoTests {
    @Test func painelESidebarUsamOMesmoDesempate() {
        let store = UsageStore(settings: AppSettings(), installedTools: [.codex, .claude, .devin])
        let agora = Date()
        store.events = [ToolID.codex, .claude, .devin].map {
            TokenEvent(date: agora.addingTimeInterval(-60), tool: $0, model: "m", input: 10, output: 0, total: 10)
        }
        let range = agora.addingTimeInterval(-3_600)...agora
        let painel = store.toolsByUsage([.devin, .codex, .claude], range: range)
        let sidebar = ToolOrder.sorted([.claude, .devin, .codex], mode: .usage, custom: []) {
            store.totalsByTool(range: range)[$0]?.total ?? 0
        }
        #expect(painel == sidebar)
    }
}

/// Legenda dos graficos de modelo: uso, depois alfabetica, "Outros" no fim.
struct OrdemDaLegendaDeModelosTests {
    @Test func usoDepoisAlfabeticaEOutrosNoFim() {
        let ordem = Aggregation.modelLegendOrder(
            usage: ["b", "a", "sumido"], present: ["a", "b", "z", "c", "Outros"])
        #expect(ordem == ["b", "a", "c", "z", "Outros"])
    }
}

/// Historico do proprio app segue a politica de prazo das fontes: tempo limite
/// e reconhecido e ganha segunda tentativa com prazo maior antes de virar erro.
struct PrazoDoHistoricoTests {
    @Test func tempoLimiteDoHistoricoGanhaSegundaTentativa() throws {
        #expect(SQLite.isTimeout(UsageArchive.Failure.timeout("Tempo limite ao ler historico")))
        #expect(!SQLite.isTimeout(UsageArchive.Failure.sqlite("outra falha")))
        var escalas: [Int] = []
        let valor = try UsageLoaders.withTimeoutRetry("Historico") { () throws -> Int in
            escalas.append(SQLite.timeoutScale)
            if escalas.count == 1 { throw UsageArchive.Failure.timeout("Tempo limite (interrompido)") }
            return 7
        }
        #expect(valor == 7)
        #expect(escalas == [1, UsageLoaders.timeoutRetryScale])
    }
}

/// Cor de modelo: tabela canonica e, fora dela, o tom do proprio nome, que nao
/// muda com o que mais esta na tela ("Outros" antes mudava com a legenda).
@MainActor
struct CorDeModeloTests {
    @Test func corDeModeloNaoDependeDoConjunto() {
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        store.events = ["gpt-6.1-sol", "glm-5.3"].map {
            TokenEvent(date: Date(), tool: .codex, model: $0, input: 1, output: 0, total: 1)
        }
        let canonica = store.canonicalModelHexes()
        for (nome, hex) in canonica { #expect(store.modelHex(nome) == hex) }
        let outros = store.modelHex("Outros")
        store.events.append(TokenEvent(date: Date(), tool: .codex, model: "deepseek-v4.1-flash",
                                       input: 1, output: 0, total: 1))
        #expect(store.modelHex("Outros") == outros)
    }
}

/// Intervalo efetivo: uma conta para tela e export.
struct IntervaloEfetivoTests {
    private let semana = Date(timeIntervalSince1970: 1_790_000_000)...Date(timeIntervalSince1970: 1_790_604_800)

    @Test func regrasPorTipo() {
        #expect(SampleInterval.efetivo(kind: .heatmap, escolhido: nil, range: semana,
                                       larguraContainer: 1_000 + 65, ferramentasPorBloco: 3) == nil)
        #expect(SampleInterval.efetivo(kind: .line, escolhido: .days1, range: semana,
                                       larguraContainer: 1_000 + 65, ferramentasPorBloco: 3) == .days1)
        #expect(SampleInterval.efetivo(kind: .line, escolhido: nil, range: semana, larguraContainer: 1_065,
                                       ferramentasPorBloco: 3)
                == SampleInterval.automaticoParaLinha(range: semana, largura: 1_000))
        // Barra agrupada usa o piso do layout do grupo, igual na tela e no PNG.
        let agrupada = SampleInterval.efetivo(kind: .bar, escolhido: nil, range: semana,
                                              larguraContainer: 600 + 65, ferramentasPorBloco: 6)
        #expect(agrupada == SampleInterval.legivelParaBarras(
            escolhido: SampleInterval.automatic(for: semana), janela: 604_800, ferramentas: 6,
            largura: 600, piso: Aggregation.pisoEscadaAgrupada(ferramentas: 6)))
    }
}

/// Painel novo: um construtor so com os padroes do Settings (o PNG do export
/// perdia o "Cortar inicio vazio" padrao porque montava o painel a mao).
struct PainelNovoTests {
    @Test func padroesDoSettingsEmTodoPainelNovo() {
        var settings = AppSettings()
        settings.defaultBestFit = !settings.defaultBestFit
        let painel = ChartPanel.novo(kind: .toolsVertical, tools: [.codex], settings: settings)
        #expect(painel.bestFit == settings.defaultBestFit)
        #expect(painel.logScale)
        #expect(ChartPanel.defaultLayout(available: [.codex], settings: settings)
            .allSatisfy { $0.bestFit == settings.defaultBestFit })
    }
}

/// Barra empilhada e escada de intervalo usam o mesmo par piso/ocupacao.
struct BarraEmpilhadaTests {
    @Test func larguraEPisoDaEscadaConcordam() {
        let inicio = Date(timeIntervalSince1970: 1_790_000_000)
        let semana = inicio...inicio.addingTimeInterval(7 * 86_400)
        let largura = Aggregation.larguraBarraEmpilhada(dominio: semana, intervalo: .days1, larguraPlot: 700)
        #expect(abs(largura - 700.0 / 7 * Aggregation.ocupacaoEmpilhada) < 0.001)
        // Faixa no piso da escada desenha exatamente a barra minima.
        let faixa = Aggregation.pisoEscadaEmpilhada
        let minima = Aggregation.larguraBarraEmpilhada(
            dominio: inicio...inicio.addingTimeInterval(86_400), intervalo: .days1, larguraPlot: faixa)
        #expect(abs(minima - Aggregation.barraEmpilhadaMinima) < 0.001)
    }
}

/// Regras do painel por diferenca (antes x depois), valem para qualquer caminho.
@MainActor
struct RegrasDoPainelTests {
    @Test func trocaDeTipoAplicaTituloEFixados() {
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        var painel = ChartPanel.novo(kind: .models, tools: [.codex], settings: AppSettings())
        painel.pinnedModels = ["m"]
        store.panels = [painel]
        let antes = store.panels[0]
        // As regras rodam dentro de uma acao (perform), como no app.
        store.perform {
            store.panels[0].kind = .line
            store.applyPanelRules(index: 0, before: antes)
        }
        #expect(store.panels[0].title == ChartKind.line.defaultPanelTitle)
        #expect(store.panels[0].pinnedModels.isEmpty)
    }
}

/// Leitura cancelada do historico nao vira "tempo limite" nem ganha segunda tentativa.
struct CancelamentoDoHistoricoTests {
    @Test func cancelamentoNaoViraTempoLimite() async throws {
        let pasta = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: pasta, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: pasta) }
        let arquivo = pasta.appendingPathComponent("usage.sqlite3")
        try UsageArchive.save(UsageSnapshot(savedAt: Date(), stamps: [:], events: []), at: arquivo)
        let tarefa = Task.detached {
            withUnsafeCurrentTask { $0?.cancel() }
            return try UsageArchive.events(at: arquivo)
        }
        do {
            _ = try await tarefa.value
            Issue.record("leitura cancelada terminou sem erro")
        } catch {
            #expect(error is CancellationError, "veio \(error)")
        }
    }
}

/// Marcar/desmarcar todos: um clique muda a lista inteira e um desfazer volta tudo.
@MainActor
struct MarcarTodosTests {
    private func loja() -> UsageStore {
        let store = UsageStore(settings: AppSettings(), installedTools: [.codex, .claude])
        let agora = Date()
        store.events = [("a", ToolID.codex), ("b", .claude)].map {
            TokenEvent(date: agora.addingTimeInterval(-60), tool: $0.1, model: $0.0, input: 5, output: 0, total: 5)
        }
        return store
    }

    @Test func ferramentasTodasENenhuma() {
        let store = loja()
        store.setToolsEnabled([.codex, .claude], enabled: false)
        #expect(!store.isToolEnabled(.codex) && !store.isToolEnabled(.claude))
        store.setToolsEnabled([.codex, .claude], enabled: true)
        #expect(store.isToolEnabled(.codex) && store.isToolEnabled(.claude))
        store.undo()
        #expect(!store.isToolEnabled(.codex) && !store.isToolEnabled(.claude))
    }

    @Test func modelosTodosENenhum() {
        let store = loja()
        store.setModelsEnabled(["a", "b"], enabled: false)
        #expect(!store.isModelEnabled("a") && !store.isModelEnabled("b"))
        store.setModelsEnabled(["a", "b"], enabled: true)
        #expect(store.isModelEnabled("a") && store.isModelEnabled("b"))
        store.undo()
        #expect(!store.isModelEnabled("a") && !store.isModelEnabled("b"))
    }
}
