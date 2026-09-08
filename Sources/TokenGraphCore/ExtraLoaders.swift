import Foundation

enum ExtraJSONLLoader {
    struct LoadResult {
        var events: [TokenEvent] = []
        var undatedEventCount = 0
    }

    static func eventsFromValue(
        _ value: Any, tool: ToolID, fallback: Date? = nil, onUndated: (() -> Void)? = nil
    ) -> [TokenEvent] {
        var events: [TokenEvent] = []
        collectValue(value, tool: tool, context: (fallback, ""), onUndated: onUndated, into: &events)
        return events
    }

    static func load(_ tool: ToolID) throws -> [TokenEvent] {
        try loadWithCoverage(tool).events
    }

    static func loadWithCoverage(_ tool: ToolID, roots: [URL]? = nil) throws -> LoadResult {
        var result = LoadResult()
        var undated = 0
        for root in roots ?? tool.sessionRoots {
            if root.pathExtension == "jsonl" {
                try collect(file: root, tool: tool, into: &result.events, onUndated: { undated += 1 })
                continue
            }
            for file in try FileWalker.filesChecked(
                in: root, extensions: ["jsonl", "json"],
                excludingDirectories: UsageSources.excludedDirectories(for: tool)
            ) {
                guard UsageSources.accepts(file, tool: tool, in: root) else { continue }
                try collect(file: file, tool: tool, into: &result.events, onUndated: { undated += 1 })
            }
        }
        result.undatedEventCount = undated
        return result
    }

    static let excludedDirectories: Set<String> = [
        "node_modules", "extensions", "skills", "plugins", "installed-plugins",
        "marketplace-cache", "pkg", "hooks", "mcp-oauth-config", "tweakcc", "todos"
    ]
    private static let excludedFiles: Set<String> = [
        "argv.json", "config.json", "settings.json", "mcp-config.json", "tsconfig.json",
        "package.json", "package-lock.json", "variant.json"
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

    static func collect(
        file: URL, tool: ToolID, into events: inout [TokenEvent], onUndated: (() -> Void)? = nil
    ) throws {
        do {
            if file.pathExtension.lowercased() == "json" {
                let data = try Data(contentsOf: file)
                let parsed = try JSONSerialization.jsonObject(with: data)
                collectValue(parsed, tool: tool, context: (nil, ""), onUndated: onUndated, into: &events)
                return
            }
            try FileWalker.forEachJSONL(in: file) { line in
                let parsed = try JSONSerialization.jsonObject(with: Data(line.utf8))
                collectValue(parsed, tool: tool, context: (nil, ""), onUndated: onUndated, into: &events)
            }
        } catch {
            throw FileError(file: file, underlying: error)
        }
    }

    private static func collectValue(
        _ value: Any, tool: ToolID, context: (date: Date?, model: String),
        onUndated: (() -> Void)?, into events: inout [TokenEvent]
    ) {
        if let object = JSONValue.object(value) {
            let date = TokenExtractor.date(from: object) ?? context.date
            let model = TokenExtractor.model(from: object) ?? context.model
            let extracted = TokenExtractor.event(
                tool: tool, object: object, fallbackDate: date, fallbackModel: model,
                includeMessageUsage: false, onUndated: onUndated
            )
            if let extracted {
                events.append(extracted)
                return
            }
            for key in ["messages", "items", "entries", "turns", "history", "conversations", "chats"] {
                if let nested = object[key] {
                    collectValue(nested, tool: tool, context: (date, model), onUndated: onUndated, into: &events)
                }
            }
            if let message = object["message"] {
                collectValue(message, tool: tool, context: (date, model), onUndated: onUndated, into: &events)
            }
            return
        }
        if let array = value as? [Any] {
            for item in array {
                collectValue(item, tool: tool, context: context, onUndated: onUndated, into: &events)
            }
        }
    }
}

enum TokenExtractor {
    private static let inputKeys = [
        "input_tokens", "inputTokens", "input", "prompt_tokens", "promptTokens",
        "prompt_token_count", "promptTokenCount", "num_input_tokens"
    ]
    private static let outputKeys = [
        "output_tokens", "outputTokens", "output", "completion_tokens", "completionTokens",
        "candidates_token_count", "candidatesTokenCount", "num_output_tokens"
    ]
    private static let cacheKeys = [
        "cached", "cached_tokens", "cachedTokens", "cache_tokens", "cachedContentTokenCount",
        "cached_content_token_count"
    ]
    private static let totalKeys = [
        "total_tokens", "totalTokens", "totalTokenCount", "total_token_count", "total", "token_count"
    ]
    private static let labelledTotalKeys = totalKeys.filter { $0 != "total" }
    private static let rawTokenKeys = inputKeys + outputKeys + labelledTotalKeys + [
        "cache_read_input_tokens", "cache_creation_input_tokens", "cacheRead", "cacheWrite"
    ]
    private static let dateKeys = [
        "timestamp", "time", "created_at", "createdAt", "updated_at", "started_at",
        "startedAt", "date", "datetime"
    ]

