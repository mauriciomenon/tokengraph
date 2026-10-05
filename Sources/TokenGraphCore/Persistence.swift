import Foundation
import Darwin
import CryptoKit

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
        do { try FileManager.default.createDirectory(at: neu, withIntermediateDirectories: true) }
        catch { AppLog.cache.error("Falha ao preparar diretorio de suporte: \(error.localizedDescription, privacy: .public)") }
        return neu
    }

    static var portable: URL {
        _ = migratePortableOnce
        let neu = portableDirectory
        do { try FileManager.default.createDirectory(at: neu, withIntermediateDirectories: true) }
        catch { AppLog.cache.error("Falha ao preparar diretorio portatil: \(error.localizedDescription, privacy: .public)") }
        return neu
    }

    static var settingsFile: URL { support.appendingPathComponent("settings.json") }
    static var archiveFile: URL { support.appendingPathComponent("usage.sqlite3") }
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
        return [support, portable,
                home.appendingPathComponent("Library/Application Support/TokenGrafos"),
                home.appendingPathComponent(".tokengrafos")].flatMap { folder in
            ["usage-cache.plist", "usage-cache.json"].map { folder.appendingPathComponent($0) }
        }
    }

    static func migrate(from old: URL, to neu: URL) {
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: old.path) else { return }
        do { try fileManager.createDirectory(at: neu, withIntermediateDirectories: true) }
        catch { AppLog.cache.error("falha ao preparar migracao: \(error.localizedDescription, privacy: .public)"); return }
        for name in ["settings.json", "usage-cache.plist", "usage-cache.json"] {
            let destination = neu.appendingPathComponent(name)
            let source = old.appendingPathComponent(name)
            guard fileManager.fileExists(atPath: source.path) else { continue }
            do {
                try SettingsStore.withLock(destination) {
                    var recovery = false
                    var data = try Data(contentsOf: source)
                    if fileManager.fileExists(atPath: destination.path) {
                        guard name == "settings.json" else { return }
                        let current = try Data(contentsOf: destination)
                        do { _ = try JSONDecoder().decode(AppSettings.self, from: current); return }
                        catch is DecodingError {
                            let previous = destination.appendingPathExtension("previous")
                            if fileManager.fileExists(atPath: previous.path) {
                                let candidate = try Data(contentsOf: previous)
                                do {
                                    _ = try JSONDecoder().decode(AppSettings.self, from: candidate)
                                    data = candidate
                                } catch is DecodingError {
                                    AppLog.cache.error("Copia anterior de preferencias invalida e preservada; verificando arquivo legado.")
                                }
                            }
                            _ = try JSONDecoder().decode(AppSettings.self, from: data)
                            let preserved = neu.appendingPathComponent("settings.corrupt-\(UUID().uuidString).json")
                            try current.write(to: preserved, options: .withoutOverwriting)
                            recovery = true
                            AppLog.cache.error("Preferencias incompletas preservadas em \(preserved.lastPathComponent, privacy: .public); recuperando copia valida.")
                        }
                    }
                    if name == "settings.json" { _ = try JSONDecoder().decode(AppSettings.self, from: data) }
                    let temporary = neu.appendingPathComponent(".migration-\(UUID().uuidString)")
                    defer {
                        if fileManager.fileExists(atPath: temporary.path) {
                            do { try fileManager.removeItem(at: temporary) }
                            catch { AppLog.cache.error("Falha ao remover copia temporaria: \(error.localizedDescription, privacy: .public)") }
                        }
                    }
                    try data.write(to: temporary, options: .withoutOverwriting)
                    let handle = try FileHandle(forWritingTo: temporary)
                    do { try handle.synchronize(); try handle.close() }
                    catch { try handle.close(); throw error }
                    if recovery {
                        guard rename(temporary.path, destination.path) == 0 else {
                            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
                        }
                    } else { try fileManager.moveItem(at: temporary, to: destination) }
                    let directory = open(neu.path, O_RDONLY)
                    guard directory >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
                    defer { close(directory) }
                    guard fsync(directory) == 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
                }
            } catch { AppLog.cache.error("falha ao migrar \(name, privacy: .public): \(error.localizedDescription, privacy: .public)") }
        }
    }
}

public enum SettingsStore {
    enum WriteConflict: LocalizedError {
        case changed
        var errorDescription: String? { "Preferencias alteradas por outra instancia; arquivo preservado. Reabra o aplicativo para carregar a versao atual." }
    }
    public static func load() -> AppSettings {
        load(from: AppPaths.settingsFile)
    }

