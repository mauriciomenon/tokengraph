import Foundation
import os
import Testing
@testable import TokenGraphCore

/// Serializada: varios testes travam o `loadCache` com semaforo numa thread do pool cooperativo; em
/// paralelo eles esgotavam o pool e o proprio teste nao conseguia liberar o semaforo a tempo (falha
/// intermitente em `taskDaJanelaEControleDeCancelamentoDoStore`, `bootstrapGuardCoversCacheRead` e outros).
@Suite(.serialized)
struct RefreshTests {
    @Test @MainActor func preferenciasSobrevivemInicializacaoPeloCache() async {
        let settings = AppSettings(defaultColorMode: .ice, defaultBestFit: true, hideZeroTools: false)
        let store = UsageStore(settings: settings, installedTools: [])
        var injected = refreshIO()
        let cached = snapshot()
        injected.loadCache = { cached }
        store.refreshIO = injected
        await store.bootstrap()
        #expect(store.panels.count == ChartKind.allCases.count)
        #expect(store.panels.allSatisfy { $0.colorMode == .ice && $0.bestFit && !$0.hideZeroTools })
        store.panels[0].colorMode = .fire
        store.panels[0].hideZeroTools = true
        await store.refreshFromDisk(force: false)
        #expect(store.panels[0].colorMode == .fire)
        #expect(store.panels[0].hideZeroTools)
    }

    @Test @MainActor func activeEventsShareStorageAndKeepFilterAcrossPeriodChanges() {
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        store.events = [event(.codex), event(.claude)]
        let events = store.events
        let active = store.activeEvents
        events.withUnsafeBufferPointer { source in
            active.withUnsafeBufferPointer { result in
                #expect(source.baseAddress == result.baseAddress)
            }
        }
        store.settings.disabledTools = ["claude"]
        let filtered = store.activeEvents
        #expect(filtered == [event(.codex)])
        store.applyPreset(.last24h)
        store.customFrom = now.addingTimeInterval(-60)
        store.customTo = now.addingTimeInterval(60)
        store.settings.enabledTools = ["codex"]
        let afterPeriod = store.activeEvents
        #expect(filtered == afterPeriod)
        // A escolha explicita invalida o cache; leituras seguintes reutilizam a nova copia.
        store.activeEvents.withUnsafeBufferPointer { before in
            afterPeriod.withUnsafeBufferPointer { after in
                #expect(before.baseAddress == after.baseAddress)
            }
        }
        #expect(store.periodTotals.total == 2)
        store.customTo = now.addingTimeInterval(-1)
        #expect(store.periodTotals.total == 0)
        store.settings.disabledTools = ["codex"]
        #expect(store.activeEvents == [event(.claude)])
        store.events = [event(.cursor)]
        #expect(store.activeEvents == [event(.cursor)])
        store.settings.disabledTools = []
        #expect(store.activeEvents == store.events)
        store.events = []
        #expect(store.activeEvents.isEmpty)
    }

    @Test @MainActor func cachedRefreshKeepsFilteredStorage() async {
        let old = snapshot()
        var refreshIO = refreshIO()
        refreshIO.loadCache = { old }
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        store.refreshIO = refreshIO
        await store.bootstrap()
        store.settings.disabledTools = ["claude"]
        let beforeRefresh = store.activeEvents
        await store.refreshFromDisk(force: false)
        let afterRefresh = store.activeEvents
        #expect(store.loadedFromCache)
        #expect(beforeRefresh == afterRefresh)
        beforeRefresh.withUnsafeBufferPointer { before in
            afterRefresh.withUnsafeBufferPointer { after in
                #expect(before.baseAddress == after.baseAddress)
            }
        }
    }

    let now = Date(timeIntervalSince1970: 1_800_000_000)

    func event(_ tool: ToolID) -> TokenEvent {
        TokenEvent(date: now, tool: tool, model: "test", input: 1, output: 1, cache: 0, total: 2)
    }

    func snapshot() -> UsageSnapshot {
        let events = [event(.claude), event(.codex), event(.codex), event(.cursor)]
        return UsageSnapshot(
            savedAt: now, stamps: [:], events: events,
            statuses: ToolID.allCases.map { tool in
                ToolStatus(tool: tool, available: true, eventCount: events.filter { $0.tool == tool }.count)
            }, fileRanges: ["a": 1..<2, "b": 2..<3, "empty": 3..<3])
    }

    func refreshIO() -> UsageRefreshIO {
        UsageRefreshIO(
            loadCache: { nil }, stamps: { _ in .empty }, save: { _ in }, size: { 0 },
            load: { tool, _, _, _, _ in
                UsageLoadResult(
                    events: [],
                    status: ToolStatus(tool: tool, available: false, eventCount: 0),
                    fileRanges: [:]
                )
            })
    }

