import Foundation
import os
import Testing
@testable import TokenGraphCore

extension RefreshTests {
    @Test @MainActor func falhaNaAberturaDoArquivoProtegeGravacaoEPermiteNovaTentativa() async {
        enum Falha: Error { case leitura }
        let calls = OSAllocatedUnfairLock(initialState: (reads: 0, scans: 0, saves: 0))
        let old = snapshot()
        var injectedIO = refreshIO()
        injectedIO.loadCache = {
            let read = calls.withLock { state in
                state.reads += 1; return state.reads
            }
            if read == 1 { throw Falha.leitura }
            return old
        }
        injectedIO.stamps = { _ in
            calls.withLock { $0.scans += 1 }; return .empty
        }
        injectedIO.save = { _ in calls.withLock { $0.saves += 1 } }
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        store.refreshIO = injectedIO
        await store.bootstrap()
        #expect(calls.withLock { $0.scans } == 0)
        #expect(calls.withLock { $0.saves } == 0)
        #expect(store.lastError?.contains("Falha ao carregar arquivo de uso") == true)
        #expect(store.diskSnapshot == nil)
        #expect(!store.didLoadSnapshot)
        await store.refreshFromDisk(force: true)
        #expect(calls.withLock { $0.reads } == 2)
        #expect(calls.withLock { $0.scans } == 1)
        #expect(calls.withLock { $0.saves } == 1)
        #expect(store.didLoadSnapshot)
        #expect(store.lastError == nil)
    }

    @Test @MainActor func avisoDeRepresentacaoLegadaContinuaVisivelAposRecarga() async {
        let old = snapshot()
        var injectedIO = refreshIO()
        injectedIO.loadCache = { old }
        injectedIO.archiveWarnings = { ["Legado preservado fora dos totais; cobertura nao demonstrada."] }
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        store.refreshIO = injectedIO
        await store.bootstrap()
        #expect(store.lastError?.contains("cobertura nao demonstrada") == true)
        await store.refreshFromDisk(force: false)
        #expect(store.lastError?.contains("cobertura nao demonstrada") == true)
        #expect(store.events == old.events)
    }

    @Test @MainActor func bootstrapDecodesOnceAndKeepsMemoryAfterSaveFailure() async {
        enum Failure: Error { case save }
        let reads = OSAllocatedUnfairLock(initialState: 0)
        let calls = OSAllocatedUnfairLock(initialState: 0)
        let old = snapshot()
        let fresh = [event(.codex)]
        var refreshIO = refreshIO()
        refreshIO.loadCache = {
            reads.withLock { $0 += 1 }; return old
        }
        refreshIO.save = { _ in throw Failure.save }
        refreshIO.load = { tool, _, _, _, _ in
            if tool == .codex {
                let count = calls.withLock {
                    $0 += 1; return $0
                }
                if count == 1 {
                    return UsageLoadResult(
                        events: fresh,
                        status: ToolStatus(tool: tool, available: true, eventCount: 1),
                        fileRanges: ["fresh": 0..<1]
                    )
                }
            }
            return UsageLoadResult(
                events: [],
                status: ToolStatus(tool: tool, available: false, eventCount: 0, warning: "falha"),
                fileRanges: [:]
            )
        }
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        store.refreshIO = refreshIO
        await store.bootstrap()
        await store.refreshFromDisk(force: true)
        #expect(store.lastError != nil)
        await store.refreshFromDisk(force: true)
        #expect(reads.withLock { $0 } == 1)
        #expect(store.events.filter { $0.tool == .codex }.count == 1)
    }

