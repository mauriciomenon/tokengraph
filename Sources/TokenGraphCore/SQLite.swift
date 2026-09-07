import Foundation
import SQLite3

enum SQLite {
    static func forEachRow(_ path: URL, sql: String, bind: [String] = [], _ body: ([String: String]) throws -> Void) throws {
        try withDatabase(path) { database in
            var statement: OpaquePointer?
            guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
                throw SQLiteError.prepare(String(cString: sqlite3_errmsg(database)))
            }
            defer { sqlite3_finalize(statement) }

            for (index, value) in bind.enumerated() {
                sqlite3_bind_text(statement, Int32(index + 1), value, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self))
            }

            while true {
                let step = sqlite3_step(statement)
                if step == SQLITE_ROW {
                    var row: [String: String] = [:]
                    let columns = sqlite3_column_count(statement)
                    for column in 0..<columns {
                        let name = String(cString: sqlite3_column_name(statement, column))
                        if let pointer = sqlite3_column_text(statement, column) {
                            row[name] = String(cString: pointer)
                        }
                    }
                    try body(row)
                    continue
                }
                if step == SQLITE_DONE {
                    break
                }
                if step == SQLITE_BUSY || step == SQLITE_LOCKED {
                    throw SQLiteError.busy(path.lastPathComponent)
                }
                throw SQLiteError.prepare(String(cString: sqlite3_errmsg(database)))
            }
        }
    }

    static func query(_ path: URL, sql: String, bind: [String] = []) throws -> [[String: String]] {
        var rows: [[String: String]] = []
        try forEachRow(path, sql: sql, bind: bind) { rows.append($0) }
        return rows
    }

    static func withSnapshot<T>(of path: URL, _ body: (URL) throws -> T) throws -> T {
        do {
            return try body(path)
        } catch {
            let first = error
            do {
                let snapshot = try onlineBackup(of: path)
                defer { try? FileManager.default.removeItem(at: snapshot.deletingLastPathComponent()) }
                return try body(snapshot)
            } catch {
                throw first
            }
        }
    }

    private static func withDatabase(_ path: URL, _ body: (OpaquePointer) throws -> Void) throws {
        var database: OpaquePointer?
        let flags = SQLITE_OPEN_READONLY | SQLITE_OPEN_FULLMUTEX
        let open = sqlite3_open_v2(path.path, &database, flags, nil)
        guard open == SQLITE_OK, let database else {
            sqlite3_close(database)
            if open == SQLITE_BUSY || open == SQLITE_LOCKED {
                throw SQLiteError.busy(path.lastPathComponent)
            }
            throw SQLiteError.open(path.lastPathComponent)
        }
        defer { sqlite3_close(database) }
        sqlite3_busy_timeout(database, 5_000)
        applyQueryOnly(database)
        try body(database)
    }

    private static func applyQueryOnly(_ database: OpaquePointer) {
        let pragma = "PRAGMA query_only=ON;"
        pragma.withCString { pointer in
            _ = sqlite3_exec(database, pointer, nil, nil, nil)
        }
    }

    /// Cópia consistente via API de backup do SQLite (não copia WAL/SHM soltos).
    private static func onlineBackup(of path: URL) throws -> URL {
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent("tokengraph-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        let copy = temp.appendingPathComponent(path.lastPathComponent)

        var source: OpaquePointer?
        var destination: OpaquePointer?
        let flags = SQLITE_OPEN_READONLY | SQLITE_OPEN_FULLMUTEX
        guard sqlite3_open_v2(path.path, &source, flags, nil) == SQLITE_OK, let source else {
            sqlite3_close(source)
            try? FileManager.default.removeItem(at: temp)
            throw SQLiteError.open(path.lastPathComponent)
        }
        defer { sqlite3_close(source) }
        sqlite3_busy_timeout(source, 5_000)

        guard sqlite3_open(copy.path, &destination) == SQLITE_OK, let destination else {
            sqlite3_close(destination)
            try? FileManager.default.removeItem(at: temp)
            throw SQLiteError.open(copy.lastPathComponent)
        }
        defer { sqlite3_close(destination) }

        guard let backup = sqlite3_backup_init(destination, "main", source, "main") else {
            try? FileManager.default.removeItem(at: temp)
            throw SQLiteError.prepare(String(cString: sqlite3_errmsg(destination)))
        }
        defer { sqlite3_backup_finish(backup) }

        while true {
            let step = sqlite3_backup_step(backup, 256)
            if step == SQLITE_DONE {
                break
            }
            if step == SQLITE_BUSY || step == SQLITE_LOCKED {
                Thread.sleep(forTimeInterval: 0.05)
                continue
            }
            if step != SQLITE_OK {
                try? FileManager.default.removeItem(at: temp)
                throw SQLiteError.prepare(String(cString: sqlite3_errmsg(destination)))
            }
        }
        return copy
    }
}

enum SQLiteError: LocalizedError {
    case open(String)
    case prepare(String)
    case busy(String)

    var errorDescription: String? {
        switch self {
        case .open(let name):
            return "Não foi possível abrir \(name)"
        case .prepare(let message):
            return message.isEmpty ? "Consulta SQLite falhou" : "Consulta SQLite falhou: \(message)"
        case .busy(let name):
            return "\(name) está em uso por outro processo; tente atualizar de novo"
        }
    }
}
