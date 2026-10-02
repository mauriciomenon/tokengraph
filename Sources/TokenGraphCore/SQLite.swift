import Foundation
import SQLite3

enum SQLite {
    static func forEachRow(_ path: URL, sql: String, bind: [String] = [], _ body: ([String: String]) throws -> Void)
        throws {
        try withDatabase(path) { database in
            var statement: OpaquePointer?
            guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
                throw SQLiteError.prepare(String(cString: sqlite3_errmsg(database)))
            }
            defer { sqlite3_finalize(statement) }

            for (index, value) in bind.enumerated() {
                sqlite3_bind_text(
                    statement, Int32(index + 1), value, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self))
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

    static func withSnapshot<T>(of path: URL, timeout: Duration = .seconds(5), _ body: (URL) throws -> T) throws -> T {
        do {
            return try body(path)
        } catch {
            let first = error
            // Erro de SQL (tabela ausente depois de uma mudanca de esquema)
            // falha identico na copia: copiar centenas de MB para isso repetia a
            // copia a cada recarga.
            if case SQLiteError.prepare = first { throw first }
            do {
                let snapshot = try onlineBackup(of: path, timeout: timeout)
                defer { try? FileManager.default.removeItem(at: snapshot.deletingLastPathComponent()) }
                return try body(snapshot)
            } catch {
                // Falha identica nas duas passadas: erro original preserva o
                // tipo para quem padroniza; diferente, diagnostico combinado.
                if error.localizedDescription == first.localizedDescription {
                    throw first
                }
                throw SnapshotFallbackError(primary: first, fallback: error)
            }
        }
    }

    private static func withDatabase(_ path: URL, _ body: (OpaquePointer) throws -> Void) throws {
        // Somente-leitura primeiro: abrir um banco de OUTRA ferramenta em
        // leitura-escrita faz o SQLite recuperar o WAL na abertura e, ao fechar a
        // ultima conexao, checkpointar o `-wal` dentro do banco e apagar os
        // auxiliares — ou seja, a leitura alteraria o arquivo do usuario e ainda
        // invalidaria o proprio carimbo. Leitura-escrita com `PRAGMA query_only`
        // fica como reserva para o caso que motivou a escada: banco em WAL sem o
        // `-shm` (banco parado), em pasta onde o arquivo compartilhado nao pode
        // ser criado pelo open somente-leitura.
        var ultimoErro: Int32 = SQLITE_ERROR
        for flags in [
            SQLITE_OPEN_READONLY | SQLITE_OPEN_FULLMUTEX,
            SQLITE_OPEN_READWRITE | SQLITE_OPEN_FULLMUTEX,
        ] {
            var database: OpaquePointer?
            let open = sqlite3_open_v2(path.path, &database, flags, nil)
            guard open == SQLITE_OK, let database else {
                sqlite3_close(database)
                ultimoErro = open
                continue
            }
            defer { sqlite3_close(database) }
            sqlite3_busy_timeout(database, 5_000)
            if flags & SQLITE_OPEN_READWRITE != 0, !applyQueryOnly(database) {
                AppLog.loader.error("PRAGMA query_only falhou em \(path.lastPathComponent, privacy: .public)")
            }
            try body(database)
            return
        }
        if ultimoErro == SQLITE_BUSY || ultimoErro == SQLITE_LOCKED {
            throw SQLiteError.busy(path.lastPathComponent)
        }
        throw SQLiteError.open(path.lastPathComponent)
    }

    @discardableResult
    private static func applyQueryOnly(_ database: OpaquePointer) -> Bool {
        let pragma = "PRAGMA query_only=ON;"
        return pragma.withCString { pointer in
            sqlite3_exec(database, pointer, nil, nil, nil) == SQLITE_OK
        }
    }

    /// Cópia consistente via API de backup do SQLite (não copia WAL/SHM soltos).
    static func onlineBackup(of path: URL, timeout: Duration = .seconds(5)) throws -> URL {
        let deadline = ContinuousClock.now.advanced(by: timeout)
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent("tokengraph-\(UUID().uuidString)")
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
            guard ContinuousClock.now < deadline else { throw SQLiteError.busy(name) }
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

/// Leitura direta e snapshot falharam: diagnostico preserva as duas causas,
/// em vez de descartar a do fallback.
struct SnapshotFallbackError: LocalizedError {
    let primary: Error
    let fallback: Error

    var errorDescription: String? {
        let primaryText = primary.localizedDescription
        let fallbackText = fallback.localizedDescription
        return primaryText == fallbackText
            ? primaryText
            : "\(primaryText); falha tambem no snapshot: \(fallbackText)"
    }
}