    /// Caminho testavel: mesma decodificacao e mesma copia de seguranca.
    static func load(from url: URL) -> AppSettings {
        do {
            return try loadChecked(from: url)
        } catch {
            AppLog.cache.error("Preferencias nao carregadas; arquivo protegido: \(error.localizedDescription, privacy: .public)")
            return AppSettings()
        }
    }

    static func loadChecked(from url: URL) throws -> AppSettings {
        do { _ = try Data(contentsOf: url) }
        catch CocoaError.fileReadNoSuchFile { return AppSettings() }
        return try withLock(url) {
            let data = try Data(contentsOf: url)
            do { return try JSONDecoder().decode(AppSettings.self, from: data) }
            catch {
                let modified = try url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
                let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
                let backup = url.deletingLastPathComponent().appendingPathComponent(
                    "settings.corrupt-\(Int((modified ?? Date()).timeIntervalSince1970))-\(digest).json")
                if !FileManager.default.fileExists(atPath: backup.path) {
                    try data.write(to: backup, options: .withoutOverwriting)
                }
                AppLog.cache.error("Preferencias invalidas preservadas em \(backup.lastPathComponent, privacy: .public)")
                let previous = url.deletingLastPathComponent().appendingPathComponent(url.lastPathComponent + ".previous")
                if FileManager.default.fileExists(atPath: previous.path) {
                    let preserved = try Data(contentsOf: previous)
                    let settings = try JSONDecoder().decode(AppSettings.self, from: preserved)
                    try preserved.write(to: url, options: .atomic)
                    AppLog.cache.error("Preferencias recuperadas da copia anterior; original invalido preservado em \(backup.lastPathComponent, privacy: .public)")
                    return settings
                }
                throw error
            }
        }
    }

