import Foundation

struct UsageRefreshIO: Sendable {
    var loadCache: @Sendable () -> UsageSnapshot? = { UsageCache.load() }
    var stamps: @Sendable () throws -> [String: FileStamp] = { try UsageCache.currentStamps() }
    var save: @Sendable (UsageSnapshot) throws -> Void = { try UsageCache.save($0) }
    var size: @Sendable () -> Int64 = { UsageCache.sizeOnDisk() }
    var load: @Sendable (ToolID, UsageSnapshot?, [String: FileStamp], Bool)
        -> (events: [TokenEvent], status: ToolStatus, fileRanges: [String: Range<Int>]) = {
            UsageLoaders.load($0, previous: $1, stamps: $2, force: $3)
        }
}

struct RefreshOutcome: Sendable {
    var snapshot: UsageSnapshot
    var fromCache: Bool
    var cacheError: String?
}

enum UsageRefresh {
    static func run(previous: UsageSnapshot?, stamps: [String: FileStamp], force: Bool,
                    refreshRemote: Bool, now: Date = Date(), io: UsageRefreshIO) -> RefreshOutcome {
        var cache = previous
        var diagnostics: [String] = []
        if let previous, previous.version != UsageSnapshot.currentVersion {
            cache?.fileRanges = nil
        }
        if let previous, !previous.hasValidFileRanges {
            cache?.fileRanges = nil
            diagnostics.append("Indice de arquivos do cache invalido; Codex sera relido.")
        }
        let invalidIndex = !diagnostics.isEmpty
        if invalidIndex { NSLog("%@", diagnostics[0]) }
        if !force, !refreshRemote, !invalidIndex, let cache, cache.fileRanges != nil,
           UsageCache.canReuse(cache, stamps: stamps, now: now) {
            var reused = cache
            if reused.statuses == nil { reused.statuses = UsageStore.makeStatuses(from: reused.events) }
            return RefreshOutcome(snapshot: reused, fromCache: true)
        }
        // Apenas intervalos: nao duplicar os eventos em vetores por ferramenta.
        var spans: [ToolID: [Range<Int>]] = [:]
        if let cache {
            var start = 0
            while start < cache.events.count {
                let tool = cache.events[start].tool
                var end = start + 1
                while end < cache.events.count, cache.events[end].tool == tool { end += 1 }
                spans[tool, default: []].append(start..<end)
                start = end
            }
        }
        let oldStatuses = cache?.statuses ?? UsageStore.makeStatuses(from: cache?.events ?? [])
        var events: [TokenEvent] = []
        events.reserveCapacity(cache?.events.count ?? 0)
        var statuses: [ToolStatus] = []
        var ranges: [String: Range<Int>] = [:]
        var indexedCodex = false
        var failed: [String] = []
        var cursorSavedAt = cache?.cursorSavedAt
        var acceptedStamps = stamps
        for tool in ToolID.allCases {
            let oldStatus = oldStatuses.first { $0.tool == tool }
            let toolForce = force || (tool == .cursor && refreshRemote) || (tool == .codex && (invalidIndex || cache?.fileRanges == nil
                || cache?.failedTools.contains(ToolID.codex.rawValue) == true))
            let reuse = !toolForce && cache.map {
                UsageCache.canReuseTool(tool, snapshot: $0, stamps: stamps, now: now)
            } == true && oldStatus != nil
            let loaded = reuse ? nil : io.load(tool, cache, stamps, toolForce)
            var status = loaded?.status ?? oldStatus!
            let preserve = reuse || status.warning != nil
            let offset = events.count
            if preserve {
                if let cache {
                    for span in spans[tool] ?? [] { events.append(contentsOf: cache.events[span]) }
                    if tool == .codex, let oldRanges = cache.fileRanges {
                        indexedCodex = true
                        for (path, range) in oldRanges {
                            let before = (spans[tool] ?? []).reduce(0) {
                                $0 + max(0, min($1.upperBound, range.lowerBound) - $1.lowerBound)
                            }
                            ranges[path] = (offset + before)..<(offset + before + range.count)
                        }
                    }
                }
                if let warning = status.warning {
                    failed.append(tool.rawValue)
                    if let oldStatus, events.count > offset { status = oldStatus }
                    status.warning = "Dados anteriores preservados: " + warning
                    // Stamps devem descrever os dados preservados, nao a tentativa falha.
                    let roots = tool == .cursor
                        ? [FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Cursor/User/globalStorage/state.vscdb").path]
                        : tool.sessionRoots.map(\.path)
                    let belongs: (String) -> Bool = { path in
                        roots.contains { path == $0 || path.hasPrefix($0 + "/") }
                    }
                    acceptedStamps = acceptedStamps.filter { !belongs($0.key) }
                    for (path, stamp) in cache?.stamps ?? [:] where belongs(path) { acceptedStamps[path] = stamp }
                }
            } else if let loaded {
                events.append(contentsOf: loaded.events)
                if tool == .codex {
                    indexedCodex = loaded.fileRanges.values.allSatisfy {
                        $0.lowerBound >= 0 && $0.upperBound <= loaded.events.count
                    }
                    if indexedCodex {
                        for (path, range) in loaded.fileRanges {
                            ranges[path] = (offset + range.lowerBound)..<(offset + range.upperBound)
                        }
                    } else {
                        diagnostics.append("Indice produzido pelo carregador fora dos limites; reutilizacao por arquivo desativada.")
                    }
                }
                if tool == .cursor { cursorSavedAt = now }
            }
            statuses.append(status)
        }
        var snapshot = UsageSnapshot(savedAt: now, stamps: acceptedStamps, events: events,
                                     failedTools: failed.sorted(), statuses: statuses, cursorSavedAt: cursorSavedAt,
                                     fileRanges: indexedCodex ? ranges : nil)
        if !snapshot.hasValidFileRanges {
            snapshot.fileRanges = nil
            diagnostics.append("Indice produzido pelo carregador invalido; reutilizacao por arquivo desativada.")
        }
        do { try io.save(snapshot) }
        catch { diagnostics.append("Falha ao gravar cache: \(error.localizedDescription)") }
        return RefreshOutcome(snapshot: snapshot, fromCache: false,
                              cacheError: diagnostics.isEmpty ? nil : diagnostics.joined(separator: "\n"))
    }
}
