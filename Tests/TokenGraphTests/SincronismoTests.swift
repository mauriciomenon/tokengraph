import Foundation
import Testing
@testable import TokenGraphCore

/// Arestas de sincronismo: getter puro, pedido de recarga que nao some e cargas
/// de skill que nao se multiplicam quando varios paineis abrem juntos.
extension AggregationTests {
    /// `range` e lido em corpo de view: escrever as datas ali mudava estado
    /// durante a atualizacao da tela e limpava todos os caches no meio dela.
    @Test @MainActor func leituraDoPeriodoNaoEscreveEstado() {
        var settings = AppSettings()
        settings.periodPreset = .today
        let store = UsageStore(settings: settings)
        let antigo = Date(timeIntervalSince1970: 1_700_000_000)
        store.customFrom = antigo
        store.customTo = antigo.addingTimeInterval(3600)
        // Le o periodo varias vezes, como fazem os corpos de view.
        _ = store.range
        _ = store.range
        #expect(store.customFrom == antigo, "leitura do periodo mexeu nas datas")
        #expect(store.range == antigo...antigo.addingTimeInterval(3600))
    }

    /// Pedido do usuario durante uma recarga em andamento tem de rodar depois,
    /// nao sumir em silencio. O portao deixa a primeira passada PARADA em
    /// andamento, entao o cenario nao depende de corrida de tempo.
    @Test @MainActor func pedidoDeRecargaDuranteOutraNaoSome() async {
        actor Portao {
            private var continuacao: CheckedContinuation<Void, Never>?
            private var aberto = false
            func esperar() async {
                guard !aberto else { return }
                await withCheckedContinuation { continuacao = $0 }
            }
            func abrir() {
                aberto = true
                continuacao?.resume()
                continuacao = nil
            }
        }
        final class Marcador: @unchecked Sendable {
            var passadas = 0
            var leituras = 0
            var sobreposto = false
            var dentro = 0
        }
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        let portao = Portao()
        let marcador = Marcador()
        store.refreshIO.stamps = { _ in .empty }
        store.refreshIO.size = { 0 }
        store.refreshIO.beforeRun = { @Sendable in
            marcador.passadas += 1
            await portao.esperar()
        }
        store.refreshIO.load = { tool, _, _, _, _ in
            marcador.leituras += 1
            if marcador.dentro > 0 { marcador.sobreposto = true }
            marcador.dentro += 1
            marcador.dentro -= 1
            return UsageLoadResult(
                events: [], status: ToolStatus(tool: tool, available: false, eventCount: 0))
        }
        async let primeira: Void = store.refreshFromDisk(force: true)
        // A primeira passada esta parada no portao, com a recarga marcada como em
        // andamento: o pedido seguinte cai COM CERTEZA na fila.
        while marcador.passadas == 0 { await Task.yield() }
        await store.refreshFromDisk(force: true)
        await portao.abrir()
        await primeira
        #expect(marcador.passadas >= 2, "o pedido feito durante a recarga foi descartado")
        #expect(!marcador.sobreposto, "duas leituras rodaram ao mesmo tempo")
    }

    /// Tres paineis de skill abrindo juntos nao podem abrir os bancos tres vezes.
    @Test @MainActor func cargasDeSkillConcorrentesSaoCoalescidas() async {
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        final class Contador: @unchecked Sendable { var passadas = 0 }
        let contador = Contador()
        store.skillEventsLoader = {
            contador.passadas += 1
            try? await Task.sleep(nanoseconds: 60_000_000)
            return [SkillEvent(skill: "commit", model: "gpt-5", date: Date(), tool: "codex")]
        }
        // Paineis abrem juntos e chamam SEM force: uma carga so.
        async let primeira = store.ensureSkillEvents()
        async let segunda = store.ensureSkillEvents()
        async let terceira = store.ensureSkillEvents()
        let resultados = await [primeira, segunda, terceira]
        #expect(contador.passadas == 1, "carga de skills rodou \(contador.passadas) vezes")
        #expect(resultados.allSatisfy { $0.count == 1 })
        // Pedido FORCADO (fim de recarga) nao aceita a carga em voo: refaz.
        _ = await store.ensureSkillEvents(force: true)
        #expect(contador.passadas == 2)
    }
}
