import CryptoKit
import Darwin
import Foundation

public enum SettingsStore {
    enum WriteConflict: LocalizedError {
        case changed
        var errorDescription: String? {
            """
            Preferencias alteradas por outra instancia; arquivo preservado. Reabra o aplicativo \
            para carregar a versao atual.
            """
        }
    }
    public static func load() -> AppSettings {
        load(from: AppPaths.settingsFile)
    }

    /// Caminho testavel: mesma decodificacao e mesma copia de seguranca.
    static func load(from url: URL) -> AppSettings {
        do {
            return try loadChecked(from: url)
        } catch {
            AppLog.cache.error(
                "Preferencias nao carregadas; arquivo protegido: \(error.localizedDescription, privacy: .public)"
            )
            return AppSettings()
        }
    }

    static func loadChecked(from url: URL) throws -> AppSettings {
        do { _ = try Data(contentsOf: url) } catch CocoaError.fileReadNoSuchFile { return AppSettings() }
        return try withLock(url) {
            let data = try Data(contentsOf: url)
            do { return try JSONDecoder().decode(AppSettings.self, from: data) } catch {
                let modified = try url.resourceValues(forKeys: [.contentModificationDateKey])
                    .contentModificationDate
                let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
                let backup = url.deletingLastPathComponent().appendingPathComponent(
                    "settings.corrupt-\(Int((modified ?? Date()).timeIntervalSince1970))-\(digest).json")
                if !FileManager.default.fileExists(atPath: backup.path) {
                    try data.write(to: backup, options: .withoutOverwriting)
                }
                AppLog.cache.error(
                    "Preferencias invalidas preservadas em \(backup.lastPathComponent, privacy: .public)")
                let previous = url.deletingLastPathComponent().appendingPathComponent(
                    url.lastPathComponent + ".previous")
                if FileManager.default.fileExists(atPath: previous.path) {
                    let preserved = try Data(contentsOf: previous)
                    let settings = try JSONDecoder().decode(AppSettings.self, from: preserved)
                    try preserved.write(to: url, options: .atomic)
                    AppLog.cache.error(
                        """
                        Preferencias recuperadas da copia anterior; original invalido preservado em \
                        \(backup.lastPathComponent, privacy: .public)
                        """
                    )
                    return settings
                }
                throw error
            }
        }
    }

    public static func save(
        _ settings: AppSettings, to destination: URL? = nil,
        expectedOriginal: AppSettings? = nil
    ) throws {
        let url = destination ?? AppPaths.settingsFile
        try withLock(url) {
            let original: Data?
            do { original = try Data(contentsOf: url) } catch CocoaError.fileReadNoSuchFile { original = nil }
            if let original {
                if let expectedOriginal,
                    try JSONDecoder().decode(AppSettings.self, from: original) != expectedOriginal {
                    throw WriteConflict.changed
                }
                let backup = url.deletingLastPathComponent().appendingPathComponent(
                    url.lastPathComponent + ".previous")
                try original.write(to: backup, options: .atomic)
            }
            let data = ManualEditNotice.prepend(to: try JSONEncoder().encode(settings))
            try data.write(to: url, options: .atomic)
        }
    }

    static func withLock<T>(_ url: URL, _ body: () throws -> T) throws -> T {
        let descriptor = open(url.path + ".lock", O_CREAT | O_WRONLY, mode_t(0o600))
        guard descriptor >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        defer { close(descriptor) }
        guard flock(descriptor, LOCK_EX | LOCK_NB) == 0 else { throw WriteConflict.changed }
        defer { flock(descriptor, LOCK_UN) }
        return try body()
    }

}
