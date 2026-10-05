import Foundation
import SQLite3

extension SQLite {
    /// Copia consistente via API de backup do SQLite, sem copiar WAL/SHM soltos.
    static func onlineBackup(of path: URL, timeout: Duration = .seconds(5)) throws -> URL {
        try Task.checkCancellation()
        let deadline = ContinuousClock.now.advanced(by: timeout)
        guard ContinuousClock.now < deadline else { throw SQLiteError.timeout(path.lastPathComponent) }
        _ = temporaryCleanup
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent(
            "tokengraph-sqlite-\(ProcessInfo.processInfo.processIdentifier)-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        let copy = temp.appendingPathComponent(path.lastPathComponent)
        var completed = false
        defer { if !completed { removeSnapshot(copy) } }

        var source: OpaquePointer?
        var destination: OpaquePointer?
        let flags = SQLITE_OPEN_READONLY | SQLITE_OPEN_FULLMUTEX
        guard sqlite3_open_v2(path.path, &source, flags, nil) == SQLITE_OK, let source else {
            sqlite3_close(source)
            throw SQLiteError.open(path.lastPathComponent)
        }
        defer { sqlite3_close(source) }
        sqlite3_busy_timeout(source, 50)

        let readable = try beginReadableSnapshot(source, at: path, deadline: deadline)
        if readable & 0xff == SQLITE_CANTOPEN {
            try backupCheckpointed(path, to: copy, deadline: deadline)
            completed = true
            return copy
        }
        guard readable == SQLITE_OK else {
            if readable == SQLITE_BUSY || readable == SQLITE_LOCKED {
                throw SQLiteError.busy(path.lastPathComponent)
            }
            throw SQLiteError.prepare(String(cString: sqlite3_errmsg(source)))
        }

        guard sqlite3_open(copy.path, &destination) == SQLITE_OK, let destination else {
            sqlite3_close(destination)
            throw SQLiteError.open(copy.lastPathComponent)
        }
        defer { sqlite3_close(destination) }

        try copyPages(
            source: source, destination: destination, deadline: deadline, name: path.lastPathComponent)
        // A copia herda WAL, mas nao seus arquivos auxiliares. Normalizar apenas
        // o destino permite reabertura readonly/query_only sem modificar a fonte.
        guard sqlite3_exec(destination, "PRAGMA journal_mode=DELETE", nil, nil, nil) == SQLITE_OK else {
            throw SQLiteError.prepare(String(cString: sqlite3_errmsg(destination)))
        }
        completed = true
        return copy
    }

    private static func copyPages(
        source: OpaquePointer, destination: OpaquePointer, deadline: ContinuousClock.Instant, name: String
    ) throws {
        guard let backup = sqlite3_backup_init(destination, "main", source, "main") else {
            throw SQLiteError.prepare(String(cString: sqlite3_errmsg(destination)))
        }
        var backupFinished = false
        defer { if !backupFinished { sqlite3_backup_finish(backup) } }

        while true {
            try Task.checkCancellation()
            guard ContinuousClock.now < deadline else { throw SQLiteError.timeout(name) }
            let step = sqlite3_backup_step(backup, 256)
            if step == SQLITE_DONE {
                break
            }
            if step == SQLITE_BUSY || step == SQLITE_LOCKED {
                Thread.sleep(forTimeInterval: 0.05)
                continue
            }
            if step != SQLITE_OK {
                throw SQLiteError.prepare(String(cString: sqlite3_errmsg(destination)))
            }
        }
        let finish = sqlite3_backup_finish(backup)
        backupFinished = true
        guard finish == SQLITE_OK else {
            throw SQLiteError.prepare(String(cString: sqlite3_errmsg(destination)))
        }
    }

    private static func beginReadableSnapshot(
        _ source: OpaquePointer, at path: URL, deadline: ContinuousClock.Instant
    ) throws -> Int32 {
        guard sqlite3_exec(source, "BEGIN", nil, nil, nil) == SQLITE_OK else {
            throw SQLiteError.prepare(String(cString: sqlite3_errmsg(source)))
        }
        var readable = sqlite3_exec(source, "SELECT count(*) FROM sqlite_schema", nil, nil, nil)
        while readable == SQLITE_BUSY || readable == SQLITE_LOCKED {
            try Task.checkCancellation()
            guard ContinuousClock.now < deadline else { throw SQLiteError.timeout(path.lastPathComponent) }
            Thread.sleep(forTimeInterval: 0.005)
            readable = sqlite3_exec(source, "SELECT count(*) FROM sqlite_schema", nil, nil, nil)
        }
        return readable
    }

    private static func backupCheckpointed(
        _ path: URL, to copy: URL, deadline: ContinuousClock.Instant
    ) throws {
        let wal = URL(fileURLWithPath: path.path + "-wal")
        let journal = URL(fileURLWithPath: path.path + "-journal")
        let manager = FileManager.default
        guard !manager.fileExists(atPath: wal.path), !manager.fileExists(atPath: journal.path),
            let before = UsageCache.stamp(for: path)
        else { throw SQLiteError.open(path.lastPathComponent) }
        try manager.copyItem(at: path, to: copy)
        guard before == UsageCache.stamp(for: path), !manager.fileExists(atPath: wal.path),
            !manager.fileExists(atPath: journal.path)
        else { throw SQLiteError.busy(path.lastPathComponent) }
        // Banco checkpointado sem auxiliares: abrir apenas a copia em escrita.
        var destination: OpaquePointer?
        guard sqlite3_open(copy.path, &destination) == SQLITE_OK, let destination else {
            sqlite3_close(destination)
            throw SQLiteError.open(copy.lastPathComponent)
        }
        defer { sqlite3_close(destination) }
        guard sqlite3_exec(destination, "PRAGMA journal_mode=DELETE", nil, nil, nil) == SQLITE_OK else {
            throw SQLiteError.prepare(String(cString: sqlite3_errmsg(destination)))
        }
        let check = try query(
            copy, sql: "PRAGMA quick_check",
            timeout: ContinuousClock.now.duration(to: deadline))
        guard check.count == 1, check.first?["quick_check"] == "ok" else {
            throw SQLiteError.prepare("Snapshot sem WAL falhou na validacao de integridade")
        }
        try Task.checkCancellation()
        guard ContinuousClock.now < deadline else { throw SQLiteError.timeout(path.lastPathComponent) }
        AppLog.loader.notice("Snapshot de banco sem WAL: \(path.lastPathComponent, privacy: .public)")
    }
}
