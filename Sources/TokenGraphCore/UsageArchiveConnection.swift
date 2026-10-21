import Darwin
import Foundation
import SQLite3

extension UsageArchive {
    static func withCoordination<T>(_ url: URL, exclusive: Bool, _ body: () throws -> T) throws -> T {
        let descriptor = open(url.path + ".lock", O_CREAT | O_RDWR, mode_t(0o600))
        guard descriptor >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        defer { close(descriptor) }
        let operation = exclusive ? LOCK_EX | LOCK_NB : LOCK_SH | LOCK_NB
        guard flock(descriptor, operation) == 0 else {
            throw Failure.sqlite("Historico em uso por outra instancia; arquivo preservado")
        }
        defer { flock(descriptor, LOCK_UN) }
        return try body()
    }

    static func withReplacementLock<T>(_ url: URL, _ body: (Int32?) throws -> T) throws -> T {
        guard FileManager.default.fileExists(atPath: url.path) else { return try body(nil) }
        let descriptor = open(url.path, O_RDWR)
        guard descriptor >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        defer { close(descriptor) }
        var record = Darwin.flock()
        record.l_type = Int16(F_WRLCK)
        record.l_whence = Int16(SEEK_SET)
        record.l_start = 0x4000_0000
        record.l_len = 512
        guard fcntl(descriptor, F_SETLK, &record) == 0 else {
            throw Failure.sqlite("Banco SQLite aberto por outro processo; arquivo preservado")
        }
        defer {
            record.l_type = Int16(F_UNLCK)
            if fcntl(descriptor, F_SETLK, &record) == -1 {
                AppLog.cache.error("Falha ao liberar bloqueio de recuperacao SQLite")
            }
        }
        return try body(descriptor)
    }

    static func withDatabase<T>(
        _ url: URL, writing: Bool, timeout: Duration? = nil,
        body: (OpaquePointer, SuspendingClock.Instant) throws -> T
    ) throws -> T {
        if writing {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true
            )
        }
        return try withCoordination(url, exclusive: false) {
            guard !recoveryPending(at: url) else {
                throw Failure.sqlite("Recuperacao pendente; leitura e gravacao aguardam retomada")
            }
            // Leitura segue a mesma politica das fontes das ferramentas: prazo pelo
            // tamanho do arquivo e segunda tentativa com prazo maior antes de falhar.
            // O progress handler interrompe por prazo OU cancelamento: cancelado
            // vira CancellationError (sem segunda tentativa e sem "tempo limite").
            do {
                guard !writing else { return try withConnection(url, writing: true, timeout: timeout, body: body) }
                return try UsageLoaders.withTimeoutRetry("Historico") {
                    try Task.checkCancellation()
                    return try withConnection(url, writing: false, timeout: timeout, body: body)
                }
            } catch where Task.isCancelled {
                throw CancellationError()
            }
        }
    }

    static func withConnection<T>(
        _ url: URL, writing: Bool, timeout: Duration? = nil,
        body: (OpaquePointer, SuspendingClock.Instant) throws -> T
    ) throws -> T {
        let existed = FileManager.default.fileExists(atPath: url.path)
        var pointer: OpaquePointer?
        let access = writing ? SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE : SQLITE_OPEN_READONLY
        let flags = access | SQLITE_OPEN_FULLMUTEX
        guard sqlite3_open_v2(url.path, &pointer, flags, nil) == SQLITE_OK, let database = pointer else {
            let detail =
                pointer.map { String(cString: sqlite3_errmsg($0)) } ?? "Nao foi possivel abrir o arquivo"
            sqlite3_close(pointer)
            throw Failure.sqlite(detail)
        }
        defer { sqlite3_close(database) }
        let padrao: Duration = writing ? .seconds(60) * SQLite.timeoutScale : SQLite.readTimeout(for: url)
        // Prazo explicito tambem cresce na segunda tentativa (`withTimeoutRetry`):
        // sem isso a regravacao que estourou repetia com o mesmo prazo.
        var deadline = SuspendingClock.now.advanced(by: timeout.map { $0 * SQLite.timeoutScale } ?? padrao)
        return try withUnsafeMutablePointer(to: &deadline) { limit in
            sqlite3_progress_handler(
                database, 1_000,
                { context in
                    guard let context else { return 1 }
                    let deadline = context.assumingMemoryBound(to: SuspendingClock.Instant.self).pointee
                    return Task.isCancelled || SuspendingClock.now >= deadline ? 1 : 0
                }, limit)
            sqlite3_busy_handler(
                database,
                { context, _ in
                    guard let context else { return 0 }
                    let deadline = context.assumingMemoryBound(to: SuspendingClock.Instant.self).pointee
                    guard !Task.isCancelled, SuspendingClock.now < deadline else { return 0 }
                    Thread.sleep(forTimeInterval: 0.005)
                    return 1
                }, limit)
            defer {
                sqlite3_progress_handler(database, 0, nil, nil)
                sqlite3_busy_handler(database, nil, nil)
            }
            let version = try checkedSchema(database, at: url, writing: writing, existed: existed)
            if writing {
                try registerRawUsageMerge(database)
                try prepareSchema(database, version: version)
            }
            return try body(database, limit.pointee)
        }
    }

}
