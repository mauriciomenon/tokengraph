import Compression
import Darwin
import Foundation
import os
import SQLite3

extension UsageArchive {
    /// Identidade do arquivo do banco: inode mais data de criacao. Recuperacao e restauracao trocam o
    /// arquivo; o APFS pode reaproveitar o inode, a data de criacao muda.
    static func fileIdentity(at url: URL) -> UInt64? {
        var info = stat()
        guard stat(url.path, &info) == 0 else { return nil }
        let birth = UInt64(bitPattern: Int64(info.st_birthtimespec.tv_sec)) &* 1_000_000_000
            &+ UInt64(bitPattern: Int64(info.st_birthtimespec.tv_nsec))
        var hasher = Hasher()
        hasher.combine(info.st_ino)
        hasher.combine(birth)
        return UInt64(bitPattern: Int64(hasher.finalize()))
    }

    /// Arquivo (inode e criacao) mais a ultima gravacao do descritor: backup copiado por cima do banco
    /// mantem o inode, mas traz outra gravacao. Banco ilegivel ou sem descritor: nil (sem acerto de cache).
    static func contentIdentity(at url: URL) -> UInt64? {
        guard let file = fileIdentity(at: url),
              let saved = try? loadDescriptorOnly(at: url)?.savedAt else { return nil }
        var hasher = Hasher()
        hasher.combine(file)
        hasher.combine(saved)
        return UInt64(bitPattern: Int64(hasher.finalize()))
    }

    /// Um backup por vez no processo: o agendado (segundo plano) e o da migracao (na gravacao) publicam no
    /// mesmo destino e nas mesmas copias semanais/antes-de-perda.
    private static let backupLock = NSLock()

    static func backup(
        from url: URL, to destination: URL,
        afterRemovingAuxiliary: (() throws -> Void)? = nil
    ) throws {
        backupLock.lock()
        defer { backupLock.unlock() }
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
        let destinationKnownCorrupt = try preserveBackupBeforeLoss(destination, replacement: temporary)
        keepWeeklyCopy(of: destination)
        try publishValidatedCopy(
            temporary, to: destination, replacingValid: true,
            destinationKnownCorrupt: destinationKnownCorrupt,
            afterRemovingAuxiliary: afterRemovingAuxiliary)
    }

    /// Extensao das copias guardadas comprimidas (LZFSE do sistema).
    static let compressedCopyExtension = "lzfse"

    /// Grava `destination` com o conteudo de `source` comprimido (LZFSE, em blocos: o banco tem GBs).
    /// Copias que o app guarda e nunca apaga (semanais, `-antes-perda`) nao podem custar o tamanho
    /// inteiro do banco cada uma; o JSON comprime varias vezes. Restaurar:
    /// `compression_tool -decode -a lzfse -i <copia>.lzfse -o usage.sqlite3` ou `restoreCompressedCopy`.
    static func writeCompressedCopy(from source: URL, to destination: URL) throws {
        let input = try FileHandle(forReadingFrom: source)
        defer { try? input.close() }
        FileManager.default.createFile(atPath: destination.path, contents: nil)
        let output = try FileHandle(forWritingTo: destination)
        defer { try? output.close() }
        do {
            let filter = try OutputFilter(.compress, using: .lzfse) { chunk in
                if let chunk { try output.write(contentsOf: chunk) }
            }
            // Pool por bloco: os blocos lidos sao objetos do Foundation e, sem drenar, o banco inteiro
            // (~1 GB) ficava na memoria ate o fim do backup.
            while try autoreleasepool(invoking: {
                guard let block = try input.read(upToCount: 8 * 1024 * 1024), !block.isEmpty else { return false }
                try Task.checkCancellation()
                try filter.write(block)
                return true
            }) {}
            try filter.finalize()
            try output.synchronize()
        } catch {
            try? FileManager.default.removeItem(at: destination)  // nunca deixar copia incompleta com nome final
            throw error
        }
    }

