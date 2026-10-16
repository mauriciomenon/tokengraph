import Foundation
import os
import Testing
@testable import TokenGraphCore

/// Reuso no mesmo processo: a segunda recarga com fontes iguais nao pode chamar o loader.
struct RefreshReuseInProcessTests {
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    /// Ferramentas do relato (releitura indevida na recarga automatica).
    let tracked: Set<ToolID> = [.zcode, .opencode, .hermes, .devin]

    func event(_ tool: ToolID) -> TokenEvent {
        TokenEvent(date: now, tool: tool, model: "test", input: 1, output: 1, cache: 0, total: 2)
    }

    func baseIO(_ calls: OSAllocatedUnfairLock<[ToolID]>) -> UsageRefreshIO {
        UsageRefreshIO(
            loadCache: { nil }, stamps: { _ in .empty }, save: { _ in }, size: { 0 },
            load: { tool, _, _, _, _ in
                calls.withLock { $0.append(tool) }
                return UsageLoadResult(
                    events: [
                        TokenEvent(
                            date: self.now, tool: tool, model: "x", input: 1, output: 1, cache: 0,
                            total: 2)
                    ],
                    status: ToolStatus(tool: tool, available: true, eventCount: 1),
                    fileRanges: tool == .codex ? ["codex-a": 0..<1] : [:]
                )
            })
    }

    /// Snapshot no formato tipico do descritor em disco (sem fileRanges obriga passe por ferramenta).
    func diskLikeSnapshot(stamps: [String: FileStamp], warningOn: ToolID? = nil) -> UsageSnapshot {
        let events = tracked.sorted { $0.rawValue < $1.rawValue }.map(event)
            + [event(.codex), event(.claude)]
        var snap = UsageSnapshot(
            savedAt: now, stamps: stamps, events: events,
            statuses: ToolID.allCases.map { tool in
                ToolStatus(
                    tool: tool, available: true,
                    eventCount: events.filter { $0.tool == tool }.count,
                    warning: tool == warningOn ? "aviso antigo na UI" : nil)
            },
            cursorSavedAt: now,
            fileRanges: nil)
        snap.devinRows = [
            "1": "abcd|0|s:m1",
            "\u{1F}marks": "1|1|\(now.timeIntervalSince1970)",
            "\u{1F}fp:v": "1",
            "\u{1F}fp:0": "1:1"
        ]
        return snap
    }

    func trackedCalls(in calls: OSAllocatedUnfairLock<[ToolID]>) -> [ToolID] {
        calls.withLock { $0.filter { tracked.contains($0) } }
    }

    @Test func segundaRecargaComFontesIguaisNaoChamaLoader() {
        let stamps: [String: FileStamp] = [:]
        let previous = diskLikeSnapshot(stamps: stamps)
        let calls = OSAllocatedUnfairLock(initialState: [ToolID]())
        let refreshIO = baseIO(calls)

        let first = UsageRefresh.run(
            previous: previous, stamps: stamps, force: false,
            refreshRemote: false, now: now, io: refreshIO)
        #expect(
            trackedCalls(in: calls).isEmpty,
            "1a deveria reusar as rastreadas; chamou \(trackedCalls(in: calls))")

