import Foundation

enum ExtraJSONLLoader {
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
            if let event = TokenExtractor.event(tool: tool, object: object, fallbackDate: fallback) {
                events.append(event)
            }
            if let messages = object["messages"] as? [Any] {
                for item in messages {
                    collectValue(item, tool: tool, fallback: fallback, into: &events)
                }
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
    static func event(tool: ToolID, object: [String: Any], fallbackDate: Date? = nil) -> TokenEvent? {
        let usage = JSONValue.object(object["usage"])
            ?? JSONValue.object(object["tokens"])
            ?? JSONValue.object(JSONValue.object(object["message"])?["usage"])
            ?? object
        let input = JSONValue.int(usage["input_tokens"])
            ?? JSONValue.int(usage["input"])
            ?? JSONValue.int(usage["prompt_tokens"])
            ?? 0
        let output = JSONValue.int(usage["output_tokens"])
            ?? JSONValue.int(usage["output"])
            ?? JSONValue.int(usage["completion_tokens"])
            ?? 0
        let cache = JSONValue.int(usage["cache_read_input_tokens"])
            ?? JSONValue.int(usage["cacheRead"])
            ?? JSONValue.int(usage["cached"])
            ?? 0
        let total = JSONValue.int(usage["total_tokens"])
            ?? JSONValue.int(usage["totalTokens"])
            ?? JSONValue.int(object["total_tokens"])
            ?? (input + output + cache)
        guard total > 0 else { return nil }
        let date = JSONValue.date(object["timestamp"])
            ?? JSONValue.date(object["time"])
            ?? JSONValue.date(JSONValue.object(object["time"])?["created"])
            ?? JSONValue.date(JSONValue.object(object["message"])?["timestamp"])
            ?? fallbackDate
        guard let date else { return nil }
        let model = JSONValue.string(object["model"])
            ?? JSONValue.string(object["modelID"])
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
}
