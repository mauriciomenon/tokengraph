import Foundation
import os
import Testing
@testable import TokenGraphCore

extension RefreshTests {
    @Test @MainActor func pedidoRemotoDuranteBootstrapRodaSemForcarOutrasFontes() async {
        let entered = DispatchSemaphore(value: 0)
        let release = DispatchSemaphore(value: 0)
        let calls = OSAllocatedUnfairLock(initialState: [(ToolID, Bool)]())
        let old = snapshot()
        var injectedIO = refreshIO()
        injectedIO.loadCache = {
            entered.signal()
            #expect(release.wait(timeout: .now() + 5) == .success)
            return old
        }
        injectedIO.load = { tool, _, _, force, _ in
            calls.withLock { $0.append((tool, force)) }
            return UsageLoadResult(events: [], status: ToolStatus(tool: tool, available: false, eventCount: 0))
        }
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        store.refreshIO = injectedIO
        let opening = Task { await store.bootstrap() }
        let started = await withCheckedContinuation { continuation in
            DispatchQueue.global().async {
                continuation.resume(returning: entered.wait(timeout: .now() + 5) == .success)
            }
        }
        #expect(started)
        await store.refreshFromDisk(force: false, refreshRemote: true)
        release.signal()
        await opening.value
        #expect(calls.withLock { $0.map(\.0) } == [.cursor])
        #expect(calls.withLock { $0.allSatisfy { $0.0 == .cursor && $0.1 } })
        #expect(!store.pendingForcedRefresh && !store.pendingRemoteRefresh)
    }

    @Test(arguments: [false, true]) @MainActor func cancelarRecargaParaAntesDaProximaFonteEGravacao(explicito: Bool)
        async {
        let entered = DispatchSemaphore(value: 0)
        let release = DispatchSemaphore(value: 0)
        let calls = OSAllocatedUnfairLock(initialState: 0)
        let saves = OSAllocatedUnfairLock(initialState: 0)
        var injectedIO = refreshIO()
        injectedIO.save = { _ in saves.withLock { $0 += 1 } }
        injectedIO.load = { tool, _, _, _, _ in
            calls.withLock { $0 += 1 }
            entered.signal()
            #expect(release.wait(timeout: .now() + 5) == .success)
            return UsageLoadResult(events: [], status: ToolStatus(tool: tool, available: false, eventCount: 0))
        }
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        store.events = [event(.claude)]
        store.refreshIO = injectedIO
        let refresh = Task { await store.refreshFromDisk(force: true) }
        let started = await withCheckedContinuation { continuation in
            DispatchQueue.global().async {
                continuation.resume(returning: entered.wait(timeout: .now() + 5) == .success)
            }
        }
        #expect(started)
        if explicito { store.cancelRefresh() } else { refresh.cancel() }
        release.signal()
        await refresh.value
        #expect(calls.withLock { $0 } == 1)
        #expect(saves.withLock { $0 } == 0)
        #expect(store.events == [event(.claude)])
        #expect(store.lastError == nil)
        #expect(!store.isRefreshingDisk)
    }

    @Test(arguments: [false, true]) @MainActor func taskDaJanelaEControleDeCancelamentoDoStore(cancelar: Bool) async {
        let entered = DispatchSemaphore(value: 0)
        let release = DispatchSemaphore(value: 0)
        let saves = OSAllocatedUnfairLock(initialState: 0)
        var injectedIO = refreshIO()
        injectedIO.loadCache = {
            entered.signal()
            #expect(release.wait(timeout: .now() + 5) == .success)
            return nil
        }
        injectedIO.save = { _ in saves.withLock { $0 += 1 } }
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        store.refreshIO = injectedIO
        let window = Task { store.startBackgroundRefresh() }
        await window.value
        let started = await withCheckedContinuation { continuation in
            DispatchQueue.global().async {
                continuation.resume(returning: entered.wait(timeout: .now() + 5) == .success)
            }
        }
        #expect(started)
        window.cancel()
        let importing = store.bootstrapTask
        #expect(importing != nil)
        store.startBackgroundRefresh()
        if cancelar { store.cancelRefresh() }
        release.signal()
        await importing?.value
        #expect(saves.withLock { $0 } == (cancelar ? 0 : 1))
        #expect(store.bootstrapTask == nil)
    }

    @Test @MainActor func historicoExibidoNaoAlteraIndiceDasFontesAtuais() async {
        let old = snapshot()
        let archived = [event(.agy)] + old.events
        var injectedIO = refreshIO()
        injectedIO.loadCache = { old }
        injectedIO.history = { _ in archived }
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        store.refreshIO = injectedIO
        await store.bootstrap()
        #expect(store.events == archived)
        #expect(store.diskSnapshot?.events == old.events)
        #expect(store.diskSnapshot?.fileRanges == old.fileRanges)
    }

    @Test @MainActor func falhaDoHistoricoPreservaEventosERegistraErro() async {
        enum Failure: Error { case history }
        var injectedIO = refreshIO()
        injectedIO.history = { _ in throw Failure.history }
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        store.events = [event(.agy)]
        store.refreshIO = injectedIO
        await store.refreshFromDisk(force: true)
        #expect(store.events == [event(.agy)])
        #expect(store.lastError?.contains("historico") == true)
    }

    @Test func statusComSomaExcessivaNaoEncerraProcesso() {
        let events = [
            TokenEvent(date: now, tool: .codex, input: Int.max, output: 0, total: Int.max),
            event(.codex)
        ]
        let status = UsageStore.makeStatuses(from: events).first { $0.tool == .codex }
        #expect(status?.input == Int.max)
        #expect(status?.total == Int.max)
        #expect(status?.warning != nil)
    }
}
