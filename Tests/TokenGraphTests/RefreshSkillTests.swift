import Foundation
import os
import Testing
@testable import TokenGraphCore

extension RefreshTests {
    @Test @MainActor func falhaNasSkillsNaoApagaEventosAnteriores() async {
        enum Failure: Error { case skills }
        let old = [SkillEvent(skill: "commit", model: "fixture", date: now, tool: "codex")]
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        store.skillEventsLoader = { old }
        #expect(await store.ensureSkillEvents() == old)
        store.skillEventsLoader = { throw Failure.skills }
        #expect(await store.ensureSkillEvents(force: true) == old)
        #expect(store.skillEvents == old)
        #expect(store.lastError?.contains("skills") == true)
    }

    @Test @MainActor func cancelamentoNasSkillsNaoApagaEventosAnteriores() async {
        let old = [SkillEvent(skill: "commit", model: "fixture", date: now, tool: "codex")]
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        store.skillEventsLoader = { old }
        _ = await store.ensureSkillEvents()
        let entered = OSAllocatedUnfairLock(initialState: false)
        store.skillEventsLoader = {
            entered.withLock { $0 = true }
            try await Task.sleep(for: .seconds(60))
            return []
        }
        let refresh = Task { await store.ensureSkillEvents(force: true) }
        while !entered.withLock({ $0 }) { await Task.yield() }
        refresh.cancel()
        #expect(await refresh.value == old)
        #expect(store.skillEvents == old)
        #expect(store.lastError == nil)
    }
}