    /// Inverso de `writeCompressedCopy`: reconstroi o SQLite de uma copia comprimida.
    static func restoreCompressedCopy(from source: URL, to destination: URL) throws {
        let input = try FileHandle(forReadingFrom: source)
        defer { try? input.close() }
        FileManager.default.createFile(atPath: destination.path, contents: nil)
        let output = try FileHandle(forWritingTo: destination)
        defer { try? output.close() }
        do {
            let filter = try InputFilter(.decompress, using: .lzfse) { length in
                try input.read(upToCount: length)
            }
            while try autoreleasepool(invoking: {
                guard let block = try filter.readData(ofLength: 8 * 1024 * 1024), !block.isEmpty else { return false }
                try output.write(contentsOf: block)
                return true
            }) {}
            try output.synchronize()
        } catch {
            try? FileManager.default.removeItem(at: destination)
            throw error
        }
    }

    /// Uma copia por semana do backup que esta para ser substituido, ao lado dele (`usage-backup-semana-AAAA-Www.sqlite3.lzfse`).
    /// O backup diario sempre sobrescreve o anterior; sem a copia semanal, um erro que passasse na validacao
    /// contaminaria a unica copia. A copia e comprimida (`writeCompressedCopy`), entao custa uma fracao do
    /// banco por semana; o app nunca a apaga.
    /// So guarda copia legivel (um backup corrompido nao ocupa o lugar da semana) e so a publica depois de
    /// pronta. Falha aqui nao impede o backup diario.
    static func keepWeeklyCopy(of destination: URL, now: Date = Date()) {
        guard FileManager.default.fileExists(atPath: destination.path) else { return }
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = .current
        let parts = calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: now)
        guard let year = parts.yearForWeekOfYear, let week = parts.weekOfYear else { return }
        let name = destination.deletingPathExtension().lastPathComponent
            + "-semana-\(year)-W" + String(format: "%02d", week) + ".sqlite3." + compressedCopyExtension
        let directory = destination.deletingLastPathComponent()
        let copy = directory.appendingPathComponent(name)
        guard !FileManager.default.fileExists(atPath: copy.path) else { return }
        let partial = directory.appendingPathComponent(name + ".parcial")
        do {
            _ = try rowsByTool(at: destination)
            try? FileManager.default.removeItem(at: partial)  // sobra de uma tentativa interrompida
            try withCoordination(destination, exclusive: false) {
                try writeCompressedCopy(from: destination, to: partial)
            }
            try FileManager.default.moveItem(at: partial, to: copy)
            AppLog.cache.notice("Copia semanal do backup guardada em \(copy.path, privacy: .public)")
            pruneOldCopies(in: directory, base: destination.deletingPathExtension().lastPathComponent)
        } catch {
            try? FileManager.default.removeItem(at: partial)
            AppLog.cache.error("Copia semanal do backup nao guardada: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Gancho de teste: forca falha na leitura do destino no guarda de perda
    /// (cenario em que `probeReadable` ainda passa).
    /// Local da tarefa: so o teste que o define o enxerga (global, vazava para backups de outras suites).
    @TaskLocal static var testDestinationReadError: Error?

    /// O historico so cresce (linhas saem da geracao ativa, nunca do banco).
    /// Backup novo com menos linhas de alguma ferramenta que o atual perdeu
    /// dados: o atual e guardado ao lado, com data, antes de ser substituido.
    /// Devolve `true` se o destino esta corrompido/ilegivel (sem comparar perda);
    /// `publishValidatedCopy` entao preserva sem depender da sonda barata.
    @discardableResult
    static func preserveBackupBeforeLoss(_ destination: URL, replacement: URL) throws -> Bool {
        guard FileManager.default.fileExists(atPath: destination.path) else { return false }
        let current: [String: Int]
        let currentActive: [String: AuditTotal]
        do {
            if let forced = testDestinationReadError { throw forced }
            current = try rowsByTool(at: destination)
            currentActive = try activeTotalsByTool(at: destination)
        } catch where isCorruption(error) {
            return true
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
        guard !lost.isEmpty else { return false }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd'T'HHmmss"
        let name = destination.deletingPathExtension().lastPathComponent
            + "-" + formatter.string(from: Date()) + "-" + UUID().uuidString.prefix(4) + "-antes-perda.sqlite3." + compressedCopyExtension
        let kept = destination.deletingLastPathComponent().appendingPathComponent(name)
        try withCoordination(destination, exclusive: false) {
            try writeCompressedCopy(from: destination, to: kept)
        }
        AppLog.cache.error("""
            Backup novo perderia linhas de \(lost.joined(separator: ", "), privacy: .public); \
            anterior guardado em \(kept.path, privacy: .public)
            """)
        pruneOldCopies(in: destination.deletingLastPathComponent(), base: destination.deletingPathExtension().lastPathComponent)
        return false
    }

    /// Quantas copias comprimidas o app mantem ao lado do backup: as ultimas semanas e as ultimas
    /// protecoes contra perda. Cada uma ocupa uma fracao do banco, entao o disco fica limitado.
    static let keptWeeklyCopies = 8
    static let keptLossCopies = 4

    /// Remove as copias mais antigas alem do limite. So apaga arquivos que o proprio app criou (nome e
    /// extensao `.sqlite3.lzfse` com os sufixos `-semana-` ou `-antes-perda`), nunca a mais recente de cada
    /// tipo, e registra cada remocao.
    static func pruneOldCopies(in directory: URL, base: String) {
        let suffix = ".sqlite3." + compressedCopyExtension
        let names: [String]
        do { names = try FileManager.default.contentsOfDirectory(atPath: directory.path) } catch {
            AppLog.cache.error("Copias do backup nao listadas: \(error.localizedDescription, privacy: .public)")
            return
        }
        let groups: [(marker: String, keep: Int)] = [("-semana-", keptWeeklyCopies), ("-antes-perda", keptLossCopies)]
        for group in groups {
            // Nomes com data/semana no inicio: a ordem alfabetica e a cronologica.
            let matching = names
                .filter { $0.hasPrefix(base + "-") && $0.hasSuffix(suffix) && $0.contains(group.marker) }
                .sorted(by: >)
            for old in matching.dropFirst(max(group.keep, 1)) {
                let url = directory.appendingPathComponent(old)
                do {
                    try FileManager.default.removeItem(at: url)
                    AppLog.cache.notice("Copia antiga do backup removida (limite de \(group.keep)): \(old, privacy: .public)")
                } catch {
                    AppLog.cache.error("Copia antiga nao removida: \(old, privacy: .public): \(error.localizedDescription, privacy: .public)")
                }
            }
        }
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
                        events: Int(sqlite3_column_int64(statement, 1)),
                        tokens: Int(sqlite3_column_int64(statement, 2)))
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
        // Qualquer troca do banco invalida o cache de respostas do Claude (eventos sem o JSON bruto).
        ClaudeResponseCopies.forgetAll()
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

    /// Contador de `PRAGMA quick_check` do `validate`, so para testes: local da tarefa, cada teste conta
    /// apenas os proprios backups.
    @TaskLocal static var validateQuickCheckCount: OSAllocatedUnfairLock<Int>?

    /// Abre o banco e le descritor/contagem. Sem `PRAGMA quick_check` (caro em bancos grandes).
    /// Usado no publish do backup diario: a copia nova ja foi validada; o destino antigo so precisa
    /// mostrar que abre (ou falhar como corrompido para ser preservado ao lado).
    static func probeReadable(at url: URL) throws {
        try withConnection(url, writing: false) { database, _ in
            guard let descriptor = try descriptor(database) else {
                throw Failure.corrupt("Descritor historico ausente")
            }
            let snapshot = try decodeDescriptor(descriptor.0)
            if let expected = snapshot.activeEventCount,
                expected != (try eventCount(database, generation: descriptor.1)) {
                throw Failure.corrupt("Contagem do snapshot diverge do descritor")
            }
        }
    }

    static func validate(at url: URL, coordinated: Bool = true) throws {
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw Failure.sqlite("Backup historico ausente")
        }
        let checkBody: (OpaquePointer, SuspendingClock.Instant) throws -> Void = { database, deadline in
            try execute(database, "BEGIN")
            defer { rollback(database) }
            validateQuickCheckCount?.withLock { $0 += 1 }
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

    static func validateTotals(_ database: OpaquePointer, deadline: SuspendingClock.Instant) throws {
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
        guard SuspendingClock.now < deadline else {
            throw Failure.timeout("Tempo limite ao validar totais do historico")
        }
    }
}
