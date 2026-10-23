import Darwin
import Foundation

enum AppPaths {
    /// Migracao roda UMA vez por processo. `support`/`portable` sao avaliados de
    /// varios lugares, inclusive de `Task.detached`, e no primeiro acesso depois
    /// da renomeacao duas avaliacoes concorrentes mexiam nos mesmos arquivos.
    private static let migrateSupportOnce: Void = migrate(
        from: FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/TokenGrafos"),
        to: supportDirectory
    )
    private static let migratePortableOnce: Void = migrate(
        from: FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".tokengrafos"),
        to: portableDirectory
    )

    private static var supportDirectory: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/TokenGraph")
    }

    private static var portableDirectory: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".tokengraph")
    }

    static var support: URL {
        _ = migrateSupportOnce
        let neu = supportDirectory
        do { try FileManager.default.createDirectory(at: neu, withIntermediateDirectories: true) } catch {
            AppLog.cache.error(
                "Falha ao preparar diretorio de suporte: \(error.localizedDescription, privacy: .public)")
        }
        return neu
    }

    static var portable: URL {
        _ = migratePortableOnce
        let neu = portableDirectory
        do { try FileManager.default.createDirectory(at: neu, withIntermediateDirectories: true) } catch {
            AppLog.cache.error(
                "Falha ao preparar diretorio portatil: \(error.localizedDescription, privacy: .public)")
        }
        return neu
    }

    static var settingsFile: URL { support.appendingPathComponent("settings.json") }
    static var archiveFile: URL { support.appendingPathComponent("usage.sqlite3") }
    static var errorLogFile: URL { support.appendingPathComponent("erros.json") }
    static var toolDetectionFile: URL { support.appendingPathComponent("deteccao.json") }
    /// Procura de fontes no sistema: achados e onde continuar (retomada depois de encerrar o app).
    static var discoveryFile: URL { support.appendingPathComponent("procura.json") }
    static var archiveBackup: URL { portable.appendingPathComponent("usage-backup.sqlite3") }
    /// Banco de estado do Cursor (GUI): fonte unica para deteccao, carimbo e
    /// leitura. O caminho estava repetido em tres arquivos.
    static var cursorStateDatabase: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
            "Library/Application Support/Cursor/User/globalStorage/state.vscdb")
    }
    /// Cache de skills: mora em `~/.tokengraph`, fora do par suporte/portatil
    /// (mesmo caminho de antes, agora com uma fonte unica).
    static var skillCacheFile: URL {
        portable.appendingPathComponent("skill-usage-cache.json")
    }
    static var cacheFile: URL { support.appendingPathComponent("usage-cache.plist") }
    static var portableCache: URL { portable.appendingPathComponent("usage-cache.plist") }
    static var cacheSources: [URL] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return [
            support, portable,
            home.appendingPathComponent("Library/Application Support/TokenGrafos"),
            home.appendingPathComponent(".tokengrafos")
        ].flatMap { folder in
            ["usage-cache.plist", "usage-cache.json"].map { folder.appendingPathComponent($0) }
        }
    }

    static func migrate(from old: URL, to destinationDirectory: URL) {
        let manager = FileManager.default
        guard manager.fileExists(atPath: old.path) else { return }
        do {
            try manager.createDirectory(at: destinationDirectory, withIntermediateDirectories: true)
        } catch {
            AppLog.cache.error("falha ao preparar migracao: \(error.localizedDescription, privacy: .public)")
            return
        }
        for name in ["settings.json", "usage-cache.plist", "usage-cache.json"] {
            let destination = destinationDirectory.appendingPathComponent(name)
            let source = old.appendingPathComponent(name)
            guard manager.fileExists(atPath: source.path) else { continue }
            do {
                try SettingsStore.withLock(destination) {
                    guard let migration = try migrationData(from: source, to: destination) else { return }
                    try publishMigration(migration.data, to: destination, recovering: migration.recovering)
                }
            } catch {
                AppLog.cache.error(
                    "falha ao migrar \(name, privacy: .public): \(error.localizedDescription, privacy: .public)"
                )
            }
        }
    }

    private static func migrationData(from source: URL, to destination: URL) throws
        -> (data: Data, recovering: Bool)? {
        var data = try Data(contentsOf: source)
        let isSettings = destination.lastPathComponent == "settings.json"
        if FileManager.default.fileExists(atPath: destination.path) {
            guard isSettings else { return nil }
            let current = try Data(contentsOf: destination)
            do {
                _ = try JSONDecoder().decode(AppSettings.self, from: current)
                return nil
            } catch is DecodingError {
                data = try previousSettings(at: destination, fallback: data)
                _ = try JSONDecoder().decode(AppSettings.self, from: data)
                let preserved = destination.deletingLastPathComponent().appendingPathComponent(
                    "settings.corrupt-\(UUID().uuidString).json")
                try current.write(to: preserved, options: .withoutOverwriting)
                AppLog.cache.error(
                    """
                    Preferencias incompletas preservadas em \(preserved.lastPathComponent, privacy: .public); \
                    recuperando copia valida.
                    """)
                return (data, true)
            }
        }
        if isSettings { _ = try JSONDecoder().decode(AppSettings.self, from: data) }
        return (data, false)
    }

    private static func previousSettings(at destination: URL, fallback: Data) throws -> Data {
        let previous = destination.appendingPathExtension("previous")
        guard FileManager.default.fileExists(atPath: previous.path) else { return fallback }
        let candidate = try Data(contentsOf: previous)
        do {
            _ = try JSONDecoder().decode(AppSettings.self, from: candidate)
            return candidate
        } catch is DecodingError {
            AppLog.cache.error(
                "Copia anterior de preferencias invalida e preservada; verificando arquivo legado.")
            return fallback
        }
    }

    private static func publishMigration(_ data: Data, to destination: URL, recovering: Bool) throws {
        let manager = FileManager.default
        let folder = destination.deletingLastPathComponent()
        let temporary = folder.appendingPathComponent(".migration-\(UUID().uuidString)")
        defer {
            if manager.fileExists(atPath: temporary.path) {
                do { try manager.removeItem(at: temporary) } catch {
                    AppLog.cache.error(
                        "Falha ao remover copia temporaria: \(error.localizedDescription, privacy: .public)")
                }
            }
        }
        try data.write(to: temporary, options: .withoutOverwriting)
        let handle = try FileHandle(forWritingTo: temporary)
        do {
            try handle.synchronize()
            try handle.close()
        } catch {
            try handle.close()
            throw error
        }
        if recovering {
            guard rename(temporary.path, destination.path) == 0 else {
                throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
            }
        } else {
            try manager.moveItem(at: temporary, to: destination)
        }
        let directory = open(folder.path, O_RDONLY)
        guard directory >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        defer { close(directory) }
        guard fsync(directory) == 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
    }
}
