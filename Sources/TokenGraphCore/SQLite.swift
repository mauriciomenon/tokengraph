import Foundation
import SQLite3

#if canImport(Darwin)
    import Darwin
#elseif canImport(Glibc)
    import Glibc
#endif

enum SQLite {
    static let temporaryCleanup: Void = cleanupTemporaryBackups()

    static func cleanupTemporaryBackups(in root: URL = FileManager.default.temporaryDirectory) {
        do {
            let folders = try FileManager.default.contentsOfDirectory(
                at: root,
                includingPropertiesForKeys: [.isDirectoryKey])
            for folder in folders where folder.lastPathComponent.hasPrefix("tokengraph-sqlite-") {
                let suffix = folder.lastPathComponent.dropFirst("tokengraph-sqlite-".count)
                guard let separator = suffix.firstIndex(of: "-"),
                    let pid = Int32(suffix[..<separator]), pid > 0,
                    UUID(uuidString: String(suffix[suffix.index(after: separator)...])) != nil,
                    try folder.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true
                else { continue }
                // EPERM significa processo existente; apenas ESRCH autoriza limpeza.
                guard kill(pid, 0) == -1, errno == ESRCH else { continue }
                do { try FileManager.default.removeItem(at: folder) } catch {
                    AppLog.loader.error(
                        """
                        falha ao remover backup abandonado: \
                        \(error.localizedDescription, privacy: .public)
                        """)
                }
            }
        } catch {
            AppLog.loader.error(
                "falha ao localizar backups temporarios: \(error.localizedDescription, privacy: .public)")
        }
    }

    final class ReadSession {
        fileprivate var database: OpaquePointer?
        fileprivate let deadline: SuspendingClock.Instant
        fileprivate let name: String
        fileprivate(set) var sourceURL: URL

        fileprivate init(database: OpaquePointer, deadline: SuspendingClock.Instant, path: URL) {
            self.database = database
            self.deadline = deadline
            self.name = path.lastPathComponent
            self.sourceURL = path
        }

        fileprivate func check() throws {
            try Task.checkCancellation()
            guard SuspendingClock.now < deadline else { throw SQLiteError.timeout(name) }
        }

        fileprivate func close() {
            guard let database else { return }
            sqlite3_progress_handler(database, 0, nil, nil)
            sqlite3_busy_handler(database, nil, nil)
            if sqlite3_get_autocommit(database) == 0,
                sqlite3_exec(database, "ROLLBACK", nil, nil, nil) != SQLITE_OK {
                AppLog.loader.error(
                    """
                    Falha ao encerrar snapshot: \
                    \(String(cString: sqlite3_errmsg(database)), privacy: .public)
                    """)
            }
            if sqlite3_close(database) != SQLITE_OK {
                AppLog.loader.error("Falha ao fechar conexao SQLite: \(self.name, privacy: .public)")
            }
            self.database = nil
        }
    }

    static func forEachRow(
        _ path: URL, sql: String, bind: [String] = [], timeout: Duration? = nil,
        _ body: ([String: String]) throws -> Void
    ) throws {
        try withSnapshot(of: path, timeout: timeout) { session in
            try forEachRow(session, sql: sql, bind: bind, body)
        }
    }