    @Test @MainActor func falhaDeGravacaoRetentaCacheSemRelerFontesEAtualizaHistorico() async {
        enum Failure: Error { case save }
        let old = snapshot()
        let fresh = [event(.codex)]
        let saves = OSAllocatedUnfairLock(initialState: 0)
        let loads = OSAllocatedUnfairLock(initialState: 0)
        let persistedEvents = OSAllocatedUnfairLock(initialState: old.events)
        var injected = refreshIO()
        injected.loadCache = { old }
        injected.history = { _ in persistedEvents.withLock { $0 } }
        injected.save = { snapshot in
            let attempt = saves.withLock {
                $0 += 1; return $0
            }
            if attempt == 1 { throw Failure.save }
            persistedEvents.withLock { $0 = snapshot.events }
        }
        injected.load = { tool, _, _, _, _ in
            loads.withLock { $0 += 1 }
            return UsageLoadResult(
                events: tool == .codex ? fresh : [],
                status: ToolStatus(tool: tool, available: true, eventCount: tool == .codex ? 1 : 0),
                fileRanges: tool == .codex ? ["fresh": 0..<1] : [:]
            )
        }
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        store.refreshIO = injected
        await store.bootstrap()
        await store.refreshFromDisk(force: true)
        #expect(store.lastError != nil)
        #expect(store.diskSnapshot?.events == old.events)
        #expect(store.unpersistedSnapshot?.events.filter { $0.tool != .cursor } == fresh)
        #expect(store.events == old.events)
        let loadsBeforeRetry = loads.withLock { $0 }
        await store.refreshFromDisk(force: false)
        #expect(saves.withLock { $0 } == 2)
        #expect(loads.withLock { $0 } == loadsBeforeRetry)
        #expect(store.diskSnapshot?.events.filter { $0.tool != .cursor } == fresh)
        #expect(store.unpersistedSnapshot == nil)
        #expect(store.events.filter { $0.tool != .cursor } == fresh)
        // Recarga forcada local preserva o Cursor ja lido em vez de ir a rede.
        #expect(store.events.filter { $0.tool == .cursor } == old.events.filter { $0.tool == .cursor })
        #expect(store.loadedFromCache)
        #expect(store.lastError == nil)
    }

    @Test func indexValidationRejectsOverlapWrongToolAndMissingCoverage() throws {
        let old = snapshot()
        for ranges in [["a": 1..<3, "b": 2..<3], ["a": 0..<2], ["a": 1..<2], ["a": -1..<1]] {
            var bad = old
            bad.fileRanges = ranges
            #expect(!bad.hasValidFileRanges)
        }
        let decoded = try JSONDecoder().decode(UsageSnapshot.self, from: JSONEncoder().encode(old))
        #expect(decoded.fileRanges == old.fileRanges)
        #expect(decoded.hasValidFileRanges)
        var legacy = old
        legacy.fileRanges = nil
        #expect(legacy.hasValidFileRanges)
    }
    @Test func missingIndexForcesFirstCodexLoad() {
        var old = snapshot()
        old.fileRanges = nil
        let calls = OSAllocatedUnfairLock(initialState: [ToolID]())
        var refreshIO = refreshIO()
        refreshIO.load = { tool, _, _, force, _ in
            calls.withLock { $0.append(tool) }
            #expect(force)
            return UsageLoadResult(
                events: [],
                status: ToolStatus(tool: tool, available: false, eventCount: 0),
                fileRanges: [:]
            )
        }
        let result = UsageRefresh.run(
            previous: old, stamps: [:], force: false,
            refreshRemote: false, now: now, io: refreshIO)
        #expect(calls.withLock { $0 } == [.codex])
        #expect(result.snapshot.fileRanges == [:])
    }

    @Test @MainActor func bootstrapGuardCoversCacheRead() async {
        let entered = DispatchSemaphore(value: 0)
        let release = DispatchSemaphore(value: 0)
        let reads = OSAllocatedUnfairLock(initialState: 0)
        let old = snapshot()
        var refreshIO = refreshIO()
        refreshIO.loadCache = {
            reads.withLock { $0 += 1 }
            entered.signal()
            #expect(release.wait(timeout: .now() + 5) == .success)
            return old
        }
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        store.refreshIO = refreshIO
        let task = Task { await store.bootstrap() }
        let started = await withCheckedContinuation { continuation in
            DispatchQueue.global().async {
                continuation.resume(returning: entered.wait(timeout: .now() + 5) == .success)
            }
        }
        #expect(started)
        #expect(store.isRefreshingDisk)
        await store.refreshFromDisk(force: true)
        release.signal()
        await task.value
        #expect(reads.withLock { $0 } == 1)
        #expect(!store.isRefreshingDisk)
    }

