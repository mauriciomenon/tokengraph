import Foundation

enum AppPaths {
    static var support: URL {
        let neu = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/TokenGraph")
        migrate(
            from: FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Library/Application Support/TokenGrafos"),
            to: neu
        )
        try? FileManager.default.createDirectory(at: neu, withIntermediateDirectories: true)
        return neu
    }

    static var portable: URL {
        let neu = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".tokengraph")
        migrate(
            from: FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".tokengrafos"),
            to: neu
        )
        try? FileManager.default.createDirectory(at: neu, withIntermediateDirectories: true)
        return neu
    }

    static var settingsFile: URL { support.appendingPathComponent("settings.json") }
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
            try? fileManager.moveItem(at: old, to: neu)
            return
        }
        for name in ["settings.json", "usage-cache.plist", "usage-cache.json"] {
            let destination = neu.appendingPathComponent(name)
            let source = old.appendingPathComponent(name)
            if !fileManager.fileExists(atPath: destination.path), fileManager.fileExists(atPath: source.path) {
                try? fileManager.copyItem(at: source, to: destination)
            }
        }
    }
}

public enum SettingsStore {
    public static func load() -> AppSettings {
        if let data = try? Data(contentsOf: AppPaths.settingsFile),
           let settings = try? JSONDecoder().decode(AppSettings.self, from: data) {
            return settings
        }
        return AppSettings()
    }

    public static func save(_ settings: AppSettings, to destination: URL? = nil) throws {
        let data = try JSONEncoder().encode(settings)
        try data.write(to: destination ?? AppPaths.settingsFile, options: .atomic)
    }
}

struct FileStamp: Codable, Equatable, Sendable {
    var path: String
    var size: Int64
    var mtime: TimeInterval
    var walSize: Int64?
    var walMtime: TimeInterval?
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
    static let currentVersion = 10
    var version: Int = UsageSnapshot.currentVersion
    var savedAt: Date
    var stamps: [String: FileStamp]
    var events: [TokenEvent]
    var failedTools: [String] = []
    var statuses: [ToolStatus]?
    var cursorSavedAt: Date?
    var fileRanges: [String: Range<Int>]?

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
    static func load(sources: [URL]? = nil) -> UsageSnapshot? {
        for url in sources ?? AppPaths.cacheSources {
            do {
                let data = try Data(contentsOf: url)
                let snapshot = try data.starts(with: Data("bplist00".utf8))
                    ? PropertyListDecoder().decode(UsageSnapshot.self, from: data)
                    : JSONDecoder().decode(UsageSnapshot.self, from: data)
                if (4...UsageSnapshot.currentVersion).contains(snapshot.version) { return snapshot }
                AppLog.cache.notice("versao de cache nao suportada em \(url.path, privacy: .public): \(snapshot.version, privacy: .public)")
            } catch CocoaError.fileReadNoSuchFile {
                continue
            } catch {
                AppLog.cache.error("falha ao ler cache em \(url.path, privacy: .public): \(error.localizedDescription, privacy: .public)")
            }
        }
        return nil
    }

    static func mergePreservingFailedTools(
        loaded: [TokenEvent],
        previous: [TokenEvent]?,
        failed: Set<ToolID>
    ) -> [TokenEvent] {
        guard let previous, !failed.isEmpty else { return loaded }
        return loaded + previous.filter { failed.contains($0.tool) }
    }

    static func canReuse(_ snapshot: UsageSnapshot, stamps: [String: FileStamp], now: Date = Date()) -> Bool {
        snapshot.version == UsageSnapshot.currentVersion && snapshot.failedTools.isEmpty && snapshot.stamps == stamps
            && cursorIsFresh(snapshot, now: now)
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

    static func sizeOnDisk() -> Int64 {
        AppPaths.cacheSources.reduce(0) { sum, url in
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
            return sum + Int64(size)
        }
    }

    static func stamp(for url: URL) -> FileStamp? {
        try? checkedStamp(for: url)
    }

    static func checkedStamp(for url: URL) throws -> FileStamp {
        let url = URL(fileURLWithPath: url.path)
        let values = try url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
        let wal = URL(fileURLWithPath: url.path + "-wal")
        let walValues = ["db", "sqlite", "vscdb"].contains(url.pathExtension.lowercased())
            ? try? wal.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey]) : nil
        return FileStamp(
            path: url.path,
            size: Int64(values.fileSize ?? 0),
            mtime: values.contentModificationDate?.timeIntervalSince1970 ?? 0,
            walSize: walValues?.fileSize.map(Int64.init),
            walMtime: walValues?.contentModificationDate?.timeIntervalSince1970
        )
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
        let stampableExtensions: Set<String> = ["json", "jsonl", "db", "sqlite", "vscdb"]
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
