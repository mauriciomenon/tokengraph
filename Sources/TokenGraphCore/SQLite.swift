import Foundation
import SQLite3
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

enum SQLite {
    private static let temporaryCleanup: Void = cleanupTemporaryBackups()

    static func cleanupTemporaryBackups(in root: URL = FileManager.default.temporaryDirectory) {
        do {
            let folders = try FileManager.default.contentsOfDirectory(at: root,
                includingPropertiesForKeys: [.isDirectoryKey])
            for folder in folders where folder.lastPathComponent.hasPrefix("tokengraph-sqlite-") {
                let suffix = folder.lastPathComponent.dropFirst("tokengraph-sqlite-".count)
                guard let separator = suffix.firstIndex(of: "-"),
                      let pid = Int32(suffix[..<separator]), pid > 0,
                      UUID(uuidString: String(suffix[suffix.index(after: separator)...])) != nil,
                      try folder.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true else { continue }
                // EPERM significa processo existente; apenas ESRCH autoriza limpeza.
                guard kill(pid, 0) == -1, errno == ESRCH else { continue }
                do { try FileManager.default.removeItem(at: folder) } catch {
                    AppLog.loader.error("falha ao remover backup abandonado: \(error.localizedDescription, privacy: .public)")
                }
            }
        } catch {
            AppLog.loader.error("falha ao localizar backups temporarios: \(error.localizedDescription, privacy: .public)")
        }
    }

    final class ReadSession {
        fileprivate var database: OpaquePointer?
        fileprivate let deadline: ContinuousClock.Instant
        fileprivate let name: String
        fileprivate(set) var sourceURL: URL

        fileprivate init(database: OpaquePointer, deadline: ContinuousClock.Instant, path: URL) {
            self.database = database
            self.deadline = deadline
            self.name = path.lastPathComponent
            self.sourceURL = path
        }

        fileprivate func check() throws {
            try Task.checkCancellation()
            guard ContinuousClock.now < deadline else { throw SQLiteError.timeout(name) }
        }

        fileprivate func close() {
            guard let database else { return }
            sqlite3_progress_handler(database, 0, nil, nil)
            sqlite3_busy_handler(database, nil, nil)
            if sqlite3_get_autocommit(database) == 0,
               sqlite3_exec(database, "ROLLBACK", nil, nil, nil) != SQLITE_OK {
                AppLog.loader.error("Falha ao encerrar snapshot: \(String(cString: sqlite3_errmsg(database)), privacy: .public)")
            }
            if sqlite3_close(database) != SQLITE_OK {
                AppLog.loader.error("Falha ao fechar conexao SQLite: \(self.name, privacy: .public)")
            }
            self.database = nil
        }
    }

    static func forEachRow(_ path: URL, sql: String, bind: [String] = [], timeout: Duration = .seconds(5),
                           _ body: ([String: String]) throws -> Void) throws {
        try withSnapshot(of: path, timeout: timeout) { session in
            try forEachRow(session, sql: sql, bind: bind, body)
        }
    }

    static func forEachRow(_ session: ReadSession, sql: String, bind: [String] = [],
                           _ body: ([String: String]) throws -> Void) throws {
        try session.check()
        guard let database = session.database else { throw SQLiteError.open(session.name) }
        var statement: OpaquePointer?
        let prepared = sqlite3_prepare_v2(database, sql, -1, &statement, nil)
        guard prepared == SQLITE_OK, let statement else {
            throw try queryError(prepared, database: database, session: session)
        }
        defer { sqlite3_finalize(statement) }
        for (index, value) in bind.enumerated() {
            let bound = sqlite3_bind_text(statement, Int32(index + 1), value, -1,
                                         unsafeBitCast(-1, to: sqlite3_destructor_type.self))
            guard bound == SQLITE_OK else {
                throw try queryError(bound, database: database, session: session)
            }
        }
        while true {
            try session.check()
            let step = sqlite3_step(statement)
            if step == SQLITE_DONE { return }
            guard step == SQLITE_ROW else {
                throw try queryError(step, database: database, session: session)
            }
            var row: [String: String] = [:]
            for column in 0..<sqlite3_column_count(statement) {
                let name = String(cString: sqlite3_column_name(statement, column))
                if let pointer = sqlite3_column_text(statement, column) {
                    row[name] = String(cString: pointer)
                }
            }
            try body(row)
        }
    }

