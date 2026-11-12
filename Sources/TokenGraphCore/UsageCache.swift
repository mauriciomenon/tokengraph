import Foundation

enum UsageCache {
    struct BackupFailure: LocalizedError {
        var detail: String
        var errorDescription: String? { "Historico gravado, mas backup pendente: \(detail)" }
    }
    static func load(sources: [URL]? = nil) -> UsageSnapshot? {
        if sources == nil {
            do { return try loadChecked() } catch {
                AppLog.cache.error(
                    "Historico SQLite nao carregado: \(error.localizedDescription, privacy: .public)")
                return nil
            }
        }
        var eleito: UsageSnapshot?
        for url in sources ?? AppPaths.cacheSources {
            do {
                let data = try Data(contentsOf: url)
                let snapshot =
                    try data.starts(with: Data("bplist00".utf8))
                    ? PropertyListDecoder().decode(UsageSnapshot.self, from: data)
                    : JSONDecoder().decode(UsageSnapshot.self, from: data)
                if (4...UsageSnapshot.currentVersion).contains(snapshot.version) {
                    // Fontes legadas explicitas: escolher a copia mais nova.
                    if eleito == nil || snapshot.savedAt > eleito!.savedAt { eleito = snapshot }
                    continue
                }
                AppLog.cache.notice(
                    """
                    versao de cache nao suportada em \(url.path, privacy: .public): \
                    \(snapshot.version, privacy: .public)
                    """
                )
            } catch CocoaError.fileReadNoSuchFile {
                continue
            } catch {
                AppLog.cache.error(
                    """
                    falha ao ler cache em \(url.path, privacy: .public): \
                    \(error.localizedDescription, privacy: .public)
                    """
                )
            }
        }
        return eleito
    }

    static func loadChecked(
        archiveURL: URL = AppPaths.archiveFile, backupURL: URL = AppPaths.archiveBackup,
        sources: [URL] = AppPaths.cacheSources
    ) throws -> UsageSnapshot? {
        _ = try UsageArchive.resumeRecovery(at: archiveURL)
        var snapshot: UsageSnapshot?
        do {
            snapshot = try UsageArchive.load(at: archiveURL)
            if snapshot == nil, FileManager.default.fileExists(atPath: backupURL.path) {
                try UsageArchive.recover(from: backupURL, to: archiveURL)
                snapshot = try UsageArchive.load(at: archiveURL)
            }
        } catch {
            guard UsageArchive.isCorruption(error) else { throw error }
            try UsageArchive.recover(from: backupURL, to: archiveURL)
            snapshot = try UsageArchive.load(at: archiveURL)
        }
        var changed = try importLegacyCaches(at: archiveURL, sources: sources)
        if try UsageArchive.annotateModelResolutions(at: archiveURL) { changed = true }
        if try UsageArchive.annotateUsageOrigins(at: archiveURL) { changed = true }
        if changed {
            do {
                try UsageArchive.backup(from: archiveURL, to: backupURL)
                try UsageArchive.clearLegacyFailure(path: backupURL.path, at: archiveURL)
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                let warning = "Falha no backup apos migracao: \(error.localizedDescription)"
                AppLog.cache.error("\(warning, privacy: .public)")
                try UsageArchive.recordLegacyFailure(path: backupURL.path, detail: warning, at: archiveURL)
            }
        }
        return changed ? try UsageArchive.load(at: archiveURL) : snapshot
    }

    /// Reuso do snapshot inteiro, so na recarga de fundo. O Cursor nao tem prazo:
    /// so vai a rede sem cache ou com pedido de dados remotos (`UsageRefresh`).
    static func canReuse(_ snapshot: UsageSnapshot, stamps: [String: FileStamp], now: Date = Date()) -> Bool {
        snapshot.version == UsageSnapshot.currentVersion && snapshot.failedTools.isEmpty
            && snapshot.devinReaderVersion == DevinLoader.readerVersion
            && !DevinLoader.safetyReadDue(snapshot, now: now)
            && snapshot.piReaderVersion == PiLoader.readerVersion
            && snapshot.agyReaderVersion == AntigravityCLILoader.readerVersion
            && snapshot.dshReaderVersion == DSHLoader.readerVersion
            && snapshot.codexReaderVersion == CodexLoader.readerVersion
            && snapshot.readerVersions == UsageSnapshot.currentReaderVersions
            && withoutCursor(snapshot.stamps) == withoutCursor(stamps)
    }

    /// O banco do Cursor muda o tempo todo com o Cursor aberto, mas os dados dele vem da rede e so com
    /// pedido de dados remotos: o carimbo dele nao pode impedir o reuso da recarga de fundo.
    private static func withoutCursor(_ stamps: [String: FileStamp]) -> [String: FileStamp] {
        let raizes = UsageSources.stampRoots(for: .cursor).map(\.path)
        return stamps.filter { chave, _ in !raizes.contains { chave == $0 || chave.hasPrefix($0 + "/") } }
    }

