import Foundation
import Testing

@testable import TokenGraphCore

struct ArchiveMergedValidationTests {
    private func withArchive(_ body: (URL, TokenEvent) throws -> Void) throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(
            "tg-merged-validation-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer {
            do { try FileManager.default.removeItem(at: directory) } catch { Issue.record(error) }
        }
        let event = TokenEvent(
            date: Date(timeIntervalSince1970: 1_700_000_000), tool: .codex, model: "modelo",
            input: 8, output: 2, cache: 3, total: 10, sourceEventID: "response-a")
        try body(directory.appendingPathComponent("usage.sqlite3"), event)
    }

    @Test func atualizacaoNaoPodeSepararDataDaEvidenciaPreservada() throws {
        try withArchive { url, seed in
            var original = seed
            original.metadata = UsageMetadata()
            original.metadata?.eventDateField = "timestamp"
            original.metadata?.sourceTimestampsJSON = "{\"timestamp\":1700000000000}"
            let snapshot = UsageSnapshot(savedAt: Date(timeIntervalSince1970: 10), stamps: [:], events: [original])
            try UsageArchive.save(snapshot, at: url)
            var changed = seed
            changed.date = seed.date.addingTimeInterval(60)
            #expect(throws: UsageArchive.Failure.self) {
                try UsageArchive.save(
                    UsageSnapshot(savedAt: Date(timeIntervalSince1970: 20), stamps: [:], events: [changed]), at: url)
            }
            let restored = try UsageArchive.events(at: url)
            let descriptor = try UsageArchive.load(at: url)
            #expect(restored == [original])
            #expect(descriptor?.savedAt == snapshot.savedAt)
            try UsageArchive.validate(at: url)
        }
    }

    @Test(arguments: [false, true])
    func enriquecimentoNaoPodeMisturarCampoEscolhidoComOutraEvidencia(_ stale: Bool) throws {
        try withArchive { url, seed in
            var original = seed
            original.metadata = UsageMetadata()
            original.metadata?.sourceTimestampsJSON = "{\"created_at\":1700000000000}"
            let snapshot = UsageSnapshot(savedAt: Date(timeIntervalSince1970: 20), stamps: [:], events: [original])
            try UsageArchive.save(snapshot, at: url)
            var additional = seed
            additional.metadata = UsageMetadata()
            additional.metadata?.eventDateField = "timestamp"
            additional.metadata?.sourceTimestampsJSON = "{\"timestamp\":1700000000000}"
            #expect(throws: UsageArchive.Failure.self) {
                try UsageArchive.save(
                    UsageSnapshot(savedAt: Date(timeIntervalSince1970: stale ? 10 : 30), stamps: [:],
                                  events: stale ? [additional] : [original, additional]), at: url)
            }
            let restored = try UsageArchive.events(at: url)
            let descriptor = try UsageArchive.load(at: url)
            #expect(restored == [original])
            #expect(descriptor?.savedAt == snapshot.savedAt)
            try UsageArchive.validate(at: url)
        }
    }
}
