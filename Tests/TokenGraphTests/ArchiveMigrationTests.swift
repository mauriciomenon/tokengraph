import Darwin
import Foundation
import SQLite3
import Testing

@testable import TokenGraphCore

struct ArchiveMigrationTests {
    func fixture(_ body: (URL, URL, URL) throws -> Void) throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(
            "tg-migration-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer {
            do { try FileManager.default.removeItem(at: root) } catch { Issue.record(error) }
        }
        try body(
            root, root.appendingPathComponent("usage.sqlite3"), root.appendingPathComponent("backup.sqlite3"))
    }

    func event(_ id: String? = nil, total: Int = 10) -> TokenEvent {
        TokenEvent(
            date: Date(timeIntervalSince1970: 1_700_000_000), tool: .codex, model: "modelo",
            input: total, output: 0, total: total, sourceEventID: id)
    }

    func snapshot(_ events: [TokenEvent], saved: Double) -> UsageSnapshot {
        UsageSnapshot(savedAt: Date(timeIntervalSince1970: saved), stamps: [:], events: events)
    }

    func sql(_ url: URL, _ commands: String) throws {
        var pointer: OpaquePointer?
        #expect(sqlite3_open(url.path, &pointer) == SQLITE_OK)
        let database = try #require(pointer)
        defer { sqlite3_close(database) }
        #expect(sqlite3_exec(database, commands, nil, nil, nil) == SQLITE_OK)
    }

}
