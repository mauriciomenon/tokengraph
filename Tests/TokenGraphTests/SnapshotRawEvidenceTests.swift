import Foundation
import Testing
@testable import TokenGraphCore

/// O snapshot exibido nao carrega o JSON bruto da fonte (memoria), mas regravar
/// esse snapshot nao pode apagar a evidencia guardada no banco.
struct SnapshotRawEvidenceTests {
    @Test func snapshotSemJsonBrutoNaoApagaEvidenciaAoRegravar() throws {
        let fixture = ArchiveMigrationTests()
        try fixture.fixture { _, archive, _ in
            var metadata = UsageMetadata()
            metadata.rawUsageJSON = #"{"input_tokens":10}"#
            metadata.sourceUsageJSON = #"{"Date":"2026-10-09"}"#
            metadata.sourceTimestampsJSON = #"{"timestamp":"2023-11-14T22:13:20Z"}"#
            metadata.eventDateField = "timestamp"
            metadata.sessionID = "sessao-1"
            var event = fixture.event("ev-1")
            event.metadata = metadata
            try UsageArchive.save(fixture.snapshot([event], saved: 10), at: archive)

            let loaded = try #require(try UsageArchive.load(at: archive))
            let slim = try #require(loaded.events.first?.metadata)
            #expect(slim.rawUsageJSON == nil && slim.sourceUsageJSON == nil)
            #expect(slim.sourceTimestampsJSON == metadata.sourceTimestampsJSON)
            #expect(slim.sessionID == "sessao-1")

            var resaved = loaded
            resaved.savedAt = Date(timeIntervalSince1970: 20)
            try UsageArchive.save(resaved, at: archive)

            let stored = try #require(try UsageArchive.events(at: archive).first?.metadata)
            #expect(stored.rawUsageJSON == metadata.rawUsageJSON)
            #expect(stored.sourceUsageJSON == metadata.sourceUsageJSON)
            #expect(stored.sourceTimestampsJSON == metadata.sourceTimestampsJSON)
        }
    }

    @Test func leituraDasTelasGuardaSoOQueAExibicaoUsa() throws {
        let fixture = ArchiveMigrationTests()
        try fixture.fixture { _, archive, _ in
            var metadata = UsageMetadata()
            metadata.effectiveModel = "deepseek-v4.1-flash"
            metadata.timePrecision = "event"
            metadata.sessionID = "sessao-1"
            metadata.rawUsageJSON = #"{"input_tokens":10}"#
            var event = fixture.event("ev-1")
            event.metadata = metadata
            try UsageArchive.save(fixture.snapshot([event, fixture.event("ev-2")], saved: 10), at: archive)

            let display = try UsageArchive.events(at: archive, metadata: .display)
            #expect(display.count == 2)
            let kept = try #require(display.first { $0.sourceEventID == "ev-1" }?.metadata)
            var expected = UsageMetadata()
            expected.effectiveModel = "deepseek-v4.1-flash"
            expected.timePrecision = "event"
            #expect(kept == expected)
            #expect(display.first { $0.sourceEventID == "ev-2" }?.metadata == nil)
            #expect(try UsageArchive.events(at: archive).first { $0.sourceEventID == "ev-1" }?.metadata == metadata)
        }
    }

    private func refresh(saveFails: Bool) -> RefreshOutcome {
        var metadata = UsageMetadata()
        metadata.rawUsageJSON = #"{"input_tokens":10}"#
        let event = TokenEvent(
            date: Date(timeIntervalSince1970: 1_700_000_000), tool: .claude, input: 10, output: 0, total: 10,
            sourceEventID: "r-1", metadata: metadata)
        var io = UsageRefreshIO()
        io.size = { 0 }
        io.save = { _ in if saveFails { throw CocoaError(.fileWriteNoPermission) } }
        io.load = { tool, _, _, _, _ in
            UsageLoadResult(
                events: tool == .claude ? [event] : [],
                status: ToolStatus(tool: tool, available: true, eventCount: tool == .claude ? 1 : 0))
        }
        return UsageRefresh.run(previous: nil, stamps: [:], force: true, refreshRemote: false, io: io)
    }

    @Test func recargaGravadaTiraJsonBrutoDaMemoria() {
        let outcome = refresh(saveFails: false)
        #expect(outcome.persisted)
        #expect(outcome.snapshot.events.count == 1)
        #expect(outcome.snapshot.events.first?.metadata?.rawUsageJSON == nil)
    }

    @Test func recargaSemGravarMantemJsonBrutoParaNovaTentativa() {
        let outcome = refresh(saveFails: true)
        #expect(!outcome.persisted)
        #expect(outcome.snapshot.events.first?.metadata?.rawUsageJSON == #"{"input_tokens":10}"#)
    }
}
