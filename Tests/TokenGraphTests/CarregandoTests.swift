import Foundation
import Testing
@testable import TokenGraphCore

/// Durante a primeira leitura os paineis dizem "Carregando", nao "Nenhuma
/// ferramenta com tokens": o vazio provisorio parecia defeito.
struct CarregandoTests {
    @Test @MainActor func soAguardaEnquantoLeSemNadaCarregado() {
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        #expect(!store.isAwaitingFirstData)
        store.isRefreshingDisk = true
        #expect(store.isAwaitingFirstData)
        store.events = [TokenEvent(date: Date(), tool: .codex, model: "m", input: 1, output: 1, total: 2)]
        #expect(!store.isAwaitingFirstData)
        store.events = []
        store.isRefreshingDisk = false
        #expect(!store.isAwaitingFirstData)
    }
}
