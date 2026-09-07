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
                try collect(file: root, tool: tool, into: &events)
                continue
            }
            for file in FileWalker.files(in: root, extensions: ["jsonl", "json"]) {
                guard isUsageFile(file, in: root) else { continue }
                try collect(file: file, tool: tool, into: &events)
            }
        }
        return events
    }

    private static let excludedDirectories: Set<String> = [
        "node_modules", "extensions", "skills", "plugins", "installed-plugins",
        "marketplace-cache", "pkg", "hooks", "mcp-oauth-config", "tweakcc", "todos",
    ]
    private static let excludedFiles: Set<String> = [
        "argv.json", "config.json", "settings.json", "mcp-config.json", "tsconfig.json",
        "package.json", "package-lock.json", "variant.json",
    ]

    // Configuracoes e codigo de plugins nao sao fontes de consumo.
    static func isUsageFile(_ file: URL, in root: URL) -> Bool {
        let components = file.pathComponents.dropFirst(root.pathComponents.count)
        return !components.dropLast().contains(where: excludedDirectories.contains)
            && !excludedFiles.contains(file.lastPathComponent)
    }

    struct FileError: LocalizedError {
        let file: URL
        let underlying: any Error

        var errorDescription: String? {
            if let lineError = underlying as? FileWalker.JSONLError {
                return lineError.localizedDescription
            }
            let error = underlying as NSError
            // Dominio e codigo preservam o diagnostico sem expor conteudo do JSON.
            return "Falha ao carregar \(file.path): \(error.domain), codigo \(error.code)."
        }
    }

    static func collect(file: URL, tool: ToolID, into events: inout [TokenEvent]) throws {
        do {
            let fallback = try file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
            if file.pathExtension.lowercased() == "json" {
                let data = try Data(contentsOf: file)
                let parsed = try JSONSerialization.jsonObject(with: data)
                collectValue(parsed, tool: tool, fallback: fallback, into: &events)
                return
            }
            try FileWalker.forEachJSONL(in: file) { line in
                let parsed = try JSONSerialization.jsonObject(with: Data(line.utf8))
                collectValue(parsed, tool: tool, fallback: fallback, into: &events)
            }
        } catch {
            throw FileError(file: file, underlying: error)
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
                if let nested = object[key] {
                    collectValue(nested, tool: tool, fallback: fallback, into: &events)
                }
            }
            if let message = object["message"] {
                collectValue(message, tool: tool, fallback: fallback, into: &events)
            }
            return
        }
        if let array = value as? [Any] {
            for item in array {
                collectValue(item, tool: tool, fallback: fallback, into: &events)
            }
        }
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
        "cached", "cached_tokens", "cache_tokens", "cachedContentTokenCount", "cached_content_token_count",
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
        var input = JSONValue.firstInt(usage, keys: inputKeys) ?? 0
        let output = JSONValue.firstInt(usage, keys: outputKeys) ?? 0
        let cacheRead = JSONValue.firstInt(usage, keys: ["cache_read_input_tokens", "cacheRead"])
        let cacheWrite = JSONValue.firstInt(usage, keys: ["cache_creation_input_tokens", "cacheWrite"])
        let cache: Int
        if cacheRead != nil || cacheWrite != nil {
            // OMP/Pi e Claude informam cache separado do input sem cache.
            let cached = (cacheRead ?? 0).addingReportingOverflow(cacheWrite ?? 0)
            let combined = input.addingReportingOverflow(cached.partialValue)
            guard !cached.overflow, !combined.overflow else { return nil }
            cache = cached.partialValue
            input = combined.partialValue
        } else {
            // OpenAI/Gemini ja incluem o cache em input/prompt tokens.
            let details = JSONValue.object(usage["input_tokens_details"])
                ?? JSONValue.object(usage["prompt_tokens_details"]) ?? [:]
            cache = JSONValue.firstInt(usage, keys: cacheKeys)
                ?? JSONValue.int(details["cached_tokens"]) ?? 0
        }
        let total: Int
        if let explicit = JSONValue.firstInt(usage, keys: totalKeys)
            ?? JSONValue.firstInt(object, keys: totalKeys) {
            total = explicit
        } else {
            let sum = input.addingReportingOverflow(output)
            guard !sum.overflow else { return nil }
            total = sum.partialValue
        }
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