    static func event(
        tool: ToolID, object: [String: Any], fallbackDate: Date? = nil, fallbackModel: String = "",
        includeMessageUsage: Bool = true, onUndated: (() -> Void)? = nil
    ) -> TokenEvent? {
        let nestedUsage = usageObject(from: object, includeMessageUsage: includeMessageUsage)
        let usage = nestedUsage ?? object
        // Um total administrativo isolado nao identifica consumo de tokens.
        guard nestedUsage != nil
            || JSONValue.firstInt(object, keys: rawTokenKeys) != nil
        else { return nil }
        var input = JSONValue.firstInt(usage, keys: inputKeys) ?? 0
        var output = JSONValue.firstInt(usage, keys: outputKeys) ?? 0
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
            ?? JSONValue.firstInt(object, keys: labelledTotalKeys) {
            total = explicit
        } else {
            let sum = input.addingReportingOverflow(output)
            guard !sum.overflow else { return nil }
            total = sum.partialValue
        }
        output = classifiedOutput(output, input: input, total: total, usage: usage)
        guard total > 0 else { return nil }
        guard let date = date(from: object) ?? JSONValue.date(fallbackDate) else {
            onUndated?()
            return nil
        }
        let model = model(from: object) ?? fallbackModel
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

    private static func classifiedOutput(_ output: Int, input: Int, total: Int, usage: [String: Any]) -> Int {
        var output = output
        // Qwen tambem usa nomes Google para respostas OpenAI, cujo OUT ja
        // inclui raciocinio. So classificar pensamentos separados quando o
        // TOTAL informado confirma essa decomposicao, sem estimar consumo.
        if JSONValue.firstInt(usage, keys: ["candidatesTokenCount", "candidates_token_count"]) != nil,
           let thoughts = JSONValue.firstInt(usage, keys: ["thoughtsTokenCount", "thoughts_token_count"]),
           thoughts > 0 {
            let combined = output.addingReportingOverflow(thoughts)
            let expected = input.addingReportingOverflow(combined.partialValue)
            if !combined.overflow, !expected.overflow, total == expected.partialValue {
                output = combined.partialValue
            }
        }
        return output
    }

    static func date(from object: [String: Any]) -> Date? {
        for container in [object, JSONValue.object(object["message"]) ?? [:]] {
            for key in dateKeys {
                if let date = JSONValue.date(container[key]) { return date }
            }
        }
        return JSONValue.date(JSONValue.object(object["time"])?["created"])
    }

    static func model(from object: [String: Any]) -> String? {
        JSONValue.string(object["model"])
            ?? JSONValue.string(object["modelID"])
            ?? JSONValue.string(object["model_id"])
            ?? JSONValue.string(JSONValue.object(object["message"])?["model"])
    }

    private static func usageObject(from object: [String: Any], includeMessageUsage: Bool) -> [String: Any]? {
        JSONValue.object(object["usage"])
            ?? JSONValue.object(object["tokens"])
            ?? JSONValue.object(object["token_usage"])
            ?? JSONValue.object(object["tokenUsage"])
            ?? JSONValue.object(object["usage_metadata"])
            ?? JSONValue.object(object["usageMetadata"])
            ?? (includeMessageUsage ? JSONValue.object(JSONValue.object(object["message"])?["usage"]) : nil)
            ?? JSONValue.object(JSONValue.object(object["response"])?["usage"])
            ?? JSONValue.object(JSONValue.object(object["info"])?["tokens"])
    }
}
