import Darwin
import Foundation
import SQLite3

extension UsageArchive {
    static func jsonString<Value: Encodable>(_ value: Value, encoder: JSONEncoder) throws -> String {
        let data = try encoder.encode(value)
        guard let string = String(bytes: data, encoding: .utf8) else {
            throw Failure.invalidEvent
        }
        return string
    }

    static func text(_ statement: OpaquePointer, _ column: Int32) -> String? {
        guard let pointer = sqlite3_column_text(statement, column) else { return nil }
        let bytes = UnsafeBufferPointer(start: pointer, count: Int(sqlite3_column_bytes(statement, column)))
        return String(unsafeUninitializedCapacity: bytes.count) {
            _ = $0.initialize(from: bytes)
            return bytes.count
        }
    }

    static func data(_ statement: OpaquePointer, column: Int32) throws -> Data {
        guard let pointer = sqlite3_column_blob(statement, column) else {
            throw Failure.sqlite("Registro historico sem conteudo")
        }
        return Data(bytes: pointer, count: Int(sqlite3_column_bytes(statement, column)))
    }

    static func bindText(_ statement: OpaquePointer, _ index: Int32, _ value: String?) {
        if let value {
            sqlite3_bind_text(statement, index, value, Int32(value.utf8.count), transient)
        } else {
            sqlite3_bind_null(statement, index)
        }
    }

    static func reset(_ statement: OpaquePointer) {
        sqlite3_reset(statement)
        sqlite3_clear_bindings(statement)
    }

    static func databaseError(_ database: OpaquePointer) -> Failure {
        let message = String(cString: sqlite3_errmsg(database))
        let code = sqlite3_errcode(database)
        // O progress handler so interrompe por prazo ou cancelamento.
        if code == SQLITE_INTERRUPT { return .timeout("Tempo limite (interrompido)") }
        return code == SQLITE_CORRUPT || code == SQLITE_NOTADB ? .corrupt(message) : .sqlite(message)
    }

    static func columns(_ database: OpaquePointer, table: String) throws -> Set<String> {
        let statement = try prepare(database, "PRAGMA table_xinfo(\(table))")
        defer { sqlite3_finalize(statement) }
        var names: Set<String> = []
        while true {
            let result = sqlite3_step(statement)
            if result == SQLITE_DONE { return names }
            guard result == SQLITE_ROW, let name = text(statement, 1) else { throw databaseError(database) }
            names.insert(name)
        }
    }

    /// SQL de criacao guardado pelo SQLite, com as colunas acrescentadas por ALTER.
    static func tableDefinition(_ database: OpaquePointer, table: String) throws -> String {
        let statement = try prepare(database, "SELECT sql FROM sqlite_master WHERE type='table' AND name=?1")
        defer { sqlite3_finalize(statement) }
        bindText(statement, 1, table)
        guard sqlite3_step(statement) == SQLITE_ROW, let sql = text(statement, 0) else {
            throw databaseError(database)
        }
        return sql
    }

    static func prepare(_ database: OpaquePointer, _ sql: String) throws -> OpaquePointer {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw databaseError(database)
        }
        return statement
    }

    static func stepDone(_ database: OpaquePointer, _ statement: OpaquePointer) throws {
        guard sqlite3_step(statement) == SQLITE_DONE else {
            try Task.checkCancellation()
            throw databaseError(database)
        }
    }

    static func stepValidatedEvent(
        _ database: OpaquePointer, _ statement: OpaquePointer, decoder: JSONDecoder
    ) throws {
        defer { sqlite3_reset(statement) }
        let result = sqlite3_step(statement)
        if result == SQLITE_DONE { return }
        guard result == SQLITE_ROW else {
            try Task.checkCancellation()
            throw databaseError(database)
        }
        _ = try readEvent(statement, decoder: decoder)
        try stepDone(database, statement)
    }

    static func execute(_ database: OpaquePointer, _ sql: String) throws {
        guard sqlite3_exec(database, sql, nil, nil, nil) == SQLITE_OK else {
            try Task.checkCancellation()
            throw databaseError(database)
        }
    }

    static func rollback(_ database: OpaquePointer) {
        if sqlite3_get_autocommit(database) != 0 { return }
        sqlite3_progress_handler(database, 0, nil, nil)
        if sqlite3_exec(database, "ROLLBACK", nil, nil, nil) != SQLITE_OK {
            let detail = String(cString: sqlite3_errmsg(database))
            AppLog.cache.error("Falha ao reverter lote SQLite: \(detail, privacy: .public)")
        }
    }
}
