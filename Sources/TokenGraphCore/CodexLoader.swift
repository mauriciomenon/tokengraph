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
        let uniqueFiles = Dictionary(files.map { ($0.standardizedFileURL.resolvingSymlinksInPath().path, $0) },
                                     uniquingKeysWith: { first, _ in first }).values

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

    fileprivate static func extractModel(from payload: [String: Any]) -> String? {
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

private struct CodexSession {
    var events: [TokenEvent] = []
    var previous: CodexUsage?
    var currentModel = ""
    var responses: [String: CodexUsage] = [:]
    var pending: [(id: String, usage: CodexUsage, cumulative: CodexUsage?)] = []
    var lastLegacy: (index: Int, cumulative: CodexUsage)?
    var observedCumulative: CodexUsage?
    var sessionID: String?
    var selectedModel: String?
    let sourcePath: String
    var legacyOccurrences: [Double: Int] = [:]

    mutating func append(_ object: [String: Any]) throws {
        let type = JSONValue.string(object["type"])
        let payload = JSONValue.object(object["payload"]) ?? [:]
        if type == "session_meta" { sessionID = JSONValue.string(payload["id"]) }
        if let model = CodexLoader.extractModel(from: payload) {
            currentModel = model
            if type == "turn_context" { selectedModel = model }
        }
        if type == "token_usage_record" {
            try appendResponse(payload, date: JSONValue.date(object["timestamp"]))
        } else if type == "event_msg", JSONValue.string(payload["type"]) == "token_count" {
            guard let date = JSONValue.date(object["timestamp"]) else {
                let info = JSONValue.object(payload["info"]) ?? [:]
                let last = try CodexUsage.parse(JSONValue.object(info["last_token_usage"]))
                let cumulative = try CodexUsage.parse(JSONValue.object(info["total_token_usage"]))
                if (last?.total ?? 0) > 0 || (cumulative?.total ?? 0) > 0 {
                    throw LoaderError.message("Codex: consumo legado sem data valida.")
                }
                return
            }
            try appendLegacy(payload, date: date)
        }
    }

    mutating func observe(_ cumulative: CodexUsage) {
        if let observedCumulative, cumulative.rolledBack(from: observedCumulative) {
            pending.removeAll()
            lastLegacy = nil
        }
        observedCumulative = cumulative
    }

    mutating func appendResponse(_ payload: [String: Any], date: Date?) throws {
        guard let date,
              let id = JSONValue.string(payload["response_id"]), !id.isEmpty,
              let rawUsage = JSONValue.object(payload["usage"]) else {
            throw LoaderError.message("Registro de resposta Codex incompleto.")
        }
        let usage = try CodexUsage.parse(rawUsage, preserveZero: true)
        let cumulative = try CodexUsage.parse(JSONValue.object(payload["thread_token_usage"]),
                             preserveZero: true)
        guard let usage, usage.total > 0 else { return }
        if let existing = responses[id] {
            guard existing == usage else {
                throw LoaderError.message("Resposta Codex repetida diverge no consumo.")
            }
            return
        }
        responses[id] = usage
        if let cumulative {
            observe(cumulative)
        }
        var responseMetadata = try metadata(rawUsage, payload: payload, reported: CodexLoader.extractModel(from: payload))
        if let cumulative, let legacy = lastLegacy, legacy.cumulative == cumulative,
           CodexUsage(event: events[legacy.index]).contains(usage) {
            responseMetadata.supersededLegacyFingerprints = [try UsageIdentity.fingerprint(events[legacy.index])]
            let remaining = CodexUsage(event: events[legacy.index]).subtracting(usage)
            events[legacy.index].input = remaining.input
            events[legacy.index].output = remaining.output
            events[legacy.index].cache = remaining.cached
            events[legacy.index].total = remaining.total
            if remaining.total == 0, let legacyID = events[legacy.index].sourceEventID {
                responseMetadata.supersededSourceEventIDs = [legacyID]
            }
        } else {
            pending.append((id, usage, cumulative))
        }
        events.append(TokenEvent(date: date, tool: .codex, model: currentModel,
                         input: usage.input, output: usage.output,
                         cache: usage.cached, total: usage.total, sourceEventID: "codex-response:\(id)",
                         metadata: responseMetadata))
    }

    mutating func appendLegacy(_ payload: [String: Any], date: Date) throws {
        let stamp = date.timeIntervalSince1970
        let occurrence = legacyOccurrences[stamp, default: 0]
        legacyOccurrences[stamp] = occurrence + 1
        let identity = "codex-legacy:\(sessionID ?? sourcePath):\(stamp):\(occurrence)"
        let info = JSONValue.object(payload["info"]) ?? [:]
        let last = try CodexUsage.parse(JSONValue.object(info["last_token_usage"]), preserveZero: true)
        let totalUsage = try CodexUsage.parse(JSONValue.object(info["total_token_usage"]))
        if let totalUsage {
            observe(totalUsage)
        }
        let delta: CodexUsage?
        if let totalUsage {
            if let previous, totalUsage.rolledBack(from: previous) {
                delta = last ?? totalUsage
            } else {
                delta = totalUsage.subtracting(previous)
            }
            previous = totalUsage
        } else {
            delta = last
            if let last {
                previous = try (previous ?? .zero).adding(last)
            }
        }
        guard var delta, delta.total > 0 else { return }
        let originalFingerprint = try UsageIdentity.fingerprint(TokenEvent(date: date, tool: .codex, model: currentModel,
            input: delta.input, output: delta.output, cache: delta.cached, total: delta.total))
        let baseline = totalUsage?.subtracting(delta)
        var unaccounted: [(id: String, usage: CodexUsage, cumulative: CodexUsage?)] = []
        var coveredResponses = Set<String>()
        for response in pending {
            let covered: Bool
            if let cumulative = response.cumulative, let totalUsage, let baseline {
                covered = totalUsage.contains(cumulative)
                    && cumulative.contains(response.usage)
                    && cumulative.subtracting(response.usage).contains(baseline)
            } else { covered = response.usage == last }
            if covered, delta.contains(response.usage) {
                delta = delta.subtracting(response.usage)
                coveredResponses.insert("codex-response:\(response.id)")
            } else { unaccounted.append(response) }
        }
        pending = unaccounted
        if let index = events.firstIndex(where: { $0.sourceEventID.map(coveredResponses.contains) == true }) {
            let fingerprints = events[index].metadata?.supersededLegacyFingerprints ?? []
            events[index].metadata?.supersededLegacyFingerprints = fingerprints + [originalFingerprint]
        }
        guard delta.total > 0 else {
            if let index = events.firstIndex(where: { $0.sourceEventID.map(coveredResponses.contains) == true }) {
                let earlier = events[index].metadata?.supersededSourceEventIDs ?? []
                events[index].metadata?.supersededSourceEventIDs = earlier + [identity]
            }
            return
        }
        if let totalUsage { lastLegacy = (events.count, totalUsage) }
        events.append(
            TokenEvent(
                date: date,
                tool: .codex,
                model: currentModel,
                input: delta.input,
                output: delta.output,
                cache: delta.cached,
                total: delta.total, sourceEventID: identity,
                metadata: try metadata(JSONValue.object(info["last_token_usage"]) ?? JSONValue.object(info["total_token_usage"]) ?? [:], payload: payload, reported: CodexLoader.extractModel(from: payload))
            )
        )
    }

    private func metadata(_ usage: [String: Any], payload: [String: Any], reported: String?) throws -> UsageMetadata {
        var metadata = try UsageMetadataCapture.capture(usage: usage, record: payload,
            model: reported ?? selectedModel ?? currentModel, origin: reported == nil ? "selected" : "reported")
        metadata.sessionID = metadata.sessionID ?? sessionID
        metadata.requestedModel = metadata.requestedModel ?? selectedModel
        return metadata
    }

    mutating func finish() -> [TokenEvent] {
        if let primeiro = events.first(where: { !$0.model.isEmpty })?.model {
            for index in events.indices where events[index].model.isEmpty {
                events[index].model = primeiro
            }
        }
        return events.filter { $0.total > 0 }
    }
}

private struct CodexUsage: Equatable {
    var input: Int
    var cached: Int
    var output: Int
    var total: Int

    init(input: Int, cached: Int, output: Int, total: Int) {
        self.input = input
        self.cached = cached
        self.output = output
        self.total = total
    }

    init(event: TokenEvent) {
        self.init(input: event.input, cached: event.cache, output: event.output, total: event.total)
    }

    func contains(_ other: CodexUsage) -> Bool {
        input >= other.input && cached >= other.cached && output >= other.output && total >= other.total
    }

    static let zero = CodexUsage(input: 0, cached: 0, output: 0, total: 0)

    static func parse(_ object: [String: Any]?, preserveZero: Bool = false) throws -> CodexUsage? {
        guard let object else { return nil }
        for key in ["input_tokens", "cached_input_tokens", "cache_read_input_tokens", "cache_write_input_tokens",
                    "output_tokens", "reasoning_output_tokens", "total_tokens"] {
            if let raw = object[key] {
                guard let value = JSONValue.int(raw), value >= 0 else {
                    throw LoaderError.message("Contador Codex invalido: \(key).")
                }
            }
        }
        let input = JSONValue.int(object["input_tokens"]) ?? 0
        let cached =
            JSONValue.int(object["cached_input_tokens"]) ?? JSONValue.int(object["cache_read_input_tokens"]) ?? 0
        let output = JSONValue.int(object["output_tokens"]) ?? 0
        let sum = input.addingReportingOverflow(output)
        guard !sum.overflow else { throw LoaderError.message("Soma Codex fora do limite.") }
        let total = JSONValue.int(object["total_tokens"]) ?? sum.partialValue
        if !preserveZero, input == 0 && output == 0 && total == 0 {
            return nil
        }
        return CodexUsage(input: input, cached: cached, output: output, total: total)
    }

    func adding(_ other: CodexUsage) throws -> CodexUsage {
        let sums = [input.addingReportingOverflow(other.input), cached.addingReportingOverflow(other.cached),
                    output.addingReportingOverflow(other.output), total.addingReportingOverflow(other.total)]
        guard !sums.contains(where: \.overflow) else { throw LoaderError.message("Acumulado Codex fora do limite.") }
        return CodexUsage(input: sums[0].partialValue, cached: sums[1].partialValue,
                          output: sums[2].partialValue, total: sums[3].partialValue)
    }

    func subtracting(_ other: CodexUsage?) -> CodexUsage {
        CodexUsage(
            input: max(input - (other?.input ?? 0), 0),
            cached: max(cached - (other?.cached ?? 0), 0),
            output: max(output - (other?.output ?? 0), 0),
            total: max(total - (other?.total ?? 0), 0)
        )
    }

    func rolledBack(from previous: CodexUsage) -> Bool {
        input < previous.input || cached < previous.cached || output < previous.output || total < previous.total
    }
}