    public static func save(_ settings: AppSettings, to destination: URL? = nil,
                            expectedOriginal: AppSettings? = nil) throws {
        let url = destination ?? AppPaths.settingsFile
        try withLock(url) {
            let original: Data?
            do { original = try Data(contentsOf: url) }
            catch CocoaError.fileReadNoSuchFile { original = nil }
            if let original {
                if let expectedOriginal,
                   try JSONDecoder().decode(AppSettings.self, from: original) != expectedOriginal {
                    throw WriteConflict.changed
                }
                let backup = url.deletingLastPathComponent().appendingPathComponent(url.lastPathComponent + ".previous")
                try original.write(to: backup, options: .atomic)
            }
            let data = try JSONEncoder().encode(settings)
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

struct FileStamp: Codable, Equatable, Sendable {
    var path: String
    var size: Int64
    var mtime: TimeInterval
    var walSize: Int64?
    var walMtime: TimeInterval?
    var changeTime: TimeInterval?
    var fileIdentity: UInt64?
    var walChangeTime: TimeInterval?
    var walFileIdentity: UInt64?
}

struct UsageSnapshot: Codable, Sendable {
    /// 8: o Codex passou a preencher o modelo das primeiras respostas da
    /// sessao (turn_context vem depois dos primeiros token_count); a
    /// releitura unica abaixo de 8 conserta os eventos ja gravados.
    /// 9: rota/provedor do modelo e o sinal de redirecionamento declarado pela
    /// ferramenta passaram a ser gravados no evento; o id completo da selecao
    /// (rota, dono e build) fica em `qualifiedModel`. A base e recriada abaixo de
    /// 9: esse dado existe apenas na fonte e nao pode ser deduzido dos eventos
    /// antigos.
    /// 10: o agy passou a atribuir o MODELO aos passos (lido da nota de
    /// configuracao do transcript) e o Copilot ganhou loader proprio. Como o
    /// carimbo da varredura so olha os ARQUIVOS aceitos, a mudanca de loader nao
    /// invalidaria o cache sozinha — a versao sobe para forcar a releitura.
    /// 12: chamadas Copilot, sessoes DSH comprimidas e respostas Codex modernas.
    static let currentVersion = 13
    var version: Int = UsageSnapshot.currentVersion
    var savedAt: Date
    var stamps: [String: FileStamp]
    var events: [TokenEvent]
    var failedTools: [String] = []
    var statuses: [ToolStatus]?
    var cursorSavedAt: Date?
    var fileRanges: [String: Range<Int>]?
    var codexModernFiles: Set<String>?

    var hasValidFileRanges: Bool {
        guard let fileRanges else { return true }
        var end = 0
        var covered = 0
        for range in fileRanges.values.sorted(by: { $0.lowerBound < $1.lowerBound }) {
            guard range.lowerBound >= 0, range.upperBound <= events.count else { return false }
            if range.isEmpty { continue }
            guard range.lowerBound >= end,
                  events[range].allSatisfy({ $0.tool == .codex }) else { return false }
            covered += range.count
            end = range.upperBound
        }
        return covered == events.lazy.filter { $0.tool == .codex }.count
    }
}

enum UsageCache {
    struct BackupFailure: LocalizedError {
        var detail: String
        var errorDescription: String? { "Historico gravado, mas backup pendente: \(detail)" }
    }
    static func load(sources: [URL]? = nil) -> UsageSnapshot? {
        if sources == nil {
            do { return try loadChecked() } catch {
                AppLog.cache.error("Historico SQLite nao carregado: \(error.localizedDescription, privacy: .public)")
                return nil
            }
        }
        var eleito: UsageSnapshot?
        for url in sources ?? AppPaths.cacheSources {
            do {
                let data = try Data(contentsOf: url)
                let snapshot = try data.starts(with: Data("bplist00".utf8))
                    ? PropertyListDecoder().decode(UsageSnapshot.self, from: data)
                    : JSONDecoder().decode(UsageSnapshot.self, from: data)
                if (4...UsageSnapshot.currentVersion).contains(snapshot.version) {
                    // Duas copias do cache (suporte e portatil): vale a MAIS NOVA,
                    // nao a primeira que decodifica. Antes uma copia principal
                    // velha vencia a portatil fresca e o app varria tudo de novo.
                    if eleito == nil || snapshot.savedAt > eleito!.savedAt { eleito = snapshot }
                    continue
                }
                AppLog.cache.notice("versao de cache nao suportada em \(url.path, privacy: .public): \(snapshot.version, privacy: .public)")
            } catch CocoaError.fileReadNoSuchFile {
                continue
            } catch {
                AppLog.cache.error("falha ao ler cache em \(url.path, privacy: .public): \(error.localizedDescription, privacy: .public)")
            }
        }
        return eleito
    }

    static func loadChecked(archiveURL: URL = AppPaths.archiveFile, backupURL: URL = AppPaths.archiveBackup,
                            sources: [URL] = AppPaths.cacheSources) throws -> UsageSnapshot? {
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
        let changed = try importLegacyCaches(at: archiveURL, sources: sources)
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

    private static func importLegacyCaches(at archiveURL: URL, sources: [URL]) throws -> Bool {
        var changed = false
        var imported = try UsageArchive.legacyImports(at: archiveURL)
        struct Header: Decodable { var version: Int; var savedAt: Date }
        var pending: [(url: URL, stamp: FileStamp, header: Header)] = []
        for source in Set(sources).sorted(by: { $0.path < $1.path }) {
            try Task.checkCancellation()
            var sourceStamp: FileStamp?
            var sourceData: Data?
            do {
                let stamp = try checkedStamp(for: source)
                if imported[source.path] == stamp { continue }
                let data = try Data(contentsOf: source, options: .mappedIfSafe)
                sourceStamp = stamp
                sourceData = data
                let header = try data.starts(with: Data("bplist00".utf8))
                    ? PropertyListDecoder().decode(Header.self, from: data)
                    : JSONDecoder().decode(Header.self, from: data)
                guard (4...UsageSnapshot.currentVersion).contains(header.version) else {
                    throw UsageArchive.Failure.schema(Int32(clamping: header.version))
                }
                pending.append((source, stamp, header))
            } catch CocoaError.fileReadNoSuchFile {
                continue
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                try recordLegacyReadFailure(error, source: source, archive: archiveURL,
                                            stamp: sourceStamp, content: sourceData)
            }
        }
        // Formatos com modelo corrigido entram antes dos anteriores a v8.
        pending.sort {
            $0.header.version == $1.header.version
                ? $0.header.savedAt > $1.header.savedAt : $0.header.version > $1.header.version
        }
        var canonical: [String: TokenEvent]?
        var referenceTotals: [String: [Int]]?
        var otherReference: [LegacyUsageVector: Set<String>]?
        var unknownReference: [LegacyUsageVector: Set<String>]?
        var identifiedReference: [String: [String]]?
        for (source, stamp, _) in pending {
            try Task.checkCancellation()
            let original: UsageSnapshot
            let originalData: Data
            do {
                originalData = try Data(contentsOf: source, options: .mappedIfSafe)
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                try recordLegacyReadFailure(error, source: source, archive: archiveURL)
                continue
            }
            do {
                original = try originalData.starts(with: Data("bplist00".utf8))
                    ? PropertyListDecoder().decode(UsageSnapshot.self, from: originalData)
                    : JSONDecoder().decode(UsageSnapshot.self, from: originalData)
                guard (4...UsageSnapshot.currentVersion).contains(original.version) else {
                    throw UsageArchive.Failure.schema(Int32(clamping: original.version))
                }
                guard try checkedStamp(for: source) == stamp else {
                    throw LoaderError.message("Cache legado mudou durante a leitura: \(source.lastPathComponent)")
                }
                guard original.events.allSatisfy({ event in
                    event.input >= 0 && event.output >= 0 && event.cache >= 0 && event.total >= 0
                        && event.date.timeIntervalSince1970.isFinite
                        && event.date >= Date.distantPast && event.date <= Date.distantFuture
                }) else { throw UsageArchive.Failure.invalidEvent }
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                try recordLegacyReadFailure(error, source: source, archive: archiveURL,
                                            stamp: stamp, content: originalData)
                continue
            }
            var migrated = prepareLegacyMigration(original)
            var covered: Set<String> = []
            var unverified: Set<String> = []
            var overlaps: Set<String> = []
            if migrated.events.contains(where: { $0.sourceEventID == nil }) {
                if identifiedReference == nil {
                    let reference = FileManager.default.fileExists(atPath: archiveURL.path)
                        ? try UsageArchive.events(at: archiveURL, excludingLegacy: true) : []
                    var identities: [String: [String]] = [:]
                    for event in reference {
                        try Task.checkCancellation()
                        guard let id = event.sourceEventID else { continue }
                        let fingerprint = try UsageIdentity.fingerprint(event)
                        identities["fingerprint|" + fingerprint, default: []].append(id)
                        if let scope = legacyProducerScope(event) {
                            identities["source|" + scope + "|" + fingerprint, default: []].append(id)
                        }
                    }
                    identifiedReference = identities
                }
                var occurrences: [String: Int] = [:]
                var matchedIDs = Set(migrated.events.compactMap { event in
                    event.sourceEventID.map { event.tool.rawValue + "|" + $0 }
                })
                for index in migrated.events.indices where migrated.events[index].sourceEventID == nil {
                    try Task.checkCancellation()
                    let event = migrated.events[index]
                    let fingerprint = try UsageIdentity.fingerprint(event)
                    let identity = legacyProducerScope(event).map { "source|" + $0 + "|" + fingerprint }
                        ?? "fingerprint|" + fingerprint
                    guard let ids = identifiedReference?[identity] else { continue }
                    var ordinal = occurrences[identity, default: 0]
                    while ordinal < ids.count && matchedIDs.contains(event.tool.rawValue + "|" + ids[ordinal]) {
                        ordinal += 1
                    }
                    occurrences[identity] = ordinal + 1
                    guard ordinal < ids.count else { continue }
                    migrated.events[index].sourceEventID = ids[ordinal]
                    matchedIDs.insert(event.tool.rawValue + "|" + ids[ordinal])
                }
            }
            if original.version < 8 {
                let oldRolloutTotals: [String: [Int]]
                do { oldRolloutTotals = try rolloutTotals(migrated.events) }
                catch UsageArchive.Failure.invalidEvent {
                    try recordLegacyReadFailure(UsageArchive.Failure.invalidEvent, source: source,
                                                archive: archiveURL, stamp: stamp, content: originalData)
                    continue
                }
                if canonical == nil {
                    let reference = FileManager.default.fileExists(atPath: archiveURL.path)
                        ? try UsageArchive.events(at: archiveURL, tools: [.codex], excludingLegacy: true) : []
                    canonical = try legacyCanonicalEvents(in: reference)
                    referenceTotals = try rolloutTotals(reference)
                }
                for (scope, oldTotals) in oldRolloutTotals {
                    guard let currentTotals = referenceTotals?[scope] else { continue }
                    if oldTotals == currentTotals { covered.insert(scope) }
                    else { unverified.insert(scope) }
                }
                var matched: Set<String> = []
                for index in migrated.events.indices where migrated.events[index].tool == .codex {
                    try Task.checkCancellation()
                    let event = migrated.events[index]
                    if let scope = UsageIdentity.rolloutID(event.metadata?.sourcePath),
                       covered.contains(scope) || unverified.contains(scope) { continue }
                    guard let identity = try scopedLegacyIdentity(event),
                          let current = canonical?[identity], matched.insert(identity).inserted,
                          event.sourceEventID == nil || event.sourceEventID == current.sourceEventID else { continue }
                    migrated.events[index].model = current.model
                    migrated.events[index].sourceEventID = current.sourceEventID
                    migrated.events[index].provider = current.provider ?? event.provider
                    migrated.events[index].qualifiedModel = current.qualifiedModel ?? event.qualifiedModel
                    migrated.events[index].modelFallback = current.modelFallback ?? event.modelFallback
                    migrated.events[index].metadata?.sourcePath = current.metadata?.sourcePath
                }
            }
            if original.version < UsageSnapshot.currentVersion {
                if otherReference == nil {
                    let tools = Set(ToolID.allCases).subtracting([.codex])
                    let reference = FileManager.default.fileExists(atPath: archiveURL.path)
                        ? try UsageArchive.events(at: archiveURL, tools: tools, excludingLegacy: true) : []
                    var vectors: [LegacyUsageVector: Set<String>] = [:]
                    var unknown: [LegacyUsageVector: Set<String>] = [:]
                    for event in reference {
                        try Task.checkCancellation()
                        let fingerprint = try UsageIdentity.fingerprint(event)
                        let global = LegacyUsageVector(event, includeScope: false)
                        vectors[global, default: []].insert(fingerprint)
                        if legacyProducerScope(event) != nil {
                            vectors[LegacyUsageVector(event), default: []].insert(fingerprint)
                        } else { unknown[global, default: []].insert(fingerprint) }
                    }
                    otherReference = vectors
                    unknownReference = unknown
                }
                for event in migrated.events where event.tool != .codex && event.sourceEventID == nil {
                    let candidates = otherReference?[LegacyUsageVector(event)]
                        ?? unknownReference?[LegacyUsageVector(event, includeScope: false)]
                    guard let candidates else { continue }
                    let fingerprint = try UsageIdentity.fingerprint(event)
                    if !candidates.contains(fingerprint) { overlaps.insert(fingerprint) }
                }
                // Um SQLite gravado fora do migrador pode conter a soma antiga
                // OpenCodex. Preservar a correcao em quarentena evita somar a
                // mesma chamada novamente sem reescrever o registro atual.
                for index in migrated.events.indices where migrated.events[index].tool == .opencodex
                    && migrated.events[index].sourceEventID == nil {
                    let event = migrated.events[index]
                    let originalEvent = original.events[index]
                    guard event.input != originalEvent.input || event.output != originalEvent.output else { continue }
                    var before = event
                    before.input = originalEvent.input
                    before.output = originalEvent.output
                    let previous = otherReference?[LegacyUsageVector(before)]
                        ?? unknownReference?[LegacyUsageVector(before, includeScope: false)]
                    guard previous?.contains(try UsageIdentity.fingerprint(before)) == true else { continue }
                    let fingerprint = try UsageIdentity.fingerprint(event)
                    let current = otherReference?[LegacyUsageVector(event)]
                        ?? unknownReference?[LegacyUsageVector(event, includeScope: false)]
                    if current?.contains(fingerprint) != true { overlaps.insert(fingerprint) }
                }
            }
            let warning = unverified.isEmpty && overlaps.isEmpty ? nil
                : "Representacao legada sem identidade ou cobertura demonstrada: registros preservados fora dos totais; consumo adicional nao confirmado."
            do {
                try UsageArchive.save(migrated, at: archiveURL,
                                      legacyImport: (source.path, stamp), retiredLegacyScopes: covered,
                                      unverifiedLegacyScopes: unverified, legacyWarning: warning,
                                      unverifiedLegacyFingerprints: overlaps, legacyContent: originalData)
            } catch let error as UsageArchive.Failure {
                switch error {
                case .invalidEvent, .duplicateIdentity:
                    try recordLegacyReadFailure(error, source: source, archive: archiveURL,
                                                stamp: stamp, content: originalData)
                    continue
                default: throw error
                }
            } catch let error as EncodingError {
                try recordLegacyReadFailure(error, source: source, archive: archiveURL,
                                            stamp: stamp, content: originalData)
                continue
            }
            if let warning { AppLog.cache.warning("\(warning, privacy: .public)") }
            imported[source.path] = stamp
            changed = true
            identifiedReference = nil
            canonical = nil
            referenceTotals = nil
            otherReference = nil
            unknownReference = nil
        }
        return changed
    }

    private struct LegacyUsageVector: Hashable {
        let tool: ToolID
        let model: String
        let input: Int
        let output: Int
        let cache: Int
        let total: Int
        let scope: String?

        init(_ event: TokenEvent, includeScope: Bool = true) {
            tool = event.tool
            model = Aggregation.normalizedModel(event.model)
            input = event.input
            output = event.output
            cache = event.cache
            total = event.total
            scope = includeScope ? UsageCache.legacyProducerScope(event) : nil
        }
    }

    private static func recordLegacyReadFailure(_ error: Error, source: URL, archive: URL,
                                                stamp: FileStamp? = nil, content: Data? = nil) throws {
        let warning = "Cache legado nao importado (\(source.lastPathComponent)): \(error.localizedDescription)"
        AppLog.cache.error("\(warning, privacy: .public)")
        try UsageArchive.recordLegacyFailure(path: source.path, detail: warning, at: archive,
                                            stamp: stamp, content: content)
    }

    private static func legacyProducerScope(_ event: TokenEvent) -> String? {
        guard let path = event.metadata?.sourcePath else { return nil }
        return UsageIdentity.rolloutID(path) ?? path
    }

    private static func rolloutTotals(_ events: [TokenEvent]) throws -> [String: [Int]] {
        var totals: [String: [Int]] = [:]
        for event in events where event.tool == .codex {
            try Task.checkCancellation()
            guard let scope = UsageIdentity.rolloutID(event.metadata?.sourcePath) else { continue }
            var value = totals[scope] ?? [0, 0, 0, 0]
            for (index, count) in [event.input, event.output, event.cache, event.total].enumerated() {
                let next = value[index].addingReportingOverflow(count)
                guard count >= 0, !next.overflow else { throw UsageArchive.Failure.invalidEvent }
                value[index] = next.partialValue
            }
            totals[scope] = value
        }
        return totals
    }

    private static func scopedLegacyIdentity(_ event: TokenEvent) throws -> String? {
        guard let path = event.metadata?.sourcePath else { return nil }
        let file = URL(fileURLWithPath: path)
        let name = file.deletingPathExtension().lastPathComponent
        let hasRolloutID = file.pathExtension.lowercased() == "jsonl" && name.hasPrefix("rollout-")
            && UUID(uuidString: String(name.suffix(36))) != nil
        let scope = hasRolloutID ? name : path
        return scope + "|" + (try UsageIdentity.fingerprint(event, normalizedModel: ""))
    }

    private static func legacyCanonicalEvents(in events: [TokenEvent]) throws -> [String: TokenEvent] {
        var unique: [String: TokenEvent] = [:]
        var ambiguous: Set<String> = []
        for event in events {
            try Task.checkCancellation()
            guard let key = try scopedLegacyIdentity(event), !ambiguous.contains(key) else { continue }
            if unique[key] != nil { unique[key] = nil; ambiguous.insert(key) }
            else { unique[key] = event }
        }
        return unique
    }

    static func prepareLegacyMigration(_ original: UsageSnapshot) -> UsageSnapshot {
        guard original.version < 13 else { return original }
        var snapshot = original
        if snapshot.hasValidFileRanges, let ranges = snapshot.fileRanges {
            for (path, range) in ranges {
                for index in range {
                    if snapshot.events[index].metadata == nil { snapshot.events[index].metadata = UsageMetadata() }
                    snapshot.events[index].metadata?.sourcePath = path
                }
            }
        }
        for index in snapshot.events.indices where snapshot.events[index].tool == .opencodex {
            let event = snapshot.events[index]
            let sum = event.input.addingReportingOverflow(event.output)
            guard !sum.overflow, sum.partialValue > event.total,
                  event.input >= event.cache else { continue }
            // O escritor OpenCodex ja inclui cache no input e reasoning no output.
            // Os leitores anteriores a v13 somavam novamente; TOTAL e preservado.
            let input = event.input - event.cache
            guard input <= event.total else { continue }
            let output = event.total - input
            guard output <= event.output else { continue }
            snapshot.events[index].input = input
            snapshot.events[index].output = output
        }
        return snapshot
    }

    /// `requiresFreshCursor` falso (recarga de fundo, que nao busca o export do
    /// Cursor) aceita o cache do Cursor vencido: o TTL de 300 s dele sempre vence
    /// o piso de 10 min do timer, e sem isso a recarga leve nunca era leve.
    static func canReuse(
        _ snapshot: UsageSnapshot, stamps: [String: FileStamp], now: Date = Date(),
        requiresFreshCursor: Bool = true
    ) -> Bool {
        snapshot.version == UsageSnapshot.currentVersion && snapshot.failedTools.isEmpty && snapshot.stamps == stamps
            && (!requiresFreshCursor || cursorIsFresh(snapshot, now: now))
    }

    static func cursorIsFresh(_ snapshot: UsageSnapshot, now: Date) -> Bool {
        guard let saved = snapshot.cursorSavedAt else { return false }
        let age = now.timeIntervalSince(saved)
        return age >= 0 && age < 300
    }

    static func canReuseTool(
        _ tool: ToolID, snapshot: UsageSnapshot, stamps: [String: FileStamp], now: Date, customRoots: [URL] = []
    ) -> Bool {
        guard snapshot.version == UsageSnapshot.currentVersion, !snapshot.failedTools.contains(tool.rawValue) else {
            return false
        }
        if tool == .cursor && !cursorIsFresh(snapshot, now: now) { return false }
        let roots = UsageSources.stampRoots(for: tool, custom: customRoots).map(\.path)
        func belongs(_ path: String) -> Bool {
            roots.contains { path == $0 || path.hasPrefix($0 + "/") }
        }
        return snapshot.stamps.filter { belongs($0.key) } == stamps.filter { belongs($0.key) }
    }

    static func save(_ snapshot: UsageSnapshot, destinations: [URL]? = nil) throws {
        if destinations == nil {
            _ = try UsageArchive.resumeRecovery(at: AppPaths.archiveFile)
            if !FileManager.default.fileExists(atPath: AppPaths.archiveFile.path),
               FileManager.default.fileExists(atPath: AppPaths.archiveBackup.path) {
                try UsageArchive.recover(from: AppPaths.archiveBackup, to: AppPaths.archiveFile)
            }
            let migrated = try importLegacyCaches(at: AppPaths.archiveFile, sources: AppPaths.cacheSources)
            try UsageArchive.save(snapshot, at: AppPaths.archiveFile)
            do {
                let backup = AppPaths.archiveBackup
                let attributes: [FileAttributeKey: Any]
                do { attributes = try FileManager.default.attributesOfItem(atPath: backup.path) }
                catch CocoaError.fileReadNoSuchFile { attributes = [:] }
                let saved = attributes[.modificationDate] as? Date
                let failed = try UsageArchive.hasLegacyFailure(path: backup.path, at: AppPaths.archiveFile)
                if migrated || failed || saved == nil || Date().timeIntervalSince(saved!) >= 86_400 {
                    try UsageArchive.backup(from: AppPaths.archiveFile, to: backup)
                    try UsageArchive.clearLegacyFailure(path: backup.path, at: AppPaths.archiveFile)
                }
            } catch {
                throw BackupFailure(detail: error.localizedDescription)
            }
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
                AppLog.cache.error("falha ao gravar cache em \(url.path, privacy: .public): \(error.localizedDescription, privacy: .public)")
                failure = error
            }
        }
        if let failure { throw failure }
    }

    static func sizeOnDisk(paths: [URL]? = nil) -> Int64 {
        // Uma copia so: o cache vive em dois arquivos identicos (suporte e
        // portatil) e os `usage-cache.json` legados nunca mais sao escritos.
        // Somar tudo inflava o indicador para cerca do dobro.
        let selected = paths ?? [AppPaths.archiveFile, URL(fileURLWithPath: AppPaths.archiveFile.path + "-wal")]
        let sizes = selected
            .compactMap { (try? $0.resourceValues(forKeys: [.fileSizeKey]))?.fileSize }
            .map(Int64.init)
        return paths == nil ? sizes.reduce(0, +) : sizes.max() ?? 0
    }

    static func stamp(for url: URL) -> FileStamp? {
        try? checkedStamp(for: url)
    }

    static func checkedStamp(for url: URL) throws -> FileStamp {
        let url = URL(fileURLWithPath: url.path)
        let values = try url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
        var info = stat()
        guard lstat(url.path, &info) == 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        let wal = URL(fileURLWithPath: url.path + "-wal")
        let walValues = ["db", "sqlite", "vscdb"].contains(url.pathExtension.lowercased())
            ? try? wal.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey]) : nil
        var walInfo = stat()
        let hasWAL = walValues != nil && lstat(wal.path, &walInfo) == 0
        return FileStamp(
            path: url.path,
            size: Int64(values.fileSize ?? 0),
            mtime: values.contentModificationDate?.timeIntervalSince1970 ?? 0,
            walSize: walValues?.fileSize.map(Int64.init),
            walMtime: walValues?.contentModificationDate?.timeIntervalSince1970,
            changeTime: Double(info.st_ctimespec.tv_sec) + Double(info.st_ctimespec.tv_nsec) / 1_000_000_000,
            fileIdentity: UInt64(info.st_ino),
            walChangeTime: hasWAL ? Double(walInfo.st_ctimespec.tv_sec) + Double(walInfo.st_ctimespec.tv_nsec) / 1_000_000_000 : nil,
            walFileIdentity: hasWAL ? UInt64(walInfo.st_ino) : nil
        )
    }

    /// Resultado do passe de stamps: o que foi lido e quais ferramentas
    /// falharam. Falha de uma origem (pasta ilegivel, volume sumindo) e
    /// registrada por FERRAMENTA para a recarga preservar os eventos dela, em
    /// vez de derrubar o snapshot inteiro.
    struct StampScan: Sendable {
        var stamps: [String: FileStamp]
        var failedTools: Set<ToolID>

        static let empty = StampScan(stamps: [:], failedTools: [])
    }

    /// Passe tolerante: cada ferramenta e enumerada e carimbada dentro do
    /// proprio try; quem falha entra em `failedTools` e as demais seguem.
    static func scanStamps(
        roots: (ToolID) -> [URL],
        readStamp: (URL) throws -> FileStamp = { try checkedStamp(for: $0) }
    ) -> StampScan {
        var stamps: [String: FileStamp] = [:]
        var failed: Set<ToolID> = []
        for tool in ToolID.allCases {
            do {
                let parciais = try currentStamps(
                    roots: { $0 == tool ? roots(tool) : [] }, readStamp: readStamp)
                stamps.merge(parciais) { atual, _ in atual }
            } catch {
                failed.insert(tool)
                AppLog.cache.error(
                    "ferramenta \(tool.rawValue, privacy: .public) falhou no passe de stamps: \(error.localizedDescription, privacy: .public)")
            }
        }
        return StampScan(stamps: stamps, failedTools: failed)
    }

    static func currentStamps(
        roots: (ToolID) -> [URL] = { tool in
            tool == .cursor
                ? [
                    FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
                        "Library/Application Support/Cursor/User/globalStorage/state.vscdb")
                ]
                : tool.sessionRoots
        },
        readStamp: (URL) throws -> FileStamp = { try checkedStamp(for: $0) }
    ) throws -> [String: FileStamp] {
        var stamps: [String: FileStamp] = [:]
        // Raiz-arquivo e fonte canonica declarada: stampavel pela extensao,
        // sem depender do catalogo de accepts da ferramenta. Foi exatamente um
        // arquivo de banco fora do catalogo que congelou o Devin em 0.30-0.35.
        let stampableExtensions: Set<String> = ["json", "jsonl", "db", "sqlite", "vscdb", "zstd"]
        for tool in ToolID.allCases {
            for root in roots(tool) where FileManager.default.fileExists(atPath: root.path) {
                var isDir: ObjCBool = false
                FileManager.default.fileExists(atPath: root.path, isDirectory: &isDir)
                let files = isDir.boolValue
                    ? try FileWalker.filesChecked(
                        in: root, extensions: stampableExtensions,
                        excludingDirectories: UsageSources.excludedDirectories(for: tool)
                    )
                    : [root]
                for file in files {
                    let stampable = !isDir.boolValue
                        ? stampableExtensions.contains(file.pathExtension.lowercased())
                            || UsageSources.accepts(file, tool: tool, in: root)
                        : UsageSources.accepts(file, tool: tool, in: root)
                    guard stampable else { continue }
                    do {
                        stamps[file.path] = try readStamp(file)
                    } catch CocoaError.fileReadNoSuchFile {
                        // A fonte pode desaparecer depois da enumeracao.
                        continue
                    }
                }
            }
        }
        return stamps
    }
}