    static func forEachRow(
        _ session: ReadSession, sql: String, bind: [String] = [],
        _ body: ([String: String]) throws -> Void
    ) throws {
        try session.check()
        guard let database = session.database else { throw SQLiteError.open(session.name) }
        var statement: OpaquePointer?
        let prepared = sqlite3_prepare_v2(database, sql, -1, &statement, nil)
        guard prepared == SQLITE_OK, let statement else {
            throw try queryError(prepared, database: database, session: session)
        }
        defer { sqlite3_finalize(statement) }
        for (index, value) in bind.enumerated() {
            let bound = sqlite3_bind_text(
                statement, Int32(index + 1), value, -1,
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

    static func query(_ path: URL, sql: String, bind: [String] = [], timeout: Duration? = nil)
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

    /// Piso de prazo pelo tamanho do banco: 30 s mais 1 s a cada 10 MB. Fontes
    /// crescem sem aviso; o prazo fixo de 30 s fez o Devin (2,4 GB) parar de
    /// atualizar sem que nada mudasse no codigo.
    static func readTimeout(for path: URL) -> Duration {
        let bytes = (try? path.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        return (.seconds(30) + .seconds(bytes / 10_000_000)) * timeoutScale
    }

    /// Fator dos prazos padrao. A segunda tentativa de uma fonte que estourou
    /// o prazo roda com fator maior (`UsageLoaders.load`).
    @TaskLocal static var timeoutScale = 1

    static func isTimeout(_ error: Error) -> Bool {
        if case SQLiteError.timeout = error { return true }
        if case UsageArchive.Failure.timeout = error { return true }
        if let fallback = error as? SnapshotFallbackError {
            return isTimeout(fallback.primary) || isTimeout(fallback.fallback)
        }
        return false
    }

    /// `timeout` nil usa `readTimeout(for:)`. `onlyWAL`: le no proprio banco so se ele estiver em WAL;
    /// nos outros modos a transacao de leitura aberta durante o parse travaria as gravacoes da propria
    /// ferramenta, entao vai para a copia.
    static func withSnapshot<T>(
        of path: URL, timeout: Duration? = nil, onlyWAL: Bool = false,
        _ body: (ReadSession) throws -> T
    ) throws -> T {
        let deadline = SuspendingClock.now.advanced(by: timeout ?? readTimeout(for: path))
        let session: ReadSession
        var snapshot: URL?
        do {
            let direct = try openSession(path, deadline: deadline)
            if onlyWAL {
                // Modo ilegivel conta como fora do WAL (vai para a copia); cancelamento e prazo esgotado nao.
                var mode: String?
                do {
                    mode = try query(direct, sql: "PRAGMA journal_mode").first?["journal_mode"]
                } catch where error is CancellationError || isTimeout(error) {
                    direct.close()
                    throw error
                } catch {}
                if mode != "wal" {
                    direct.close()
                    throw SQLiteError.notWAL(path.lastPathComponent)
                }
            }
            session = direct
        } catch {
            let first = error
            guard let accessError = first as? SQLiteError else { throw first }
            switch accessError {
            case .open, .busy, .notWAL: break
            case .prepare, .timeout: throw first
            }
            do {
                let copy = try onlineBackup(of: path, timeout: SuspendingClock.now.duration(to: deadline))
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

    private static func openSession(_ path: URL, deadline: SuspendingClock.Instant) throws -> ReadSession {
        try Task.checkCancellation()
        guard SuspendingClock.now < deadline else { throw SQLiteError.timeout(path.lastPathComponent) }
        var database: OpaquePointer?
        let result = sqlite3_open_v2(path.path, &database, SQLITE_OPEN_READONLY | SQLITE_OPEN_FULLMUTEX, nil)
        guard result == SQLITE_OK, let database else {
            sqlite3_close(database)
            throw SQLiteError.open(path.lastPathComponent)
        }
        registerFingerprint(database)
        let session = ReadSession(database: database, deadline: deadline, path: path)
        let context = Unmanaged.passUnretained(session).toOpaque()
        sqlite3_progress_handler(
            database, 1_000,
            { pointer in
                guard let pointer else { return 1 }
                let session = Unmanaged<ReadSession>.fromOpaque(pointer).takeUnretainedValue()
                return Task.isCancelled || SuspendingClock.now >= session.deadline ? 1 : 0
            }, context)
        sqlite3_busy_handler(
            database,
            { pointer, _ in
                guard let pointer else { return 0 }
                let session = Unmanaged<ReadSession>.fromOpaque(pointer).takeUnretainedValue()
                if Task.isCancelled || SuspendingClock.now >= session.deadline { return 0 }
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

    private static func queryError(
        _ code: Int32, database: OpaquePointer,
        session: ReadSession
    ) throws -> SQLiteError {
        try session.check()
        if code == SQLITE_BUSY || code == SQLITE_LOCKED { return .busy(session.name) }
        if code & 0xff == SQLITE_CANTOPEN { return .open(session.name) }
        return .prepare(String(cString: sqlite3_errmsg(database)))
    }

    static func removeSnapshot(_ snapshot: URL) {
        do { try FileManager.default.removeItem(at: snapshot.deletingLastPathComponent()) } catch {
            AppLog.loader.error(
                "falha ao remover snapshot temporario: \(error.localizedDescription, privacy: .public)")
        }
    }

}

enum SQLiteError: LocalizedError {
    case open(String)
    case prepare(String)
    case busy(String)
    case timeout(String)
    /// Banco fora do modo WAL: a leitura vai para a copia (motivo proprio, nao e ocupacao).
    case notWAL(String)

    var errorDescription: String? {
        switch self {
        case .open(let name):
            return "Nao foi possivel abrir \(name)"
        case .prepare(let message):
            return message.isEmpty ? "Consulta SQLite falhou" : "Consulta SQLite falhou: \(message)"
        case .busy(let name):
            return "\(name) esta em uso por outro processo; tente atualizar de novo"
        case .notWAL(let name):
            return "\(name) nao esta em modo WAL; a leitura precisa de uma copia do banco"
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
