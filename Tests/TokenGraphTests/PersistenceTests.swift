import Foundation
import SQLite3
import Testing
@testable import TokenGraphCore

struct PersistenceTests {
    private func withDatabase(_ body: (URL, OpaquePointer) throws -> Void) throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer {
            do { try FileManager.default.removeItem(at: directory) }
            catch { Issue.record(error) }
        }
        let url = directory.appendingPathComponent("usage.db")
        var connection: OpaquePointer?
        #expect(sqlite3_open(url.path, &connection) == SQLITE_OK)
        let database = try #require(connection)
        defer { sqlite3_close(database) }
        try body(url, database)
    }

    @Test func walCommitInvalidatesCacheWithoutChangingMainDatabase() throws {
        try withDatabase { url, database in
            #expect(sqlite3_exec(database, "PRAGMA journal_mode=WAL; PRAGMA wal_autocheckpoint=0; CREATE TABLE usage(tokens INTEGER);", nil, nil, nil) == SQLITE_OK)
            let before = try #require(UsageCache.stamp(for: url))
            #expect(sqlite3_exec(database, "INSERT INTO usage VALUES(100);", nil, nil, nil) == SQLITE_OK)
            let after = try #require(UsageCache.stamp(for: url))
            #expect(before.size == after.size)
            #expect(before.mtime == after.mtime)
            #expect(before != after)
            let snapshot = UsageSnapshot(savedAt: Date(), stamps: [url.path: before], events: [])
            #expect(!UsageCache.canReuse(snapshot, stamps: [url.path: after]))
            #expect(sqlite3_exec(database, "PRAGMA wal_checkpoint(TRUNCATE);", nil, nil, nil) == SQLITE_OK)
            #expect(UsageCache.stamp(for: url) != after)
        }
    }

    @Test func backupStopsOnPersistentLockAndWorksAfterUnlock() throws {
        try withDatabase { url, database in
            #expect(sqlite3_exec(database, "CREATE TABLE usage(tokens INTEGER); INSERT INTO usage VALUES(100); BEGIN EXCLUSIVE;", nil, nil, nil) == SQLITE_OK)
            let start = ContinuousClock.now
            do {
                _ = try SQLite.onlineBackup(of: url, timeout: .milliseconds(100))
                Issue.record("Backup deveria falhar com bloqueio persistente")
            } catch SQLiteError.busy {
                #expect(start.duration(to: .now) >= .milliseconds(100))
            }
            #expect(start.duration(to: .now) < .seconds(2))
            #expect(sqlite3_exec(database, "ROLLBACK;", nil, nil, nil) == SQLITE_OK)
            let backup = try SQLite.onlineBackup(of: url)
            defer {
                do { try FileManager.default.removeItem(at: backup.deletingLastPathComponent()) }
                catch { Issue.record(error) }
            }
            #expect(try SQLite.query(backup, sql: "SELECT tokens FROM usage").first?["tokens"] == "100")
        }
    }

    @Test func settingsWriteFailureIsReportedWithoutTouchingRealSettings() throws {
        try withDatabase { url, _ in
            let destination = url.deletingLastPathComponent().appendingPathComponent("settings-test.json")
            var settings = AppSettings()
            settings.modelBarLimit = 8
            try SettingsStore.save(settings, to: destination)
            let restored = try JSONDecoder().decode(AppSettings.self, from: Data(contentsOf: destination))
            #expect(restored.modelBarLimit == 8)
            #expect(throws: (any Error).self) {
                try SettingsStore.save(settings, to: url.appendingPathComponent("invalid.json"))
            }
        }
    }

    @Test func cacheWriteFailureIsReportedAndOtherDestinationStillWritten() throws {
        try withDatabase { url, _ in
            let good = url.deletingLastPathComponent().appendingPathComponent("cache.json")
            let bad = url.appendingPathComponent("invalid.json")
            let snapshot = UsageSnapshot(savedAt: Date(), stamps: [:], events: [])
            #expect(throws: (any Error).self) {
                try UsageCache.save(snapshot, destinations: [bad, good])
            }
            let decoded = try JSONDecoder().decode(UsageSnapshot.self, from: Data(contentsOf: good))
            #expect(decoded.version == UsageSnapshot.currentVersion)
        }
    }
}