    static func canReuseTool(
        _ tool: ToolID, snapshot: UsageSnapshot, stamps: [String: FileStamp], now: Date,
        customRoots: [URL] = []
    ) -> Bool {
        guard snapshot.version == UsageSnapshot.currentVersion, !snapshot.failedTools.contains(tool.rawValue)
        else {
            return false
        }
        if tool == .devin, snapshot.devinReaderVersion != DevinLoader.readerVersion { return false }
        if tool == .devin, DevinLoader.safetyReadDue(snapshot, now: now) { return false }
        if tool == .piCLI, snapshot.piReaderVersion != PiLoader.readerVersion { return false }
        if tool == .agy, snapshot.agyReaderVersion != AntigravityCLILoader.readerVersion { return false }
        if tool == .dsh, snapshot.dshReaderVersion != DSHLoader.readerVersion { return false }
        if tool == .codex, snapshot.codexReaderVersion != CodexLoader.readerVersion { return false }
        if let expected = UsageSnapshot.currentReaderVersions[tool.rawValue],
           snapshot.readerVersions?[tool.rawValue] != expected { return false }
        let roots = UsageSources.stampRoots(for: tool, custom: customRoots).map(\.path)
        func belongs(_ path: String) -> Bool {
            roots.contains { path == $0 || path.hasPrefix($0 + "/") }
        }
        return snapshot.stamps.filter { belongs($0.key) } == stamps.filter { belongs($0.key) }
    }

    static func save(_ snapshot: UsageSnapshot, destinations: [URL]? = nil) throws {
        if destinations == nil {
            try saveArchive(snapshot)
            return
        }
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        let data = try encoder.encode(snapshot)
        var failure: Error?
        for url in destinations ?? [AppPaths.cacheFile, AppPaths.portableCache] {
            do {
                try data.write(to: url, options: .atomic)
            } catch {
                AppLog.cache.error(
                    """
                    falha ao gravar cache em \(url.path, privacy: .public): \
                    \(error.localizedDescription, privacy: .public)
                    """
                )
                failure = error
            }
        }
        if let failure { throw failure }
    }

    /// Importa caches antigos pendentes e grava no historico SQLite, com backup.
    /// Caminhos parametrizados para validar em copia do banco.
    static func saveArchive(
        _ snapshot: UsageSnapshot, archiveURL: URL = AppPaths.archiveFile,
        backupURL: URL = AppPaths.archiveBackup, sources: [URL] = AppPaths.cacheSources
    ) throws {
        let clock = SuspendingClock()
        let started = clock.now
        _ = try UsageArchive.resumeRecovery(at: archiveURL)
        if !FileManager.default.fileExists(atPath: archiveURL.path),
            FileManager.default.fileExists(atPath: backupURL.path) {
            try UsageArchive.recover(from: backupURL, to: archiveURL)
        }
        let migrated = try importLegacyCaches(at: archiveURL, sources: sources)
        let imported = clock.now
        try UsageArchive.save(snapshot, at: archiveURL)
        let wrote = clock.now
        AppLog.cache.notice(
            """
            Gravacao total: preparo+legado \(started.duration(to: imported), privacy: .public), \
            banco \(imported.duration(to: wrote), privacy: .public)
            """)
        // So a migracao de caches antigos leva backup na hora. O diario fica fora da gravacao
        // (`backupIfDue`, agendado pelo `UsageStore`): com banco grande, a copia e a conferencia levavam
        // minutos e seguravam o fim da atualizacao.
        guard migrated else { return }
        do {
            try UsageArchive.backup(from: archiveURL, to: backupURL)
            try UsageArchive.clearLegacyFailure(path: backupURL.path, at: archiveURL)
        } catch {
            throw BackupFailure(detail: error.localizedDescription)
        }
    }

    /// Backup diario do historico, separado da gravacao: vence sem backup, com 24 h desde o ultimo ou com
    /// falha anterior registrada. Devolve se fez o backup.
    @discardableResult
    static func backupIfDue(
        archiveURL: URL = AppPaths.archiveFile, backupURL: URL = AppPaths.archiveBackup, now: Date = Date()
    ) throws -> Bool {
        guard FileManager.default.fileExists(atPath: archiveURL.path) else { return false }
        let attributes: [FileAttributeKey: Any]
        do {
            attributes = try FileManager.default.attributesOfItem(atPath: backupURL.path)
        } catch CocoaError.fileReadNoSuchFile { attributes = [:] }
        let saved = attributes[.modificationDate] as? Date
        let failed = try UsageArchive.hasLegacyFailure(path: backupURL.path, at: archiveURL)
        guard failed || saved.map({ now.timeIntervalSince($0) >= 86_400 }) ?? true else { return false }
        try UsageArchive.backup(from: archiveURL, to: backupURL)
        try UsageArchive.clearLegacyFailure(path: backupURL.path, at: archiveURL)
        return true
    }

    static func sizeOnDisk(paths: [URL]? = nil) -> Int64 {
        // Historico ativo soma SQLite e WAL; caminhos legados explicitos usam a maior copia.
        let selected =
            paths ?? [AppPaths.archiveFile, URL(fileURLWithPath: AppPaths.archiveFile.path + "-wal")]
        let sizes =
            selected
            .compactMap { (try? $0.resourceValues(forKeys: [.fileSizeKey]))?.fileSize }
            .map(Int64.init)
        return paths == nil ? sizes.reduce(0, +) : sizes.max() ?? 0
    }

}