    static func query(_ path: URL, sql: String, bind: [String] = [], timeout: Duration = .seconds(5))
        throws -> [[String: String]] {
        var rows: [[String: String]] = []
        try forEachRow(path, sql: sql, bind: bind, timeout: timeout) { rows.append($0) }
        return rows
    }

    static func query(_ session: ReadSession, sql: String, bind: [String] = []) throws -> [[String: String]] {
        var rows: [[String: String]] = []
        try forEachRow(session, sql: sql, bind: bind) { rows.append($0) }
        return rows
    }

    static func withSnapshot<T>(of path: URL, timeout: Duration = .seconds(5),
                                _ body: (ReadSession) throws -> T) throws -> T {
        let deadline = ContinuousClock.now.advanced(by: timeout)
        let session: ReadSession
        var snapshot: URL?
        do {
            session = try openSession(path, deadline: deadline)
        } catch {
            let first = error
            guard let accessError = first as? SQLiteError else { throw first }
            switch accessError {
            case .open, .busy: break
            case .prepare, .timeout: throw first
            }
            do {
                let copy = try onlineBackup(of: path, timeout: ContinuousClock.now.duration(to: deadline))
                snapshot = copy
                session = try openSession(copy, deadline: deadline)
                session.sourceURL = path
            } catch {
                if let snapshot { removeSnapshot(snapshot) }
                throw SnapshotFallbackError(primary: first, fallback: error)
            }
        }
        defer {
            session.close()
            if let snapshot { removeSnapshot(snapshot) }
        }
        // O callback roda uma vez: validacao ou resultado parcial nao e repetido.
        let result = try body(session)
        try session.check()
        return result
    }

    private static func openSession(_ path: URL, deadline: ContinuousClock.Instant) throws -> ReadSession {
        try Task.checkCancellation()
        guard ContinuousClock.now < deadline else { throw SQLiteError.timeout(path.lastPathComponent) }
        var database: OpaquePointer?
        let result = sqlite3_open_v2(path.path, &database, SQLITE_OPEN_READONLY | SQLITE_OPEN_FULLMUTEX, nil)
        guard result == SQLITE_OK, let database else {
            sqlite3_close(database)
            throw SQLiteError.open(path.lastPathComponent)
        }
        let session = ReadSession(database: database, deadline: deadline, path: path)
        let context = Unmanaged.passUnretained(session).toOpaque()
        sqlite3_progress_handler(database, 1_000, { pointer in
            guard let pointer else { return 1 }
            let session = Unmanaged<ReadSession>.fromOpaque(pointer).takeUnretainedValue()
            return Task.isCancelled || ContinuousClock.now >= session.deadline ? 1 : 0
        }, context)
        sqlite3_busy_handler(database, { pointer, _ in
            guard let pointer else { return 0 }
            let session = Unmanaged<ReadSession>.fromOpaque(pointer).takeUnretainedValue()
            if Task.isCancelled || ContinuousClock.now >= session.deadline { return 0 }
            Thread.sleep(forTimeInterval: 0.005)
            return 1
        }, context)
        do {
            for sql in ["PRAGMA query_only=ON", "BEGIN", "SELECT count(*) FROM sqlite_schema"] {
                let executed = sqlite3_exec(database, sql, nil, nil, nil)
                guard executed == SQLITE_OK else {
                    throw try queryError(executed, database: database, session: session)
                }
            }
            return session
        } catch {
            session.close()
            throw error
        }
    }

    private static func queryError(_ code: Int32, database: OpaquePointer,
                                   session: ReadSession) throws -> SQLiteError {
        try session.check()
        if code == SQLITE_BUSY || code == SQLITE_LOCKED { return .busy(session.name) }
        if code & 0xff == SQLITE_CANTOPEN { return .open(session.name) }
        return .prepare(String(cString: sqlite3_errmsg(database)))
    }