    @Test func remoteRefreshLoadsOnlyCursorAndKeepsIndex() {
        let calls = OSAllocatedUnfairLock(initialState: [ToolID]())
        var refreshIO = refreshIO()
        refreshIO.load = { tool, _, _, force, _ in
            calls.withLock { $0.append(tool) }
            #expect(force)
            return UsageLoadResult(
                events: [],
                status: ToolStatus(tool: tool, available: true, eventCount: 0),
                fileRanges: [:]
            )
        }
        let result = UsageRefresh.run(
            previous: snapshot(), stamps: [:], force: false,
            refreshRemote: true, now: now, io: refreshIO)
        #expect(calls.withLock { $0 } == [.cursor])
        #expect(result.snapshot.fileRanges == snapshot().fileRanges)
        #expect(result.snapshot.events.count == 3)
    }

    @Test func reusedAndFailedCodexRangesRebaseAfterEarlierToolGrows() {
        for fails in [false, true] {
            var old = snapshot()
            old.failedTools = fails ? ["claude", "codex"] : ["claude"]
            let replacement = [event(.claude), event(.claude)]
            var refreshIO = refreshIO()
            refreshIO.load = { tool, _, _, _, _ in
                if tool == .claude {
                    return UsageLoadResult(
                        events: replacement,
                        status: ToolStatus(tool: tool, available: true, eventCount: 2),
                        fileRanges: [:]
                    )
                }
                return UsageLoadResult(
                    events: [],
                    status: ToolStatus(tool: tool, available: false, eventCount: 0, warning: "falha teste"),
                    fileRanges: [:]
                )
            }
            let result = UsageRefresh.run(
                previous: old, stamps: [:], force: false,
                refreshRemote: false, now: now, io: refreshIO)
            #expect(result.snapshot.fileRanges == ["a": 2..<3, "b": 3..<4, "empty": 4..<4])
            #expect(result.snapshot.hasValidFileRanges)
            #expect(result.snapshot.events.count == 5)
            #expect(result.snapshot.failedTools.contains("codex") == fails)
        }
    }

    @Test func falhaSemDadoAnteriorNaoAlegaPreservacao() {
        var refreshIO = refreshIO()
        refreshIO.load = { tool, _, _, _, _ in
            UsageLoadResult(
                events: [],
                status: ToolStatus(tool: tool, available: false, eventCount: 0, warning: "falha teste"),
                fileRanges: [:]
            )
        }
        let old = snapshot()  // claude tem eventos no cache; kimi nao tem span
        let result = UsageRefresh.run(
            previous: old, stamps: [:], force: true,
            refreshRemote: false, now: now, io: refreshIO)
        let statuses = result.snapshot.statuses ?? []
        #expect(statuses.first { $0.tool == .kimi }?.warning == "falha teste")
        #expect(statuses.first { $0.tool == .claude }?.warning == "Dados anteriores preservados: falha teste")
    }

    @Test func relativeRangesShiftAndRemoteFailureDoesNotRenewTTL() {
        let codex = [event(.codex)]
        var refreshIO = refreshIO()
        refreshIO.load = { tool, _, _, _, _ in
            if tool == .codex {
                return UsageLoadResult(
                    events: codex,
                    status: ToolStatus(tool: tool, available: true, eventCount: 1),
                    fileRanges: ["new": 0..<1]
                )
            }
            return UsageLoadResult(
                events: [],
                status: ToolStatus(tool: tool, available: false, eventCount: 0, warning: "falha"),
                fileRanges: [:]
            )
        }
        let old = snapshot()
        let result = UsageRefresh.run(
            previous: old, stamps: [:], force: true,
            refreshRemote: true, now: now.addingTimeInterval(10), io: refreshIO)
        #expect(result.snapshot.fileRanges == ["new": 1..<2])
        #expect(result.snapshot.events.last?.tool == .cursor)
        #expect(result.snapshot.statuses?.first { $0.tool == .cursor }?.warning != nil)
    }

    @Test func corruptIndexIsReportedAndNeverPassedToLoader() {
        var old = snapshot()
        old.fileRanges = ["bad": 0..<100]
        let calls = OSAllocatedUnfairLock(initialState: [ToolID]())
        var refreshIO = refreshIO()
        refreshIO.load = { tool, previous, _, force, _ in
            calls.withLock { $0.append(tool) }
            #expect(previous?.fileRanges == nil)
            #expect(force)
            return UsageLoadResult(
                events: [],
                status: ToolStatus(tool: tool, available: true, eventCount: 0),
                fileRanges: [:]
            )
        }
        let result = UsageRefresh.run(
            previous: old, stamps: [:], force: false,
            refreshRemote: false, now: now, io: refreshIO)
        #expect(calls.withLock { $0 } == [.codex])
        #expect(result.cacheError?.contains("invalido") == true)
        #expect(result.snapshot.hasValidFileRanges)
    }

}
