import Foundation
import Darwin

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
        [
            cacheFile, portableCache,
            support.appendingPathComponent("usage-cache.json"),
            portable.appendingPathComponent("usage-cache.json")
        ]
    }

    private static func migrate(from old: URL, to neu: URL) {
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: old.path) else { return }
        if !fileManager.fileExists(atPath: neu.path) {
            do { try fileManager.moveItem(at: old, to: neu) }
            catch { AppLog.cache.error("falha ao migrar \(old.lastPathComponent, privacy: .public): \(error.localizedDescription, privacy: .public)") }
            return
        }
        for name in ["settings.json", "usage-cache.plist", "usage-cache.json"] {
            let destination = neu.appendingPathComponent(name)
            let source = old.appendingPathComponent(name)
            if !fileManager.fileExists(atPath: destination.path), fileManager.fileExists(atPath: source.path) {
                do { try fileManager.copyItem(at: source, to: destination) }
                catch { AppLog.cache.error("falha ao migrar \(name, privacy: .public): \(error.localizedDescription, privacy: .public)") }
            }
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
                let backup = url.deletingLastPathComponent().appendingPathComponent(
                    "settings.corrupt-\(Int(Date().timeIntervalSince1970))-\(UUID().uuidString).json")
                try data.write(to: backup, options: .withoutOverwriting)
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

    private static func withLock<T>(_ url: URL, _ body: () throws -> T) throws -> T {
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
            do {
                if let snapshot = try UsageArchive.load(at: AppPaths.archiveFile) { return snapshot }
            } catch {
                AppLog.cache.error("Historico SQLite nao carregado: \(error.localizedDescription, privacy: .public)")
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
        if sources == nil, let original = eleito {
            let migrated = prepareLegacyMigration(original)
            eleito = migrated
            do { try UsageArchive.save(migrated, at: AppPaths.archiveFile) }
            catch { AppLog.cache.error("Migracao SQLite pendente; cache original preservado: \(error.localizedDescription, privacy: .public)") }
        }
        return eleito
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
            // O leitor v12 adicionava esses contadores novamente; TOTAL e preservado.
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
            try UsageArchive.save(snapshot, at: AppPaths.archiveFile)
            do {
                let backup = AppPaths.archiveBackup
                let attributes: [FileAttributeKey: Any]
                do { attributes = try FileManager.default.attributesOfItem(atPath: backup.path) }
                catch CocoaError.fileReadNoSuchFile { attributes = [:] }
                let saved = attributes[.modificationDate] as? Date
                if saved == nil || Date().timeIntervalSince(saved!) >= 86_400 {
                    try UsageArchive.backup(from: AppPaths.archiveFile, to: backup)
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
