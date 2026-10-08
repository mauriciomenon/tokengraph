import Darwin
import Foundation
import SQLite3

extension UsageArchive {
    static func backup(
        from url: URL, to destination: URL,
        afterRemovingAuxiliary: (() throws -> Void)? = nil
    ) throws {
        guard url.standardizedFileURL != destination.standardizedFileURL else {
            throw Failure.sqlite("Destino de backup igual a origem")
        }
        try resumeRecovery(at: destination)
        let temporary = try withCoordination(url, exclusive: false) { try SQLite.onlineBackup(of: url) }
        defer {
            do { try FileManager.default.removeItem(at: temporary.deletingLastPathComponent()) } catch {
                AppLog.cache.error(
                    "Falha ao limpar backup historico: \(error.localizedDescription, privacy: .public)")
            }
        }
        try validate(at: temporary)
        try publishValidatedCopy(
            temporary, to: destination, replacingValid: true,
            afterRemovingAuxiliary: afterRemovingAuxiliary)
    }

    static func recover(
        from backup: URL, to destination: URL,
        afterRemovingAuxiliary: (() throws -> Void)? = nil
    ) throws {
        if try resumeRecovery(at: destination) { return }
        guard backup.standardizedFileURL != destination.standardizedFileURL else {
            throw Failure.sqlite("Origem de recuperacao igual ao destino")
        }
        try resumeRecovery(at: backup)
        try validate(at: backup)
        let copy = try withCoordination(backup, exclusive: false) { try SQLite.onlineBackup(of: backup) }
        defer {
            do { try FileManager.default.removeItem(at: copy.deletingLastPathComponent()) } catch {
                AppLog.cache.error(
                    "Falha ao limpar recuperacao temporaria: \(error.localizedDescription, privacy: .public)")
            }
        }
        try validate(at: copy)
        try publishValidatedCopy(copy, to: destination, afterRemovingAuxiliary: afterRemovingAuxiliary)
        AppLog.cache.warning(
            "Historico recuperado de backup validado; arquivos existentes preservados para auditoria")
    }

    static func validate(at url: URL, coordinated: Bool = true) throws {
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw Failure.sqlite("Backup historico ausente")
        }
        let checkBody: (OpaquePointer, ContinuousClock.Instant) throws -> Void = { database, deadline in
            try execute(database, "BEGIN")
            defer { rollback(database) }
            let check = try prepare(database, "PRAGMA quick_check")
            defer { sqlite3_finalize(check) }
            guard sqlite3_step(check) == SQLITE_ROW else { throw databaseError(database) }
            guard text(check, 0) == "ok" else {
                throw Failure.corrupt(text(check, 0) ?? "Integridade invalida")
            }
            guard let descriptor = try descriptor(database) else {
                throw Failure.corrupt("Descritor historico ausente")
            }
            let snapshot = try decodeDescriptor(descriptor.0)
            if let expected = snapshot.activeEventCount,
                expected != (try eventCount(database, generation: descriptor.1)) {
                throw Failure.corrupt("Contagem do snapshot diverge do descritor")
            }
            _ = try readEvents(
                database, sql: "SELECT \(eventColumns) FROM usage_events", deadline: deadline,
                retainEvents: false)
            try validateTotals(database, deadline: deadline)
        }
        if coordinated {
            try withDatabase(url, writing: false, body: checkBody)
        } else {
            try withConnection(url, writing: false, body: checkBody)
        }
    }

    static func validateTotals(_ database: OpaquePointer, deadline: ContinuousClock.Instant) throws {
        try Task.checkCancellation()
        let totals = try prepare(database, """
            SELECT SUM(input_tokens),SUM(output_tokens),SUM(cache_tokens),SUM(total_tokens)
            FROM usage_events WHERE superseded_by IS NULL
            """)
        defer { sqlite3_finalize(totals) }
        guard sqlite3_step(totals) == SQLITE_ROW else {
            try Task.checkCancellation()
            throw databaseError(database)
        }
        try Task.checkCancellation()
        guard ContinuousClock.now < deadline else {
            throw Failure.timeout("Tempo limite ao validar totais do historico")
        }
    }
}
