import Foundation
import SQLite3

enum SQLite {
    static func forEachRow(_ path: URL, sql: String, bind: [String] = [], _ body: ([String: String]) throws -> Void) throws {
        var database: OpaquePointer?
        let flags = SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX
        guard sqlite3_open_v2(path.path, &database, flags, nil) == SQLITE_OK, let database else {
            sqlite3_close(database)
            throw SQLiteError.open(path.lastPathComponent)
        }
        defer { sqlite3_close(database) }

        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw SQLiteError.prepare(String(cString: sqlite3_errmsg(database)))
        }
        defer { sqlite3_finalize(statement) }

        for (index, value) in bind.enumerated() {
            sqlite3_bind_text(statement, Int32(index + 1), value, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self))
        }

        while sqlite3_step(statement) == SQLITE_ROW {
            var row: [String: String] = [:]
            let columns = sqlite3_column_count(statement)
            for column in 0..<columns {
                let name = String(cString: sqlite3_column_name(statement, column))
                if let pointer = sqlite3_column_text(statement, column) {
                    row[name] = String(cString: pointer)
                }
            }
            try body(row)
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
            let temp = FileManager.default.temporaryDirectory.appendingPathComponent("tokengrafos-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: temp) }
            let copy = temp.appendingPathComponent(path.lastPathComponent)
            try FileManager.default.copyItem(at: path, to: copy)
            for suffix in ["-wal", "-shm"] {
                let companion = URL(fileURLWithPath: path.path + suffix)
                if FileManager.default.fileExists(atPath: companion.path) {
                    try FileManager.default.copyItem(
                        at: companion,
                        to: URL(fileURLWithPath: copy.path + suffix)
                    )
                }
            }
            return try body(copy)
        }
    }
}

enum SQLiteError: Error {
    case open(String)
    case prepare(String)
}
