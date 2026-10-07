import Foundation
import Testing

@testable import TokenGraphCore

extension LegacyCacheFailureTests {
    @Test func normalizacaoInPlaceMantemIndicesMistosIdentidadesECoberturaOpenCodex() throws {
        try fixture { _, archive, _ in
            let unrelated = TokenEvent(
                date: Date(timeIntervalSince1970: 10), tool: .qwen, model: "modelo",
                input: 1, output: 0, total: 1)
            let anonymous = TokenEvent(
                date: Date(timeIntervalSince1970: 20), tool: .opencodex, model: "modelo",
                input: 15, output: 10, cache: 5, total: 20)
            var identified = anonymous
            identified.date = Date(timeIntervalSince1970: 30)
            identified.sourceEventID = "origem-identificada"
            var later = anonymous
            later.date = Date(timeIntervalSince1970: 40)
            later.input = 25
            later.total = 30
            let original = UsageSnapshot(
                version: 12, savedAt: Date(timeIntervalSince1970: 50), stamps: [:],
                events: [unrelated, anonymous, identified, later])
            var expected = original
            UsageCache.normalizeLegacySnapshot(&expected)
            let summary = LegacyMigrationInput(original)
            var migrated = original
            UsageCache.normalizeLegacySnapshot(&migrated)
            #expect(migrated.events == expected.events)
            #expect(original.events[1].input == 15)
            #expect(migrated.events[0] == unrelated)
            #expect(migrated.events[2].sourceEventID == "origem-identificada")
            #expect(summary.openCodexCounters.keys.sorted() == [1, 2, 3])
            #expect(summary.openCodexCounters[3]?.input == 25)
            var current = original
            current.version = UsageSnapshot.currentVersion
            try UsageArchive.save(current, at: archive)
            var reference = LegacyMigrationReference(archiveURL: archive)
            let overlaps = try reference.uncertainOverlaps(original: summary, migrated: migrated)
            #expect(
                overlaps == [
                    try UsageIdentity.fingerprint(migrated.events[1]),
                    try UsageIdentity.fingerprint(migrated.events[3])
                ])
        }
    }
}
