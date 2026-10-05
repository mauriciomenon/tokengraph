import Foundation
import os
import Testing
@testable import TokenGraphCore

extension RefreshTests {
    @Test @MainActor func historicoRecuperadoAtualizaTelaMesmoComCacheReutilizado() async {
        enum Failure: Error { case history }
        let reads = OSAllocatedUnfairLock(initialState: 0)
        let old = snapshot()
        let recovered = [event(.hermes)]
        var injected = refreshIO()
        injected.loadCache = { old }
        injected.history = { _ in
            let count = reads.withLock {
                $0 += 1; return $0
            }
            if count == 1 { throw Failure.history }
            return recovered
        }
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        store.refreshIO = injected
        await store.bootstrap()
        #expect(store.loadedFromCache)
        #expect(store.events == recovered)
        #expect(store.statuses.contains { $0.tool == .hermes && $0.eventCount == 1 })
        #expect(store.snapshotReadError == nil)
        #expect(store.lastError == nil)
        #expect(reads.withLock { $0 } == 2)
        let redraw = store.redrawToken
        await store.refreshFromDisk(force: false)
        #expect(store.events == recovered)
        #expect(store.redrawToken == redraw)
        #expect(reads.withLock { $0 } == 2)
    }

    @Test(arguments: [false, true]) @MainActor
    func falhaPersistenteDoHistoricoMantemAvisoENovasTentativas(comAvisoDoArquivo: Bool) async {
        enum Failure: Error { case history }
        let reads = OSAllocatedUnfairLock(initialState: 0)
        let old = snapshot()
        var injected = refreshIO()
        injected.loadCache = { old }
        injected.archiveWarnings = { comAvisoDoArquivo ? ["Aviso do arquivo"] : [] }
        injected.history = { _ in
            reads.withLock { $0 += 1 }
            throw Failure.history
        }
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        store.refreshIO = injected
        await store.bootstrap()
        #expect(store.events == old.events)
        #expect(store.snapshotReadError?.contains("historico") == true)
        #expect(store.lastError?.contains("historico") == true)
        if comAvisoDoArquivo { #expect(store.lastError?.contains("Aviso do arquivo") == true) }
        await store.refreshFromDisk(force: false)
        #expect(store.snapshotReadError?.contains("historico") == true)
        #expect(store.lastError?.contains("historico") == true)
        #expect(reads.withLock { $0 } == 3)
        #expect(store.events == old.events)
    }
}
