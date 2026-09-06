import Foundation

enum ExtraJSONLLoader {
    static func eventsFromValue(_ value: Any, tool: ToolID, fallback: Date = Date()) -> [TokenEvent] {
        var events: [TokenEvent] = []
        collectValue(value, tool: tool, fallback: fallback, into: &events)
        return events
    }

    static func load(_ tool: ToolID) throws -> [TokenEvent] {
        var events: [TokenEvent] = []
        for root in tool.sessionRoots where FileManager.default.fileExists(atPath: root.path) {
            if root.pathExtension == "jsonl" {
                collect(file: root, tool: tool, into: &events)
                continue
            }
            for file in FileWalker.files(in: root, extensions: ["jsonl", "json"]) {
                if file.path.contains("/node_modules/") || file.path.contains("/extensions/") {
                    continue
                }
                collect(file: file, tool: tool, into: &events)
            }
        }
        return events
    }

    private static func collect(file: URL, tool: ToolID, into events: inout [TokenEvent]) {
        if file.pathExtension == "json" {
            if let data = try? Data(contentsOf: file), let parsed = JSONValue.parse(data) {
                collectValue(parsed, tool: tool, fallback: fileStampDate(file), into: &events)
            }
            return
        }
        FileWalker.forEachJSONL(in: file) { line in
            guard let parsed = JSONValue.parse(Data(line.utf8)) else { return }
            collectValue(parsed, tool: tool, fallback: fileStampDate(file), into: &events)
        }
    }

    private static func collectValue(_ value: Any, tool: ToolID, fallback: Date?, into events: inout [TokenEvent]) {
        if let object = JSONValue.object(value) {
            let extracted = TokenExtractor.event(tool: tool, object: object, fallbackDate: fallback)
            if let extracted {
                events.append(extracted)
                return
            }
            for key in ["messages", "items", "entries", "turns", "history", "conversations", "chats"] {
                if let nested = object[key] as? [Any] {
                    for item in nested.prefix(4000) {
                        collectValue(item, tool: tool, fallback: fallback, into: &events)
                    }
                }
            }
            if let message = object["message"] {
                collectValue(message, tool: tool, fallback: fallback, into: &events)
            }
            return
        }
        if let array = value as? [Any] {
            for item in array.prefix(4000) {
                if let object = JSONValue.object(item),
                   let event = TokenExtractor.event(tool: tool, object: object, fallbackDate: fallback) {
                    events.append(event)
                }
            }
        }
    }

    private static func fileStampDate(_ url: URL) -> Date? {
        (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate)
    }
}

enum TokenExtractor {
    private static let inputKeys = [
        "input_tokens", "inputTokens", "input", "prompt_tokens", "promptTokens",
        "prompt_token_count", "promptTokenCount", "num_input_tokens",
    ]
    private static let outputKeys = [
        "output_tokens", "outputTokens", "output", "completion_tokens", "completionTokens",
        "candidates_token_count", "candidatesTokenCount", "num_output_tokens",
    ]
    private static let cacheKeys = [
        "cache_read_input_tokens", "cacheRead", "cached", "cached_tokens", "cache_tokens",
    ]
    private static let totalKeys = [
        "total_tokens", "totalTokens", "total", "token_count",
    ]
    private static let dateKeys = [
        "timestamp", "time", "created_at", "createdAt", "updated_at", "started_at",
        "startedAt", "date", "datetime",
    ]

    static func event(tool: ToolID, object: [String: Any], fallbackDate: Date? = nil) -> TokenEvent? {
        let usage = usageObject(from: object)
        let input = JSONValue.firstInt(usage, keys: inputKeys) ?? 0
        let output = JSONValue.firstInt(usage, keys: outputKeys) ?? 0
        let cache = JSONValue.firstInt(usage, keys: cacheKeys) ?? 0
        let total = JSONValue.firstInt(usage, keys: totalKeys)
            ?? JSONValue.firstInt(object, keys: totalKeys)
            ?? (input + output + cache)
        guard total > 0 else { return nil }
        let date = JSONValue.firstDate(object, keys: dateKeys)
            ?? JSONValue.firstDate(JSONValue.object(object["message"]) ?? [:], keys: dateKeys)
            ?? JSONValue.date(JSONValue.object(object["time"])?["created"])
            ?? fallbackDate
        guard let date else { return nil }
        let model = JSONValue.string(object["model"])
            ?? JSONValue.string(object["modelID"])
            ?? JSONValue.string(object["model_id"])
            ?? JSONValue.string(JSONValue.object(object["message"])?["model"])
            ?? ""
        return TokenEvent(
            date: date,
            tool: tool,
            model: model,
            input: input,
            output: output,
            cache: cache,
            total: total
        )
    }

    private static func usageObject(from object: [String: Any]) -> [String: Any] {
        JSONValue.object(object["usage"])
            ?? JSONValue.object(object["tokens"])
            ?? JSONValue.object(object["token_usage"])
            ?? JSONValue.object(object["tokenUsage"])
            ?? JSONValue.object(object["usage_metadata"])
            ?? JSONValue.object(object["usageMetadata"])
            ?? JSONValue.object(JSONValue.object(object["message"])?["usage"])
            ?? JSONValue.object(JSONValue.object(object["response"])?["usage"])
            ?? JSONValue.object(JSONValue.object(object["info"])?["tokens"])
            ?? object
    }
}
