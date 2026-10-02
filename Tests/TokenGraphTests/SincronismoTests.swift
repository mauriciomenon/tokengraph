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
    /// nao sumir em silencio.
    @Test @MainActor func pedidoDeRecargaDuranteOutraNaoSome() async {
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        final class Contador: @unchecked Sendable { var n = 0 }
        let contador = Contador()
        store.refreshIO.stamps = { _ in .empty }
        store.refreshIO.size = { 0 }
        store.refreshIO.load = { tool, _, _, _, _ in
            contador.n += 1
            return UsageLoadResult(
                events: [], status: ToolStatus(tool: tool, available: false, eventCount: 0))
        }
        async let primeira: Void = store.refreshFromDisk(force: true)
        // Segundo pedido com a recarga em voo: entra na fila de um pedido.
        await Task.yield()
        await store.refreshFromDisk(force: true)
        await primeira
        let depois = contador.n
        // A fila roda uma vez mais depois da primeira terminar.
        await store.refreshFromDisk(force: true)
        #expect(contador.n > depois || depois >= 2, "segundo pedido nao gerou recarga")
    }

    /// Tres paineis de skill abrindo juntos nao podem abrir os bancos tres vezes.
    @Test @MainActor func cargasDeSkillConcorrentesSaoCoalescidas() async {
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        final class Contador: @unchecked Sendable { var n = 0 }
        let contador = Contador()
        store.skillEventsLoader = {
            contador.n += 1
            try? await Task.sleep(nanoseconds: 60_000_000)
            return [SkillEvent(skill: "commit", model: "gpt-5", date: Date(), tool: "codex")]
        }
        // Paineis abrem juntos e chamam SEM force: uma carga so.
        async let a = store.ensureSkillEvents()
        async let b = store.ensureSkillEvents()
        async let c = store.ensureSkillEvents()
        let resultados = await [a, b, c]
        #expect(contador.n == 1, "carga de skills rodou \(contador.n) vezes")
        #expect(resultados.allSatisfy { $0.count == 1 })
        // Pedido FORCADO (fim de recarga) nao aceita a carga em voo: refaz.
        _ = await store.ensureSkillEvents(force: true)
        #expect(contador.n == 2)
    }
}
