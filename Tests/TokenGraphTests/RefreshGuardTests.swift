import Foundation
import Testing
@testable import TokenGraphCore

/// Guardas de reuso: aviso de soma nos dados e atalho integral vs falha de carimbo.
struct RefreshGuardTests {
    let now = Date(timeIntervalSince1970: 1_700_000_000)

    private func event(_ tool: ToolID) -> TokenEvent {
        TokenEvent(date: now, tool: tool, model: "test", input: 1, output: 1, cache: 0, total: 2)
    }

    private func snapshot() -> UsageSnapshot {
        let events = [event(.claude), event(.codex), event(.codex), event(.cursor)]
        return UsageSnapshot(
            savedAt: now, stamps: [:], events: events,
            statuses: ToolID.allCases.map { tool in
                ToolStatus(tool: tool, available: true, eventCount: events.filter { $0.tool == tool }.count)
            }, cursorSavedAt: now, fileRanges: ["a": 1..<2, "b": 2..<3, "empty": 3..<3])
    }

    private func refreshIO() -> UsageRefreshIO {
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

    @Test func atalhoIntegralExigeVarreduraAtualSemFalhas() {
        let previous = snapshot()
        var injected = refreshIO()
        injected.load = { tool, _, _, _, _ in
            UsageLoadResult(
                events: [],
                status: ToolStatus(tool: tool, available: true, eventCount: 0),
                fileRanges: tool == .codex ? ["a": 0..<0] : [:]
            )
        }
        let reused = UsageRefresh.run(
            previous: previous, stamps: previous.stamps, failedTools: [],
            force: false, refreshRemote: false, now: now, io: injected)
        #expect(reused.fromCache)

        let blocked = UsageRefresh.run(
            previous: previous, stamps: previous.stamps, failedTools: [.claude],
            force: false, refreshRemote: false, now: now, io: injected)
        #expect(!blocked.fromCache)
        #expect(blocked.snapshot.failedTools.contains(ToolID.claude.rawValue))
        #expect(
            blocked.snapshot.statuses?.first { $0.tool == .claude }?.warning?
                .contains("passe de arquivos") == true)
    }

    @Test func reusoPorFerramentaMantemAvisoDeSomaDosDados() {
        let sumWarning = "Soma de contadores excede o limite numerico."
        // Int.max sozinho nao estoura; o segundo evento forca overflow na soma.
        let overflowEvents = [
            TokenEvent(
                date: now, tool: .claude, model: "x", input: Int.max, output: 0, cache: 0,
                total: Int.max),
            TokenEvent(date: now, tool: .claude, model: "x", input: 1, output: 0, cache: 0, total: 1)
        ]
        var previous = snapshot()
        previous.events = overflowEvents + [event(.codex)]
        previous.statuses = UsageStore.makeStatuses(from: previous.events)
        previous.fileRanges = nil
        #expect(previous.statuses?.first { $0.tool == .claude }?.warning == sumWarning)

        var refresh = RefreshState(
            cache: previous, stamps: [:], now: now, diagnostics: [], failedTools: [])
        refresh.applyLoadedEvents(
            nil,
            oldStatus: previous.statuses?.first { $0.tool == .claude },
            tool: .claude, reuse: true, storage: refreshIO())
        #expect(refresh.statuses.first { $0.tool == .claude }?.warning == sumWarning)

        var withReadWarning = previous.statuses?.first { $0.tool == .claude }
        withReadWarning?.warning = "aviso de leitura"
        refresh = RefreshState(
            cache: previous, stamps: [:], now: now, diagnostics: [], failedTools: [])
        refresh.applyLoadedEvents(
            nil, oldStatus: withReadWarning, tool: .claude, reuse: true, storage: refreshIO())
        #expect(refresh.statuses.first { $0.tool == .claude }?.warning == sumWarning)
    }
}