    @Test @MainActor func stampFailurePreservesMemoryAndDoesNotSave() async {
        enum Failure: Error { case scan }
        let old = snapshot()
        var refreshIO = refreshIO()
        refreshIO.loadCache = { old }
        refreshIO.stamps = { _ in throw Failure.scan }
        refreshIO.save = { _ in Issue.record("Falha de scan nao deve gravar cache") }
        refreshIO.load = { tool, _, _, _, _ in
            Issue.record("Falha de scan nao deve carregar fontes")
            return UsageLoadResult(
                events: [],
                status: ToolStatus(tool: tool, available: false, eventCount: 0),
                fileRanges: [:]
            )
        }
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        store.refreshIO = refreshIO
        await store.bootstrap()
        #expect(store.events == old.events)
        #expect(store.lastError?.contains("verificar fontes") == true)
    }

    @Test func forcedCodexFailureRequiresReparseBeforeClearingWarning() {
        let old = snapshot()
        let attempts = OSAllocatedUnfairLock(initialState: 0)
        let replacement = [event(.codex)]
        var refreshIO = refreshIO()
        refreshIO.load = { tool, _, _, force, _ in
            if tool == .codex {
                #expect(force)
                let attempt = attempts.withLock {
                    $0 += 1; return $0
                }
                if attempt < 3 {
                    return UsageLoadResult(
                        events: [],
                        status: ToolStatus(tool: tool, available: false, eventCount: 0, warning: "fonte indisponivel"),
                        fileRanges: [:]
                    )
                }
                return UsageLoadResult(
                    events: replacement,
                    status: ToolStatus(tool: tool, available: true, eventCount: 1),
                    fileRanges: ["new": 0..<1]
                )
            }
            return UsageLoadResult(
                events: [],
                status: ToolStatus(tool: tool, available: false, eventCount: 0),
                fileRanges: [:]
            )
        }
        let first = UsageRefresh.run(
            previous: old, stamps: old.stamps, force: true,
            refreshRemote: false, now: now, io: refreshIO)
        let second = UsageRefresh.run(
            previous: first.snapshot, stamps: old.stamps, force: false,
            refreshRemote: false, now: now, io: refreshIO)
        #expect(second.snapshot.events.filter { $0.tool != .cursor } == old.events.filter { $0.tool == .codex })
        #expect(second.snapshot.events.filter { $0.tool == .cursor } == old.events.filter { $0.tool == .cursor })
        #expect(second.snapshot.hasValidFileRanges)
        #expect(second.snapshot.failedTools == ["codex"])
        #expect(second.snapshot.statuses?.first { $0.tool == .codex }?.warning != nil)
        let third = UsageRefresh.run(
            previous: second.snapshot, stamps: old.stamps, force: false,
            refreshRemote: false, now: now, io: refreshIO)
        #expect(attempts.withLock { $0 } == 3)
        #expect(third.snapshot.events.filter { $0.tool != .cursor } == replacement)
        #expect(third.snapshot.events.filter { $0.tool == .cursor } == old.events.filter { $0.tool == .cursor })
        #expect(third.snapshot.failedTools.isEmpty)
        #expect(third.snapshot.statuses?.first { $0.tool == .codex }?.warning == nil)
    }

    @Test func oldVersionRangesAreDiscardedWhileFailedEventsSurvive() {
        var old = snapshot()
        old.version = UsageSnapshot.currentVersion - 1
        let attempts = OSAllocatedUnfairLock(initialState: 0)
        var refreshIO = refreshIO()
        refreshIO.load = { tool, previous, _, force, _ in
            if tool == .codex {
                #expect(force)
                #expect(previous?.fileRanges == nil)
                attempts.withLock { $0 += 1 }
            }
            return UsageLoadResult(
                events: [],
                status: ToolStatus(tool: tool, available: false, eventCount: 0, warning: "falha"),
                fileRanges: [:]
            )
        }
        let first = UsageRefresh.run(
            previous: old, stamps: old.stamps, force: false,
            refreshRemote: false, now: now, io: refreshIO)
        #expect(first.snapshot.events == old.events)
        #expect(first.snapshot.version == UsageSnapshot.currentVersion)
        #expect(first.snapshot.fileRanges == nil)
        let second = UsageRefresh.run(
            previous: first.snapshot, stamps: old.stamps, force: false,
            refreshRemote: false, now: now, io: refreshIO)
        #expect(second.snapshot.events == old.events)
        #expect(second.snapshot.fileRanges == nil)
        #expect(second.snapshot.failedTools.contains("codex"))
        #expect(attempts.withLock { $0 } == 2)
    }

}
