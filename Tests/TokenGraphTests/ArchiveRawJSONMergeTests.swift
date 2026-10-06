import Foundation
import SQLite3
import Testing

@testable import TokenGraphCore

struct ArchiveRawJSONMergeTests {
    private let oldRaw = """
        {"old_null":null,"nested":{"old":null,"replace":3,"stable":7},"array":[null,1]}
        """
    private let newRaw = """
        {"new_null":null,"nested":{"replace":null,"future":null},"array":[2,null]}
        """

    private func withArchive(_ body: (URL, TokenEvent) throws -> Void) throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(
            "tg-raw-merge-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer {
            do { try FileManager.default.removeItem(at: directory) } catch { Issue.record(error) }
        }
        var metadata = UsageMetadata()
        metadata.rawUsageJSON = oldRaw
        metadata.sourceUsageJSON = oldRaw
        let event = TokenEvent(
            date: Date(timeIntervalSince1970: 1_700_000_000), tool: .codex, model: "modelo",
            input: 8, output: 2, cache: 3, total: 10, sourceEventID: "response-a", metadata: metadata)
        try body(directory.appendingPathComponent("usage.sqlite3"), event)
    }

    private func expectRaw(_ event: TokenEvent?, equals expected: String) throws {
        let raw = try #require(event?.metadata?.rawUsageJSON)
        let actualObject = try JSONSerialization.jsonObject(with: Data(raw.utf8))
        let expectedObject = try JSONSerialization.jsonObject(with: Data(expected.utf8))
        let actualData = try JSONSerialization.data(withJSONObject: actualObject, options: [.sortedKeys])
        let expectedData = try JSONSerialization.data(withJSONObject: expectedObject, options: [.sortedKeys])
        #expect(actualData == expectedData)
    }

    @Test func atualizacaoFundeRawDiferenteSemApagarNulls() throws {
        try withArchive { url, original in
            try UsageArchive.save(
                UsageSnapshot(savedAt: Date(timeIntervalSince1970: 10), stamps: [:], events: [original]), at: url)
            var newer = original
            newer.metadata?.rawUsageJSON = newRaw
            newer.metadata?.sourceUsageJSON = newRaw
            try UsageArchive.save(
                UsageSnapshot(savedAt: Date(timeIntervalSince1970: 20), stamps: [:], events: [newer]), at: url)
            let restored = try UsageArchive.events(at: url).first
            try expectRaw(restored, equals: """
                {"old_null":null,"new_null":null,"nested":{"old":null,"replace":null,"stable":7,"future":null},
                 "array":[2,null]}
                """)
            #expect(restored?.metadata?.sourceUsageJSON == newRaw)
        }
    }

    @Test(arguments: [false, true])
    func enriquecimentoFundeRawDiferentePreservandoPreferenciaAtual(_ stale: Bool) throws {
        try withArchive { url, original in
            var additional = original
            additional.metadata?.rawUsageJSON = newRaw
            additional.metadata?.sourceUsageJSON = newRaw
            if stale {
                try UsageArchive.save(
                    UsageSnapshot(savedAt: Date(timeIntervalSince1970: 20), stamps: [:], events: [original]), at: url)
                try UsageArchive.save(
                    UsageSnapshot(savedAt: Date(timeIntervalSince1970: 10), stamps: [:], events: [additional]), at: url)
            } else {
                try UsageArchive.save(
                    UsageSnapshot(savedAt: Date(timeIntervalSince1970: 20), stamps: [:],
                                  events: [original, additional]), at: url)
            }
            let restored = try UsageArchive.events(at: url).first
            try expectRaw(restored, equals: """
                {"old_null":null,"new_null":null,"nested":{"old":null,"replace":3,"stable":7,"future":null},
                 "array":[null,1]}
                """)
            #expect(restored?.metadata?.sourceUsageJSON == oldRaw)
        }
    }

    @Test(arguments: ["NULL", "'[]'", "'invalido'"])
    func callbackRejeitaObjetoInvalidoComErroSqlite(_ invalid: String) throws {
        try withArchive { url, original in
            try UsageArchive.save(UsageSnapshot(savedAt: Date(), stamps: [:], events: [original]), at: url)
            #expect(throws: UsageArchive.Failure.self) {
                try UsageArchive.withDatabase(url, writing: true) { database, _ in
                    let statement = try UsageArchive.prepare(database, "SELECT tg_raw_usage_merge('{}',\(invalid))")
                    defer { sqlite3_finalize(statement) }
                    guard sqlite3_step(statement) == SQLITE_ROW else { throw UsageArchive.databaseError(database) }
                }
            }
            let restored = try UsageArchive.events(at: url)
            #expect(restored == [original])
        }
    }
}
