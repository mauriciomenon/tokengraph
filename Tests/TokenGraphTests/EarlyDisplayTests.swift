import Foundation
import os
import Testing
@testable import TokenGraphCore

extension RefreshTests {
    /// A abertura mostra o historico das telas antes de o snapshot completo terminar de carregar.
    @Test @MainActor func telasAbremComDadosEnquantoOSnapshotCompletoCarrega() async throws {
        let early = [event(.codex), event(.claude)]
        let release = DispatchSemaphore(value: 0)
        var injected = refreshIO()
        injected.earlyDisplay = { (events: early, statuses: [], savedAt: Date(timeIntervalSince1970: 5)) }
        injected.loadCache = {
            release.wait()
            return nil
        }
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        store.refreshIO = injected
        let opening = Task { await store.bootstrap() }
        defer { release.signal() }  // libera o carregamento mesmo se uma expectativa falhar
        var waited = 0
        while store.events.isEmpty, waited < 500 {
            try await Task.sleep(for: .milliseconds(10))
            waited += 1
        }
        #expect(store.events == early)
        #expect(!store.didLoadSnapshot)
        release.signal()
        await opening.value
    }

    @Test @MainActor func leituraRapidaQueFalhaNaoImpedeAAbertura() async {
        var injected = refreshIO()
        injected.earlyDisplay = { nil }
        let cached = snapshot()
        injected.loadCache = { cached }
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        store.refreshIO = injected
        await store.bootstrap()
        #expect(store.didLoadSnapshot)
        #expect(!store.events.isEmpty)
    }
}
