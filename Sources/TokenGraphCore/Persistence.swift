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
    static var cacheFile: URL { support.appendingPathComponent("usage-cache.json") }
    static var portableCache: URL { portable.appendingPathComponent("usage-cache.json") }

    private static func migrate(from old: URL, to neu: URL) {
        let fm = FileManager.default
        guard fm.fileExists(atPath: old.path) else { return }
        if !fm.fileExists(atPath: neu.path) {
            try? fm.moveItem(at: old, to: neu)
            return
        }
        for name in ["settings.json", "usage-cache.json"] {
            let destination = neu.appendingPathComponent(name)
            let source = old.appendingPathComponent(name)
            if !fm.fileExists(atPath: destination.path), fm.fileExists(atPath: source.path) {
                try? fm.copyItem(at: source, to: destination)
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
    static let currentVersion = 6
    var version: Int = UsageSnapshot.currentVersion
    var savedAt: Date
    var stamps: [String: FileStamp]
    var events: [TokenEvent]
    var failedTools: [String] = []
    var statuses: [ToolStatus]?
    var cursorSavedAt: Date?
}

enum UsageCache {
    static func load(sources: [URL]? = nil) -> UsageSnapshot? {
        for url in sources ?? [AppPaths.cacheFile, AppPaths.portableCache] {
            if let data = try? Data(contentsOf: url),
               let snapshot = try? JSONDecoder().decode(UsageSnapshot.self, from: data),
               (4...UsageSnapshot.currentVersion).contains(snapshot.version) {
                return snapshot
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
        snapshot.version == UsageSnapshot.currentVersion && snapshot.failedTools.isEmpty && snapshot.stamps == stamps && cursorIsFresh(snapshot, now: now)
    }

    static func cursorIsFresh(_ snapshot: UsageSnapshot, now: Date) -> Bool {
        guard let saved = snapshot.cursorSavedAt else { return false }
        let age = now.timeIntervalSince(saved)
        return age >= 0 && age < 300
    }

    static func canReuseTool(_ tool: ToolID, snapshot: UsageSnapshot, stamps: [String: FileStamp], now: Date) -> Bool {
        guard snapshot.version == UsageSnapshot.currentVersion, !snapshot.failedTools.contains(tool.rawValue) else { return false }
        if tool == .cursor && !cursorIsFresh(snapshot, now: now) { return false }
        let roots = tool == .cursor
            ? [FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Cursor/User/globalStorage/state.vscdb").path]
            : tool.sessionRoots.map(\.path)
        func belongs(_ path: String) -> Bool {
            roots.contains { path == $0 || path.hasPrefix($0 + "/") }
        }
        return snapshot.stamps.filter { belongs($0.key) } == stamps.filter { belongs($0.key) }
    }

    static func save(_ snapshot: UsageSnapshot, destinations: [URL]? = nil) throws {
        let data = try JSONEncoder().encode(snapshot)
        var failure: Error?
        for url in destinations ?? [AppPaths.cacheFile, AppPaths.portableCache] {
            do {
                try data.write(to: url, options: .atomic)
            } catch {
                NSLog("Falha ao gravar cache em %@: %@", url.path, error.localizedDescription)
                failure = error
            }
        }
        if let failure { throw failure }
    }

    static func sizeOnDisk() -> Int64 {
        [AppPaths.cacheFile, AppPaths.portableCache].reduce(0) { sum, url in
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
            return sum + Int64(size)
        }
    }

    static func stamp(for url: URL) -> FileStamp? {
        guard let values = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey]) else {
            return nil
        }
        let wal = URL(fileURLWithPath: url.path + "-wal")
        let walValues = ["db", "vscdb"].contains(url.pathExtension)
            ? try? wal.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey]) : nil
        return FileStamp(
            path: url.path,
            size: Int64(values.fileSize ?? 0),
            mtime: values.contentModificationDate?.timeIntervalSince1970 ?? 0,
            walSize: walValues?.fileSize.map(Int64.init),
            walMtime: walValues?.contentModificationDate?.timeIntervalSince1970
        )
    }

    static func currentStamps() -> [String: FileStamp] {
        var stamps: [String: FileStamp] = [:]
        for tool in ToolID.allCases {
            for root in tool.sessionRoots where FileManager.default.fileExists(atPath: root.path) {
                var isDir: ObjCBool = false
                FileManager.default.fileExists(atPath: root.path, isDirectory: &isDir)
                if !isDir.boolValue {
                    if let stamp = stamp(for: root) {
                        stamps[root.path] = stamp
                    }
                    continue
                }
                for file in FileWalker.files(in: root, extensions: ["jsonl", "json", "db"]) {
                    if let stamp = stamp(for: file) {
                        stamps[file.path] = stamp
                    }
                }
            }
        }
        let cursorDB = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Cursor/User/globalStorage/state.vscdb")
        if let stamp = stamp(for: cursorDB) {
            stamps[cursorDB.path] = stamp
        }
        let openDB = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".local/share/opencode/opencode.db")
        if let stamp = stamp(for: openDB) {
            stamps[openDB.path] = stamp
        }
        return stamps
    }
}
