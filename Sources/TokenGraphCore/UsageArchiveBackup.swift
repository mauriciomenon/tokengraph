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
        try preserveBackupBeforeLoss(destination, replacement: temporary)
        keepWeeklyCopy(of: destination)
        try publishValidatedCopy(
            temporary, to: destination, replacingValid: true,
            afterRemovingAuxiliary: afterRemovingAuxiliary)
    }

    /// Uma copia por semana do backup que esta para ser substituido, ao lado dele (`usage-backup-semana-AAAA-Www`).
    /// O backup diario sempre sobrescreve o anterior; sem a copia semanal, um erro que passasse na validacao
    /// contaminaria a unica copia. E uma copia inteira (o backup diario e gravado como arquivo novo, entao a
    /// copia nao compartilha blocos com ele): custa o tamanho do banco por semana, e o app nunca a apaga.
    /// So guarda copia legivel (um backup corrompido nao ocupa o lugar da semana) e so a publica depois de
    /// pronta. Falha aqui nao impede o backup diario.
    static func keepWeeklyCopy(of destination: URL, now: Date = Date()) {
        guard FileManager.default.fileExists(atPath: destination.path) else { return }
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = .current
        let parts = calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: now)
        guard let year = parts.yearForWeekOfYear, let week = parts.weekOfYear else { return }
        let name = destination.deletingPathExtension().lastPathComponent
            + "-semana-\(year)-W" + String(format: "%02d", week) + ".sqlite3"
        let directory = destination.deletingLastPathComponent()
        let copy = directory.appendingPathComponent(name)
        guard !FileManager.default.fileExists(atPath: copy.path) else { return }
        let partial = directory.appendingPathComponent(name + ".parcial")
        do {
            _ = try rowsByTool(at: destination)
            try? FileManager.default.removeItem(at: partial)  // sobra de uma tentativa interrompida
            try withCoordination(destination, exclusive: false) {
                try FileManager.default.copyItem(at: destination, to: partial)
            }
            try FileManager.default.moveItem(at: partial, to: copy)
            AppLog.cache.notice("Copia semanal do backup guardada em \(copy.path, privacy: .public)")
        } catch {
            try? FileManager.default.removeItem(at: partial)
            AppLog.cache.error("Copia semanal do backup nao guardada: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// O historico so cresce (linhas saem da geracao ativa, nunca do banco).
    /// Backup novo com menos linhas de alguma ferramenta que o atual perdeu
    /// dados: o atual e guardado ao lado, com data, antes de ser substituido.
    static func preserveBackupBeforeLoss(_ destination: URL, replacement: URL) throws {
        guard FileManager.default.fileExists(atPath: destination.path) else { return }
        let current: [String: Int]
        let currentActive: [String: AuditTotal]
        do {
            current = try rowsByTool(at: destination)
            currentActive = try activeTotalsByTool(at: destination)
        } catch where isCorruption(error) {
            return  // publishValidatedCopy guarda o arquivo corrompido antes de trocar
        }
        let incoming = try rowsByTool(at: replacement)
        let incomingActive = try activeTotalsByTool(at: replacement)
        // Contar linhas nao basta: linha marcada como substituida ou com menos tokens mantem a contagem.
        let lostRows = current.filter { incoming[$0.key, default: 0] < $0.value }.keys
        let lostActive = currentActive.filter { tool, total in
            let now = incomingActive[tool] ?? AuditTotal(events: 0, tokens: 0)
            return now.events < total.events || now.tokens < total.tokens
        }.keys
        let lost = Set(lostRows).union(lostActive).sorted()
        guard !lost.isEmpty else { return }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd'T'HHmmss"
        let name = destination.deletingPathExtension().lastPathComponent
            + "-" + formatter.string(from: Date()) + "-antes-perda.sqlite3"
        let kept = destination.deletingLastPathComponent().appendingPathComponent(name)
        try withCoordination(destination, exclusive: false) {
            try FileManager.default.copyItem(at: destination, to: kept)
        }
        AppLog.cache.error("""
            Backup novo perderia linhas de \(lost.joined(separator: ", "), privacy: .public); \
            anterior guardado em \(kept.path, privacy: .public)
            """)
    }

    /// Eventos e tokens ativos (`superseded_by IS NULL`, o que as telas somam) por ferramenta.
    static func activeTotalsByTool(at url: URL) throws -> [String: AuditTotal] {
        try withConnection(url, writing: false) { database, _ in
            let statement = try prepare(database, """
                SELECT tool,COUNT(*),COALESCE(SUM(total_tokens),0) FROM usage_events
                WHERE superseded_by IS NULL GROUP BY tool
                """)
            defer { sqlite3_finalize(statement) }
            var totals: [String: AuditTotal] = [:]
            while true {
                let step = sqlite3_step(statement)
                if step == SQLITE_DONE { return totals }
                guard step == SQLITE_ROW else { throw databaseError(database) }
                if let tool = text(statement, 0) {
                    totals[tool] = AuditTotal(
                        events: Int(sqlite3_column_int64(statement, 1)), tokens: Int(sqlite3_column_int64(statement, 2)))
                }
            }
        }
    }

    /// Linhas por ferramenta em todas as geracoes, inclusive historicas.
    static func rowsByTool(at url: URL) throws -> [String: Int] {
        try withConnection(url, writing: false) { database, _ in
            let statement = try prepare(database, "SELECT tool,COUNT(*) FROM usage_events GROUP BY tool")
            defer { sqlite3_finalize(statement) }
            var rows: [String: Int] = [:]
            var step = sqlite3_step(statement)
            while step == SQLITE_ROW {
                if let tool = text(statement, 0) { rows[tool] = Int(sqlite3_column_int64(statement, 1)) }
                step = sqlite3_step(statement)
            }
            guard step == SQLITE_DONE else { throw databaseError(database) }
            return rows
        }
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
