import Foundation
import Testing

@testable import TokenGraphCore

struct LegacySessionCollisionTests {
    private struct Capture {
        let url: URL
        let content: Data
        let stamp: FileStamp
        let snapshot: UsageSnapshot
    }

    private func cache(
        _ root: URL, session: String, saved: Double
    ) throws -> Capture {
        var event = TokenEvent(
            date: Date(timeIntervalSince1970: 1_700_000_000), tool: .hermes,
            model: "modelo", input: 7, output: 3, total: 10)
        event.metadata = UsageMetadata()
        event.metadata?.sessionID = session
        event.metadata?.sourcePath = "/fixture/shared.jsonl"
        let raw =
            "{\"session_id\":\"\(session)\",\"input_tokens\":7,\"output_tokens\":3}"
        event.metadata?.rawUsageJSON = raw
        event.metadata?.sourceUsageJSON = raw
        let snapshot = UsageSnapshot(
            savedAt: Date(timeIntervalSince1970: saved), stamps: [:], events: [event])
        let url = root.appendingPathComponent("cache-\(session).plist")
        try UsageCache.save(snapshot, destinations: [url])
        let content = try Data(contentsOf: url)
        return Capture(
            url: url, content: content, stamp: try UsageCache.checkedStamp(for: url),
            snapshot: try PropertyListDecoder().decode(UsageSnapshot.self, from: content))
    }

    private func expectSessions(_ archive: URL, originals: [TokenEvent]) throws {
        let events = try UsageArchive.events(at: archive)
        #expect(events.count == 2)
        #expect(events.reduce(0) { $0 + $1.total } == 20)
        #expect(Set(events.compactMap { $0.metadata?.sessionID }) == ["A", "B"])
        #expect(events.allSatisfy { $0.sourceEventID == nil })
        let rows = try SQLite.query(
            archive,
            sql: """
                SELECT event_key,total_tokens,superseded_by FROM usage_events ORDER BY event_key
                """)
        #expect(rows.count == 2)
        #expect(Set(rows.compactMap { $0["event_key"] }).count == 2)
        #expect(rows.allSatisfy { $0["total_tokens"] == "10" })
        for original in originals {
            let stored = events.first { $0.metadata?.sessionID == original.metadata?.sessionID }
            #expect(stored == original)
        }
    }

    @Test(arguments: [false, true])
    func gravacaoHistoricaNaoReutilizaChaveDeOutraSessao(reversed: Bool) throws {
        try ArchiveMigrationTests().fixture { root, archive, _ in
            let first = try cache(root, session: "A", saved: 20)
            let second = try cache(root, session: "B", saved: 10)
            #expect(
                try UsageIdentity.fingerprint(first.snapshot.events[0])
                    == UsageIdentity.fingerprint(second.snapshot.events[0]))
            try UsageArchive.save(
                UsageSnapshot(savedAt: Date(timeIntervalSince1970: 30), stamps: [:], events: []),
                at: archive)
            let captures = reversed ? [second, first] : [first, second]
            for _ in 0..<2 {
                for capture in captures { try UsageArchive.save(capture.snapshot, at: archive) }
                try expectSessions(archive, originals: [first.snapshot.events[0], second.snapshot.events[0]])
                #expect(try UsageArchive.load(at: archive)?.savedAt == Date(timeIntervalSince1970: 30))
                for capture in captures {
                    #expect(try Data(contentsOf: capture.url) == capture.content)
                }
            }
        }
    }

    @Test(arguments: [false, true], [false, true])
    func migracaoEReplayConservamSessoesEBlobsOriginais(reversed: Bool, sequential: Bool) throws {
        let fixture = ArchiveMigrationTests()
        try fixture.fixture { root, archive, backup in
            let first = try cache(root, session: "A", saved: reversed ? 10 : 20)
            let second = try cache(root, session: "B", saved: reversed ? 20 : 10)
            #expect(
                try UsageIdentity.fingerprint(first.snapshot.events[0])
                    == UsageIdentity.fingerprint(second.snapshot.events[0]))
            try UsageArchive.save(
                UsageSnapshot(savedAt: Date(timeIntervalSince1970: 30), stamps: [:], events: []),
                at: archive)
            let captures = reversed ? [second, first] : [first, second]
            let sources = captures.map(\.url)
            if sequential {
                _ = try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [sources[0]])
            }
            for _ in 0..<2 {
                _ = try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: sources)
                try expectSessions(archive, originals: [first.snapshot.events[0], second.snapshot.events[0]])
                let imports = try UsageArchive.legacyImports(at: archive)
                #expect(imports.count == 2)
                for capture in captures {
                    #expect(imports[capture.url.path] == capture.stamp)
                    #expect(
                        try UsageArchive.legacyContent(at: archive, source: capture.url, stamp: capture.stamp)
                            == capture.content)
                    #expect(try Data(contentsOf: capture.url) == capture.content)
                }
                #expect(try UsageArchive.legacyWarnings(at: archive).isEmpty)
            }
            let ledger = try SQLite.query(
                archive, sql: "SELECT path,stamp,hex(content) AS content FROM usage_legacy_snapshots ORDER BY path")
            #expect(ledger.count == 2)
            try fixture.sql(archive, "UPDATE usage_legacy_snapshots SET anonymous_scope_version=0")
            for capture in captures { try FileManager.default.removeItem(at: capture.url) }
            for _ in 0..<2 {
                _ = try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [])
                try expectSessions(archive, originals: [first.snapshot.events[0], second.snapshot.events[0]])
                #expect(
                    try SQLite.query(
                        archive,
                        sql: "SELECT path,stamp,hex(content) AS content FROM usage_legacy_snapshots ORDER BY path")
                        == ledger)
                #expect(try UsageArchive.legacyAnonymousScopeRepairs(at: archive).isEmpty)
                #expect(try UsageArchive.legacyImports(at: archive).count == 2)
            }
        }
    }
}
