import Foundation
import os
import Testing
@testable import TokenGraphCore

extension RefreshTests {
    @Test func historicoDeReconciliacaoLidoUmaVezEEncaminhadoAosLeitores() {
        let archived = [event(.dsh)]
        let reads = OSAllocatedUnfairLock(initialState: 0)
        let calls = OSAllocatedUnfairLock(initialState: 0)
        var injectedIO = refreshIO()
        injectedIO.reconciliationHistory = {
            reads.withLock { $0 += 1 }; return archived
        }
        injectedIO.load = { tool, _, _, _, _ in
            Issue.record("O passe historico deve usar o leitor de seis argumentos")
            return UsageLoadResult(events: [], status: ToolStatus(tool: tool, available: false, eventCount: 0))
        }
        injectedIO.loadHistorical = { tool, _, _, _, _, historical in
            // So as ferramentas que reconciliam recebem o historico; as outras nao pagam a leitura.
            #expect(historical == (UsageRefresh.reconciledTools.contains(tool) ? archived : []))
            calls.withLock { $0 += 1 }
            return UsageLoadResult(events: [], status: ToolStatus(tool: tool, available: false, eventCount: 0))
        }
        _ = UsageRefresh.run(
            previous: snapshot(), stamps: [:], force: true, refreshRemote: false, now: now, io: injectedIO)
        #expect(reads.withLock { $0 } == 1)
        // Recarga forcada local nao relê o Cursor ja lido (vai a rede): os demais, todos.
        #expect(calls.withLock { $0 } == ToolID.allCases.count - 1)
    }

    @Test @MainActor func falhaDoHistoricoDeReconciliacaoPreservaCacheEPermiteNovaTentativa() async {
        enum Failure: Error { case history }
        let saves = OSAllocatedUnfairLock(initialState: 0)
        let old = snapshot()
        var injectedIO = refreshIO()
        injectedIO.loadCache = { old }
        injectedIO.save = { _ in saves.withLock { $0 += 1 } }
        injectedIO.reconciliationHistory = { throw Failure.history }
        injectedIO.loadHistorical = { tool, _, _, _, _, _ in
            UsageLoadResult(events: [], status: ToolStatus(tool: tool, available: false, eventCount: 0))
        }
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        store.refreshIO = injectedIO
        await store.bootstrap()
        await store.refreshFromDisk(force: true)
        #expect(store.diskSnapshot?.events == old.events)
        #expect(store.diskSnapshot?.stamps == old.stamps)
        #expect(store.diskSnapshot?.savedAt == old.savedAt)
        #expect(store.events == old.events)
        #expect(saves.withLock { $0 } == 0)
        #expect(store.lastError?.contains("historico") == true)
        store.refreshIO.reconciliationHistory = { [] }
        await store.refreshFromDisk(force: true)
        #expect(saves.withLock { $0 } == 1)
        #expect(store.lastError == nil)
    }

    @Test @MainActor func novoPedidoAposCancelamentoRetomaImportacao() async {
        let saves = OSAllocatedUnfairLock(initialState: 0)
        var injectedIO = refreshIO()
        injectedIO.save = { _ in saves.withLock { $0 += 1 } }
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        store.refreshIO = injectedIO
        store.cancelRefresh()
        await store.refreshFromDisk(force: true)
        #expect(saves.withLock { $0 } == 1)
        #expect(!store.refreshCancellationRequested)
        #expect(!store.isRefreshingDisk)
    }

    @Test @MainActor func recargaNaoOcultaFalhaDeGravacaoDasPreferencias() async {
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        store.refreshIO = refreshIO()
        store.settingsWriteError = "Falha ao gravar preferencias: conflito"
        await store.refreshFromDisk(force: true)
        #expect(store.lastError == store.settingsWriteError)
    }
}