    private static func removeSnapshot(_ snapshot: URL) {
        do { try FileManager.default.removeItem(at: snapshot.deletingLastPathComponent()) } catch {
            AppLog.loader.error("falha ao remover snapshot temporario: \(error.localizedDescription, privacy: .public)")
        }
    }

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
        defer {
            if !completed {
                do { try FileManager.default.removeItem(at: temp) } catch {
                    AppLog.loader.error("falha ao remover backup temporario: \(error.localizedDescription, privacy: .public)")
                }
            }
        }

        var source: OpaquePointer?
        var destination: OpaquePointer?
        let flags = SQLITE_OPEN_READONLY | SQLITE_OPEN_FULLMUTEX
        guard sqlite3_open_v2(path.path, &source, flags, nil) == SQLITE_OK, let source else {
            sqlite3_close(source)
            throw SQLiteError.open(path.lastPathComponent)
        }
        defer { sqlite3_close(source) }
        sqlite3_busy_timeout(source, 50)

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
        if readable & 0xff == SQLITE_CANTOPEN {
            let wal = URL(fileURLWithPath: path.path + "-wal")
            let journal = URL(fileURLWithPath: path.path + "-journal")
            let manager = FileManager.default
            guard !manager.fileExists(atPath: wal.path), !manager.fileExists(atPath: journal.path),
                  let before = UsageCache.stamp(for: path) else { throw SQLiteError.open(path.lastPathComponent) }
            try manager.copyItem(at: path, to: copy)
            guard before == UsageCache.stamp(for: path), !manager.fileExists(atPath: wal.path),
                  !manager.fileExists(atPath: journal.path) else { throw SQLiteError.busy(path.lastPathComponent) }
            // Banco checkpointado sem auxiliares: abrir apenas a copia em escrita.
            guard sqlite3_open(copy.path, &destination) == SQLITE_OK, let destination else {
                sqlite3_close(destination)
                throw SQLiteError.open(copy.lastPathComponent)
            }
            defer { sqlite3_close(destination) }
            guard sqlite3_exec(destination, "PRAGMA journal_mode=DELETE", nil, nil, nil) == SQLITE_OK else {
                throw SQLiteError.prepare(String(cString: sqlite3_errmsg(destination)))
            }
            let check = try query(copy, sql: "PRAGMA quick_check",
                                  timeout: ContinuousClock.now.duration(to: deadline))
            guard check.count == 1, check.first?["quick_check"] == "ok" else {
                throw SQLiteError.prepare("Snapshot sem WAL falhou na validacao de integridade")
            }
            try Task.checkCancellation()
            guard ContinuousClock.now < deadline else { throw SQLiteError.timeout(path.lastPathComponent) }
            AppLog.loader.notice("Snapshot de banco sem WAL: \(path.lastPathComponent, privacy: .public)")
            completed = true
            return copy
        }
        guard readable == SQLITE_OK else {
            if readable == SQLITE_BUSY || readable == SQLITE_LOCKED { throw SQLiteError.busy(path.lastPathComponent) }
            throw SQLiteError.prepare(String(cString: sqlite3_errmsg(source)))
        }

        guard sqlite3_open(copy.path, &destination) == SQLITE_OK, let destination else {
            sqlite3_close(destination)
            throw SQLiteError.open(copy.lastPathComponent)
        }
        defer { sqlite3_close(destination) }

        try copyPages(source: source, destination: destination, deadline: deadline, name: path.lastPathComponent)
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

}

enum SQLiteError: LocalizedError {
    case open(String)
    case prepare(String)
    case busy(String)
    case timeout(String)

    var errorDescription: String? {
        switch self {
        case .open(let name):
            return "Nao foi possivel abrir \(name)"
        case .prepare(let message):
            return message.isEmpty ? "Consulta SQLite falhou" : "Consulta SQLite falhou: \(message)"
        case .busy(let name):
            return "\(name) esta em uso por outro processo; tente atualizar de novo"
        case .timeout(let name):
            return "Tempo limite excedido ao ler \(name)"
        }
    }
}

/// Leitura direta e snapshot falharam: diagnostico preserva as duas causas,
/// em vez de descartar a do fallback.
struct SnapshotFallbackError: LocalizedError {
    let primary: Error
    let fallback: Error

    var errorDescription: String? {
        let primaryText = primary.localizedDescription
        let fallbackText = fallback.localizedDescription
        return "\(primaryText); falha tambem no snapshot: \(fallbackText)"
    }
}
