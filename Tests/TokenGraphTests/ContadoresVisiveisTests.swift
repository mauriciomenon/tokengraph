import Foundation
import Testing
@testable import TokenGraphCore

/// Contadores de itens exibidos: um numero por familia, valido em todas as
/// superficies (sidebar, cabecalho, grafico, menu de fixar). A regressao que
/// estes testes travam: painel cortava em 12 enquanto a sidebar e os menus
/// usavam o valor cru, entao coluna listada nao aparecia e coluna desenhada nao
/// era reportada.
struct ContadoresVisiveisTests {
    @Test func tetoDe12ValeEmTodasAsSuperficiesDeFerramentaEModelo() {
        var settings = AppSettings()
        settings.toolVisibleCount = 20
        settings.modelVisibleCount = 40
        settings.modelBarLimit = 12
        #expect(VisibleLimits.tools(settings) == 12)
        #expect(VisibleLimits.modelBars(settings) == 12)
        #expect(VisibleLimits.modelSeries(settings) == 12)
        // Dentro do teto, o numero do ajuste e respeitado como esta.
        settings.toolVisibleCount = 7
        settings.modelVisibleCount = 4
        #expect(VisibleLimits.tools(settings) == 7)
        #expect(VisibleLimits.modelBars(settings) == 4)
    }

    @Test func skillsCrescemComExibirMaisESomenteOPisoVale() {
        var settings = AppSettings()
        settings.skillVisibleCount = 36
        // O botao de exibir mais soma 12 por clique: o desenho passa do teto e o
        // seletor do cabecalho acompanha, em vez de reportar 12 com 36 na tela.
        #expect(VisibleLimits.skills(settings) == 36)
        settings.skillVisibleCount = -5
        #expect(VisibleLimits.skills(settings) == 0)
    }

    /// Arquivo de ajustes editado a mao com numero negativo derrubava a sidebar
    /// em `prefix(-1)`; o decode agora clampa como o init memberwise.
    @Test func decodeClampaContadoresInvalidos() throws {
        let json = """
            {"toolVisibleCount": -3, "modelVisibleCount": 9999, "skillVisibleCount": -1}
            """
        let settings = try JSONDecoder().decode(AppSettings.self, from: Data(json.utf8))
        #expect(settings.toolVisibleCount == 0)
        #expect(settings.modelVisibleCount == 50)
        #expect(settings.skillVisibleCount == 0)
        #expect(VisibleLimits.tools(settings) == 0)
        #expect(VisibleLimits.modelBars(settings) == 12)
    }
}

/// Skills por periodo: os paineis contavam todo o historico do cache e ainda
/// imprimiam o periodo no rodape. A agregacao agora corta pelo periodo do painel
/// e passa pelo cache do store, como as demais.
extension AggregationTests {
    @Test @MainActor func skillsRespeitamOPeriodoDoPainelEMemoizam() async {
        let store = UsageStore(settings: AppSettings())
        let agora = Date()
        let dentro = agora.addingTimeInterval(-3600)
        let fora = agora.addingTimeInterval(-40 * 86400)
        store.skillEventsLoader = {
            [
                SkillEvent(skill: "commit", model: "gpt-5", date: dentro, tool: "codex"),
                SkillEvent(skill: "commit", model: "gpt-5", date: dentro, tool: "codex"),
                SkillEvent(skill: "deslop", model: "mimo-auto", date: fora, tool: "mimocode"),
            ]
        }
        _ = await store.ensureSkillEvents(force: true)
        let semana = agora.addingTimeInterval(-7 * 86400)...agora
        let stats = store.skillStats(range: semana, kind: .skillUsage)
        #expect(stats.map(\.name) == ["commit"])
        #expect(stats.first?.calls == 2)
        // Mesma chamada devolve o mesmo valor (memoizado por periodo e tipo).
        #expect(store.skillStats(range: semana, kind: .skillUsage) == stats)
        // Periodo maior inclui o evento antigo.
        let mes = agora.addingTimeInterval(-45 * 86400)...agora
        let doMes = store.skillStats(range: mes, kind: .skillUsage)
        #expect(Set(doMes.map(\.name)) == ["commit", "deslop"])
        // Por ferramenta de origem, o recorte e o mesmo.
        let porFerramenta = store.skillStats(range: semana, kind: .skillByTool)
        #expect(porFerramenta.map(\.name) == ["codex"])
    }
}
