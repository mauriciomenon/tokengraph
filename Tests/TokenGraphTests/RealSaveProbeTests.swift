import Foundation
import SQLite3
import Testing
@testable import TokenGraphCore

/// Sonda opt-in (TG_SAVE_PROBE=1): grava o snapshot real numa copia do banco
/// pelo caminho incremental (trechos por ferramenta) e pelo completo, mede o
/// tempo e confere que as duas copias ficaram identicas linha a linha.
@Test(.enabled(if: ProcessInfo.processInfo.environment["TG_SAVE_PROBE"] == "1"))
func realSaveProbe() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("tg-save-probe-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let incremental = root.appendingPathComponent("incremental.sqlite3")
    let complete = root.appendingPathComponent("complete.sqlite3")
    try FileManager.default.copyItem(at: AppPaths.archiveFile, to: incremental)
    try FileManager.default.copyItem(at: AppPaths.archiveFile, to: complete)
    // Copia em WAL: abrir em escrita cria -wal/-shm, que a leitura exige.
    for url in [incremental, complete] {
        var handle: OpaquePointer?
        #expect(sqlite3_open(url.path, &handle) == SQLITE_OK)
        sqlite3_exec(handle, "PRAGMA quick_check", nil, nil, nil)
        sqlite3_close(handle)
    }
    let loaded = try #require(try UsageArchive.load(at: incremental))
    // Como na recarga sem mudanca: um trecho por ferramenta reaproveitada.
    var spans: [UsageSnapshot.ArchivedSpan] = []
    var start = 0
    while start < loaded.events.count {
        var end = start + 1
        while end < loaded.events.count, loaded.events[end].tool == loaded.events[start].tool { end += 1 }
        spans.append(.init(archived: start..<end, current: start..<end))
        start = end
    }
    var withSpans = loaded
    withSpans.savedAt = Date()
    withSpans.archivedSpans = spans
    var plain = withSpans
    plain.archivedSpans = []
    var clock = ContinuousClock.now
    try UsageArchive.save(withSpans, at: incremental)
    let fast = ContinuousClock.now - clock
    clock = ContinuousClock.now
    try UsageArchive.save(plain, at: complete)
    let full = ContinuousClock.now - clock
    var database: OpaquePointer?
    sqlite3_open(incremental.path, &database)
    defer { sqlite3_close(database) }
    sqlite3_exec(database, "ATTACH '\(complete.path)' AS complete", nil, nil, nil)
    var differences: [Int64] = []
    for sql in [
        "SELECT count(*) FROM (SELECT * FROM main.usage_events EXCEPT SELECT * FROM complete.usage_events)",
        "SELECT count(*) FROM (SELECT * FROM complete.usage_events EXCEPT SELECT * FROM main.usage_events)",
    ] {
        var statement: OpaquePointer?
        sqlite3_prepare_v2(database, sql, -1, &statement, nil)
        sqlite3_step(statement)
        differences.append(sqlite3_column_int64(statement, 0))
        sqlite3_finalize(statement)
    }
    print("PROBE|events=\(loaded.events.count)|spans=\(spans.count)|incremental=\(fast)|completo=\(full)|diferencas=\(differences)")
    #expect(differences == [0, 0])
}
