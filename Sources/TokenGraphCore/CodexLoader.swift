import Foundation

enum CodexLoader {
    static func load() throws -> [TokenEvent] {
        try load(previous: nil, stamps: [:], force: true).events
    }

    static func load(
        previous: UsageSnapshot?, stamps: [String: FileStamp], force: Bool
    ) throws -> (events: [TokenEvent], fileRanges: [String: Range<Int>]) {
        let files = try ToolID.codex.sessionRoots.flatMap { try FileWalker.filesChecked(in: $0, extensions: ["jsonl"]) }
        return try loadFiles(files, previous: force ? nil : previous, stamps: stamps)
    }

    static func loadFiles(
        _ files: [URL], previous: UsageSnapshot?, stamps: [String: FileStamp],
        parse: (URL) throws -> [TokenEvent] = events(in:)
    ) throws -> (events: [TokenEvent], fileRanges: [String: Range<Int>]) {
        var events: [TokenEvent] = []
        var ranges: [String: Range<Int>] = [:]
        for file in files.sorted(by: { $0.path < $1.path }) {
            let start = events.count
            if let previous, previous.version == UsageSnapshot.currentVersion,
               let range = previous.fileRanges?[file.path],
               range.lowerBound >= 0, range.upperBound <= previous.events.count,
               let stamp = stamps[file.path], stamp == previous.stamps[file.path] {
                events.append(contentsOf: previous.events[range])
            } else {
                let before = UsageCache.stamp(for: file)
                let loaded = try parse(file)
                guard let before, before == UsageCache.stamp(for: file) else {
                    throw LoaderError.message(
                        "Sessao Codex mudou durante a leitura: \(file.lastPathComponent). Atualize novamente.")
                }
                events.append(contentsOf: loaded)
            }
            ranges[file.path] = start..<events.count
        }
        return (events, ranges)
    }

    static func events(in file: URL) throws -> [TokenEvent] {
        var events: [TokenEvent] = []
        var previous: CodexUsage?
        var currentModel = ""
        try FileWalker.forEachJSONL(in: file, skipping: isNonUsageRecord) { line in
            guard let object = JSONValue.object(try JSONSerialization.jsonObject(with: Data(line.utf8))) else { return }
            let type = JSONValue.string(object["type"])
            let payload = JSONValue.object(object["payload"]) ?? [:]
            let payloadType = JSONValue.string(payload["type"])
            if let model = extractModel(from: payload) {
                currentModel = model
            }
            if type == "turn_context" {
                return
            }
            guard type == "event_msg", payloadType == "token_count" else { return }
            let info = JSONValue.object(payload["info"]) ?? [:]
            guard let date = JSONValue.date(object["timestamp"]) else { return }
            let last = try CodexUsage.parse(JSONValue.object(info["last_token_usage"]), preserveZero: true)
            let totalUsage = try CodexUsage.parse(JSONValue.object(info["total_token_usage"]))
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
            guard let delta, delta.total > 0 else { return }
            events.append(
                TokenEvent(
                    date: date,
                    tool: .codex,
                    model: currentModel,
                    input: delta.input,
                    output: delta.output,
                    cache: delta.cached,
                    total: delta.total
                )
            )
        }
        // Sessao que registra o turn_context so depois dos primeiros
        // token_count: os eventos iniciais ficam sem modelo. O modelo da sessao
        // e o mesmo, entao o primeiro modelo lido no arquivo preenche os
        // eventos anteriores (36,5 bi de tokens apareciam fora do painel de
        // modelos por causa disso).
        if let primeiro = events.first(where: { !$0.model.isEmpty })?.model {
            for index in events.indices where events[index].model.isEmpty {
                events[index].model = primeiro
            }
        }
        return events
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

    private static func extractModel(from payload: [String: Any]) -> String? {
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

private struct CodexUsage {
    var input: Int
    var cached: Int
    var output: Int
    var total: Int

    static let zero = CodexUsage(input: 0, cached: 0, output: 0, total: 0)

    static func parse(_ object: [String: Any]?, preserveZero: Bool = false) throws -> CodexUsage? {
        guard let object else { return nil }
        for key in ["input_tokens", "cached_input_tokens", "cache_read_input_tokens", "output_tokens", "total_tokens"] {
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