        calls.withLock { $0.removeAll() }
        let second = UsageRefresh.run(
            previous: first.snapshot, stamps: first.snapshot.stamps, force: false,
            refreshRemote: false, now: now.addingTimeInterval(60), io: refreshIO)
        let loaded = trackedCalls(in: calls)
        #expect(loaded.isEmpty, "2a com fontes iguais nao pode chamar loader; chamou \(loaded)")
        #expect(second.snapshot.devinRows == first.snapshot.devinRows)
        #expect(second.snapshot.devinReaderVersion == DevinLoader.readerVersion)
        #expect(second.snapshot.readerVersions == UsageSnapshot.currentReaderVersions)
    }

    @Test func statusComAvisoMasSemFailedNaoSujaFailedToolsNoReuso() {
        // Status com warning e failedTools vazio: o reuso nao pode promover o aviso
        // a falha e invalidar a proxima recarga.
        let stamps: [String: FileStamp] = [:]
        let previous = diskLikeSnapshot(stamps: stamps, warningOn: .zcode)
        #expect(previous.failedTools.isEmpty)
        #expect(UsageCache.canReuseTool(.zcode, snapshot: previous, stamps: stamps, now: now))

        let calls = OSAllocatedUnfairLock(initialState: [ToolID]())
        let refreshIO = baseIO(calls)
        let first = UsageRefresh.run(
            previous: previous, stamps: stamps, force: false,
            refreshRemote: false, now: now, io: refreshIO)

        #expect(!first.snapshot.failedTools.contains(ToolID.zcode.rawValue))
        #expect(first.snapshot.statuses?.first { $0.tool == .zcode }?.warning == nil)
        #expect(UsageCache.canReuseTool(.zcode, snapshot: first.snapshot, stamps: stamps, now: now))

        calls.withLock { $0.removeAll() }
        _ = UsageRefresh.run(
            previous: first.snapshot, stamps: stamps, force: false,
            refreshRemote: false, now: now.addingTimeInterval(60), io: refreshIO)
        #expect(
            calls.withLock { !$0.contains(.zcode) },
            "zcode relido apos reuso com aviso de status; failed=\(first.snapshot.failedTools)")
    }

    @Test func snapshotAposRebuildPreservaMetadadosDeReusoComoNoDisco() throws {
        let stamps: [String: FileStamp] = [:]
        let previous = diskLikeSnapshot(stamps: stamps)
        let calls = OSAllocatedUnfairLock(initialState: [ToolID]())
        let refreshIO = baseIO(calls)
        let rebuilt = UsageRefresh.run(
            previous: previous, stamps: stamps, force: false,
            refreshRemote: false, now: now, io: refreshIO).snapshot

        var descriptor = rebuilt
        descriptor.events = []
        descriptor.activeEventCount = rebuilt.events.count
        let encoder = JSONEncoder()
        let decoder = JSONDecoder()
        var asDisk = try decoder.decode(UsageSnapshot.self, from: encoder.encode(descriptor))
        asDisk.events = rebuilt.events

        #expect(rebuilt.devinRows == previous.devinRows)
        #expect(rebuilt.devinReaderVersion == DevinLoader.readerVersion)
        #expect(rebuilt.readerVersions == UsageSnapshot.currentReaderVersions)
        #expect(asDisk.devinRows == rebuilt.devinRows)
        #expect(asDisk.devinReaderVersion == rebuilt.devinReaderVersion)
        #expect(UsageCache.canReuseTool(.zcode, snapshot: rebuilt, stamps: stamps, now: now))
        #expect(UsageCache.canReuseTool(.zcode, snapshot: asDisk, stamps: stamps, now: now))
        #expect(UsageCache.canReuseTool(.devin, snapshot: rebuilt, stamps: stamps, now: now))
        #expect(rebuilt.devinRows?.isEmpty == false)
    }

    @Test @MainActor func duasRecargasNoUsageStoreNaoRelemFerramentasIntocadas() async {
        let stamps: [String: FileStamp] = [:]
        let cached = diskLikeSnapshot(stamps: stamps)
        let calls = OSAllocatedUnfairLock(initialState: [ToolID]())
        var refreshIO = baseIO(calls)
        refreshIO.loadCache = { cached }
        refreshIO.stamps = { _ in UsageCache.StampScan(stamps: stamps, failedTools: []) }

        let store = UsageStore(settings: AppSettings(), installedTools: [])
        store.refreshIO = refreshIO
        await store.bootstrap()
        let afterBoot = trackedCalls(in: calls)
        #expect(afterBoot.isEmpty, "bootstrap relê \(afterBoot)")

        calls.withLock { $0.removeAll() }
        await store.refreshFromDisk(force: false, refreshRemote: false)
        let afterAuto = trackedCalls(in: calls)
        #expect(afterAuto.isEmpty, "recarga automatica relê \(afterAuto)")
        #expect(store.diskSnapshot?.devinRows == cached.devinRows)
    }
}
