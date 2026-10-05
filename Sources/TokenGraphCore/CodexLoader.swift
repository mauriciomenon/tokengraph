import Foundation

enum CodexLoader {
    struct LoadResult {
        var events: [TokenEvent]
        var fileRanges: [String: Range<Int>]
        var modernFiles: Set<String>
    }

    static func load() throws -> [TokenEvent] {
        try load(previous: nil, stamps: [:], force: true).events
    }

    static func load(
        previous: UsageSnapshot?, stamps: [String: FileStamp], force: Bool, roots: [URL] = ToolID.codex.sessionRoots
    ) throws -> LoadResult {
        let files = try roots.flatMap { root -> [URL] in
            do {
                if try root.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true {
                    return root.pathExtension.lowercased() == "jsonl" ? [root] : []
                }
            } catch CocoaError.fileReadNoSuchFile {
                return []
            }
            return try FileWalker.filesChecked(in: root, extensions: ["jsonl"])
        }
        let uniqueFiles = Dictionary(
            files.map { ($0.standardizedFileURL.resolvingSymlinksInPath().path, $0) },
            uniquingKeysWith: { first, _ in first }
        ).values

        return try loadFiles(Array(uniqueFiles), previous: force ? nil : previous, stamps: stamps)
    }

    static func loadFiles(
        _ files: [URL], previous: UsageSnapshot?, stamps: [String: FileStamp],
        parse: (URL) throws -> [TokenEvent] = events(in:)
    ) throws -> LoadResult {
        var events: [TokenEvent] = []
        var ranges: [String: Range<Int>] = [:]
        var responses: [String: CodexUsage] = [:]
        var modernFiles: Set<String> = []
        let previousModernFiles = previous?.codexModernFiles ?? []
        let currentFiles = Set(files.map(\.path))
        let canReuseModern = previousModernFiles.allSatisfy { path in
            currentFiles.contains(path) && stamps[path] != nil && stamps[path] == previous?.stamps[path]
        }
        for file in files.sorted(by: { $0.path < $1.path }) {
            let start = events.count
            let loaded: ArraySlice<TokenEvent>
            if let previous, previous.version == UsageSnapshot.currentVersion,
                !previousModernFiles.contains(file.path) || canReuseModern,
                let range = previous.fileRanges?[file.path],
                range.lowerBound >= 0, range.upperBound <= previous.events.count,
                let stamp = stamps[file.path], stamp == previous.stamps[file.path] {
                loaded = previous.events[range]
                if previousModernFiles.contains(file.path) { modernFiles.insert(file.path) }
            } else {
                let before = UsageCache.stamp(for: file)
                loaded = try parse(file)[...]
                guard let before, before == UsageCache.stamp(for: file) else {
                    throw LoaderError.message(
                        "Sessao Codex mudou durante a leitura: \(file.lastPathComponent). Atualize novamente.")
                }
            }
            for event in loaded {
                guard let id = event.sourceEventID else {
                    events.append(event)
                    continue
                }
                if id.hasPrefix("codex-response:") { modernFiles.insert(file.path) }
                let usage = CodexUsage(event: event)
                if let existing = responses[id] {
                    guard existing == usage else {
                        throw LoaderError.message("Copias Codex da mesma resposta divergem no consumo.")
                    }
                } else {
                    responses[id] = usage
                    events.append(event)
                }
            }
            ranges[file.path] = start..<events.count
        }
        return LoadResult(events: events, fileRanges: ranges, modernFiles: modernFiles)
    }

    static func events(in file: URL) throws -> [TokenEvent] {
        var session = CodexSession(sourcePath: file.path)
        try FileWalker.forEachJSONL(in: file, skipping: isNonUsageRecord) { line in
            guard let object = JSONValue.object(try JSONSerialization.jsonObject(with: Data(line.utf8))) else { return }
            try session.append(object)
        }
        return session.finish().map { event in
            var event = event
            event.metadata?.sourcePath = file.path
            return event
        }
    }

    static func isNonUsageRecord(_ prefix: Data) -> Bool {
        // Examina somente o envelope ASCII, sem decodificar o corpo ou compilar regex por linha.
        prefix.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) in
            var index = 0
            func consume(_ expected: StaticString) -> Bool {
                while index < bytes.count, [9, 10, 13, 32].contains(bytes[index]) { index += 1 }
                return expected.withUTF8Buffer { value in
                    guard value.count <= bytes.count - index else { return false }
                    for offset in value.indices where bytes[index + offset] != value[offset] { return false }
                    index += value.count
                    return true
                }
            }
            guard consume("{"), consume("\"timestamp\""), consume(":"), consume("\"") else { return false }
            while index < bytes.count, bytes[index] != 34 {
                index += bytes[index] == 92 ? 2 : 1
            }
            guard index < bytes.count else { return false }
            index += 1
            guard consume(","), consume("\"type\""), consume(":") else { return false }
            return (consume("\"response_item\"") || consume("\"compacted\"")) && consume(",")
        }
    }

    static func extractModel(from payload: [String: Any]) -> String? {
        if let model = JSONValue.string(payload["model"]) ?? JSONValue.string(payload["model_name"]) {
            return model
        }
        if let info = JSONValue.object(payload["info"]) {
            if let model = JSONValue.string(info["model"]) ?? JSONValue.string(info["model_name"]) {
                return model
            }
            if let metadata = JSONValue.object(info["metadata"]), let model = JSONValue.string(metadata["model"]) {
                return model
            }
        }
        if let metadata = JSONValue.object(payload["metadata"]) {
            return JSONValue.string(metadata["model"])
        }
        return nil
    }
}
