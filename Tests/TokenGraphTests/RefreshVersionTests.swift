import Foundation
import os
import Testing
@testable import TokenGraphCore

extension RefreshTests {
    @Test(arguments: [13, 14, 15, 16])
    func snapshotAnteriorRelidoUmaVezPreservaCursorSemConsultaRemota(version: Int) {
        var old = snapshot()
        old.version = version
        let calls = OSAllocatedUnfairLock(initialState: [ToolID]())
        var injected = refreshIO()
        injected.load = { tool, _, _, _, _ in
            calls.withLock { $0.append(tool) }
            return UsageLoadResult(
                events: [], status: ToolStatus(tool: tool, available: false, eventCount: 0), fileRanges: [:])
        }
        let result = UsageRefresh.run(
            previous: old, stamps: [:], force: false, refreshRemote: false, now: now, io: injected)
        #expect(!result.fromCache)
        #expect(result.snapshot.version == UsageSnapshot.currentVersion)
        #expect(calls.withLock { $0.contains(.zcode) })
        #expect(calls.withLock { $0.contains(.devin) })
        #expect(!calls.withLock { $0.contains(.cursor) })
        #expect(result.snapshot.events == old.events.filter { $0.tool == .cursor })
        calls.withLock { $0.removeAll() }
        let repeated = UsageRefresh.run(
            previous: result.snapshot, stamps: [:], force: false, refreshRemote: false, now: now, io: injected)
        #expect(repeated.fromCache)
        #expect(calls.withLock { $0.isEmpty })
    }
}
