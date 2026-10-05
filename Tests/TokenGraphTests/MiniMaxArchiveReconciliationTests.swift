import Foundation
import Testing
@testable import TokenGraphCore

struct MiniMaxArchiveReconciliationTests {
    @Test func duasFontesComProvaViraramUmaChamadaSemPerderOrigemDesconhecida() throws {
        try LegacyCacheFailureTests().fixture { _, archive, _ in
            let first = event(path: "/fixture/messages.jsonl")
            let second = event(path: "/fixture/snapshot.jsonl")
            let unknown = event(path: nil)
            try save([first, second, unknown], at: archive, stage: 1)
            #expect(try SQLite.query(archive, sql: "SELECT event_key FROM usage_events").count == 3)
            let canonical = try identified(first, paths: [first.metadata?.sourcePath, second.metadata?.sourcePath])
            for stage in 2...7 {
                try save([canonical], at: archive, stage: stage)
                let visible = try UsageArchive.events(at: archive)
                #expect(visible.count == 2 && visible.contains(canonical) && visible.contains(unknown))
                #expect(try SQLite.query(archive, sql: "SELECT event_key FROM usage_events").count == 4)
                let retired = try SQLite.query(archive, sql: "SELECT metadata_json FROM usage_events "
                    + "WHERE superseded_by='minimax:id:s:message:m'")
                #expect(retired.count == 2)
                #expect(try SQLite.query(archive, sql: "PRAGMA integrity_check").first?["integrity_check"] == "ok")
            }
        }
    }

    @Test func duasCopiasNaMesmaOrigemAposentamSomenteUmaNasReimportacoes() throws {
        try LegacyCacheFailureTests().fixture { _, archive, _ in
            let anonymous = event(path: "/fixture/messages.jsonl")
            try save([anonymous, anonymous], at: archive, stage: 1)
            let canonical = try identified(anonymous, paths: [anonymous.metadata?.sourcePath])
            for stage in 2...7 {
                try save([canonical], at: archive, stage: stage)
                let visible = try UsageArchive.events(at: archive)
                #expect(visible.count == 2 && visible.contains(anonymous) && visible.contains(canonical))
                #expect(try SQLite.query(archive, sql: "SELECT event_key FROM usage_events").count == 3)
                #expect(try SQLite.query(archive, sql: "SELECT event_key FROM usage_events "
                    + "WHERE superseded_by='minimax:id:s:message:m'").count == 1)
            }
        }
    }

    @Test(arguments: ["absent", "empty", "other-path", "empty-path", "target-path", "other-fingerprint"])
    func semProvaDoParExatoPreservaAnonimosEChavesFisicas(scenario: String) throws {
        try LegacyCacheFailureTests().fixture { _, archive, _ in
            let anonymous = event(path: "/fixture/messages.jsonl")
            var otherDate = anonymous
            otherDate.date = otherDate.date.addingTimeInterval(1)
            try save([anonymous, otherDate], at: archive, stage: 1)
            var canonical = try identified(anonymous, paths: [anonymous.metadata?.sourcePath])
            switch scenario {
            case "absent": canonical.metadata?.supersededLegacySourcePaths = nil
            case "empty": canonical.metadata?.supersededLegacySourcePaths = []
            case "other-path": canonical.metadata?.supersededLegacySourcePaths = ["/fixture/other.jsonl"]
            case "empty-path": canonical.metadata?.supersededLegacySourcePaths = [""]
            case "target-path": canonical.metadata?.sourcePath = nil
            default: canonical.metadata?.supersededLegacyFingerprints = [try UsageIdentity.fingerprint(otherDate)]
            }
            for stage in 2...7 {
                try save([canonical], at: archive, stage: stage)
                let visible = try UsageArchive.events(at: archive)
                #expect(visible.count == 3 && visible.contains(anonymous) && visible.contains(otherDate))
                #expect(visible.contains(canonical))
                #expect(try SQLite.query(archive, sql: "SELECT event_key FROM usage_events").count == 3)
            }
        }
    }

    @Test func anonimoAtualEIdentidadeDistintaPermanecemMesmoComProva() throws {
        try LegacyCacheFailureTests().fixture { _, archive, _ in
            let anonymous = event(path: "/fixture/messages.jsonl")
            var otherID = anonymous
            otherID.sourceEventID = "s:message:other"
            try save([anonymous, otherID], at: archive, stage: 1)
            let canonical = try identified(anonymous, paths: [anonymous.metadata?.sourcePath])
            for stage in 2...7 {
                try save([canonical, anonymous, otherID], at: archive, stage: stage)
                let visible = try UsageArchive.events(at: archive)
                #expect(visible.count == 3 && visible.contains(anonymous) && visible.contains(otherID))
                #expect(visible.contains(canonical))
                #expect(try SQLite.query(archive, sql: "SELECT event_key FROM usage_events").count == 3)
                #expect(try SQLite.query(archive, sql: "SELECT event_key FROM usage_events "
                    + "WHERE superseded_by IS NOT NULL").isEmpty)
            }
        }
    }

    @Test func identidadeNaoCanonicaMantemPoliticaGenericaAnterior() throws {
        try LegacyCacheFailureTests().fixture { _, archive, _ in
            let anonymous = event(path: "/fixture/messages.jsonl")
            try save([anonymous], at: archive, stage: 1)
            var noncanonical = anonymous
            noncanonical.sourceEventID = "request:old"
            for stage in 2...7 {
                try save([noncanonical], at: archive, stage: stage)
                #expect(try UsageArchive.events(at: archive) == [noncanonical])
                #expect(try SQLite.query(archive, sql: "SELECT event_key FROM usage_events").count == 1)
            }
        }
    }

    private func event(path: String?) -> TokenEvent {
        var metadata = UsageMetadata()
        metadata.sessionID = "s"
        metadata.sourcePath = path
        return TokenEvent(date: Date(timeIntervalSince1970: 10), tool: .minimax, model: "modelo",
                          input: 10, output: 7, total: 17, metadata: metadata)
    }

    private func identified(_ anonymous: TokenEvent, paths: [String?]) throws -> TokenEvent {
        var canonical = anonymous
        canonical.sourceEventID = "s:message:m"
        canonical.metadata?.supersededLegacyFingerprints = [try UsageIdentity.fingerprint(anonymous)]
        canonical.metadata?.supersededLegacySourcePaths = paths.compactMap { $0 }
        return canonical
    }

    private func save(_ events: [TokenEvent], at archive: URL, stage: Int) throws {
        try UsageArchive.save(UsageSnapshot(savedAt: Date(timeIntervalSince1970: Double(stage)),
                                           stamps: [:], events: events), at: archive)
    }
}
