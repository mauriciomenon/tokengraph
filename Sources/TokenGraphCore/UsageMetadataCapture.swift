import Foundation

enum UsageMetadataCapture {
    static func preservingMetadata(_ old: UsageMetadata?, current: UsageMetadata?) throws -> UsageMetadata? {
        guard let old, let current else { return current ?? old }
        let encoder = JSONEncoder()
        var merged = try JSONSerialization.jsonObject(with: encoder.encode(old)) as? [String: Any] ?? [:]
        let newer = try JSONSerialization.jsonObject(with: encoder.encode(current)) as? [String: Any] ?? [:]
        merged.merge(newer) { _, new in new }
        if old.rawUsageJSON != current.rawUsageJSON,
           let olderRaw = old.rawUsageJSON.flatMap({ JSONValue.parse(Data($0.utf8)) }).flatMap(JSONValue.object),
           let newerRaw = current.rawUsageJSON.flatMap({ JSONValue.parse(Data($0.utf8)) }).flatMap(JSONValue.object) {
            let raw = mergingRaw(olderRaw, newerRaw)
            merged["rawUsageJSON"] = String(
                data: try JSONSerialization.data(withJSONObject: raw, options: [.sortedKeys]), encoding: .utf8)
        }
        return try JSONDecoder().decode(UsageMetadata.self, from: JSONSerialization.data(withJSONObject: merged))
    }

    private static func mergingRaw(_ old: [String: Any], _ current: [String: Any]) -> [String: Any] {
        old.merging(current) { previous, newer in
            if let left = previous as? [String: Any], let right = newer as? [String: Any] {
                return mergingRaw(left, right)
            }
            return newer
        }
    }

    // IDs comprovados permitem unir o espelho historico aos detalhes atuais.
    static func reconciliationEvents(current: [TokenEvent], historical: [TokenEvent]) -> [TokenEvent] {
        let currentIDs = Set(current.compactMap(\.sourceEventID))
        var seen = currentIDs
        return current
            + historical.filter { event in
                guard let id = event.sourceEventID, event.metadata?.sessionID != nil else { return false }
                return seen.insert(id).inserted
            }
    }

    static func capture(
        usage: [String: Any], record: [String: Any] = [:], model: String = "",
        origin: String = "reported", source: URL? = nil, precision: String = "event"
    ) throws -> UsageMetadata {
        var result = try tokenMetadata(usage)
        captureLabels(&result, record: record, model: model, origin: origin)
        result.sourcePath = source?.path
        result.timePrecision = precision
        try captureBilling(&result, usage: usage, record: record)
        result.rawUsageJSON = try rawUsage(usage, record: record)
        return result
    }

    private static func tokenMetadata(_ usage: [String: Any]) throws -> UsageMetadata {
        var result = UsageMetadata()
        func count(_ keys: [String]) throws -> Int? {
            for key in keys where usage[key] != nil && !(usage[key] is NSNull) {
                return try DatabaseUsage.count(usage[key])
            }
            return nil
        }
        let cache = JSONValue.object(usage["cache"]) ?? [:]
        let output =
            JSONValue.object(usage["output_tokens_details"])
            ?? JSONValue.object(usage["completion_tokens_details"]) ?? [:]
        let input =
            JSONValue.object(usage["input_tokens_details"])
            ?? JSONValue.object(usage["prompt_tokens_details"]) ?? [:]
        result.reasoningTokens =
            try count([
                "reasoning_tokens", "reasoningTokens", "reasoningOutputTokens", "reasoning_output_tokens",
                "reasoning", "thoughts", "thoughtsTokens", "thoughtsTokenCount", "thoughts_token_count"
            ]) ?? output["reasoning_tokens"].map { try DatabaseUsage.count($0) }
        result.cacheReadTokens =
            try count([
                "cache_read_input_tokens", "cache_read_tokens", "cacheRead", "cacheReadTokens", "cacheReadInputTokens",
                "cachedInputTokens", "cached_input_tokens", "cachedReadTokens", "cached", "cachedTokens",
                "cachedContentTokenCount"
            ]) ?? cache["read"].map { try DatabaseUsage.count($0) }
            ?? input["cached_tokens"].map { try DatabaseUsage.count($0) }
        result.cacheWriteTokens =
            try count([
                "cache_creation_input_tokens", "cache_creation_tokens", "cache_write_input_tokens",
                "cache_write_tokens", "cacheWrite",
                "cacheWriteTokens", "cacheCreationTokens", "cacheCreationInputTokens"
            ]) ?? cache["write"].map { try DatabaseUsage.count($0) }
            ?? input["cache_write_tokens"].map { try DatabaseUsage.count($0) }
        return result
    }

    private static func captureLabels(
        _ result: inout UsageMetadata, record: [String: Any], model: String, origin: String
    ) {
        result.requestedModel = JSONValue.firstString(
            record, keys: ["requestedModel", "requested_model", "model_requested"])
        result.effectiveModel = JSONValue.firstString(
            record, keys: ["servedModel", "effectiveModel", "effective_model", "model_effective", "resolvedModel"])
        if origin == "reported", !model.isEmpty, result.effectiveModel == nil { result.effectiveModel = model }
        if origin == "selected", !model.isEmpty, result.requestedModel == nil { result.requestedModel = model }
        result.modelOrigin = result.effectiveModel != nil ? "reported" : (model.isEmpty ? nil : origin)
        result.sessionID = JSONValue.firstString(record, keys: ["session_id", "sessionId", "sessionID"])
        result.threadID = JSONValue.firstString(
            record, keys: ["thread_id", "threadId", "threadID", "conversationId", "conversation_id"])
        result.turnID = JSONValue.firstString(record, keys: ["turn_id", "turnId", "turnID", "prompt_id"])
        result.requestID = JSONValue.firstString(record, keys: ["request_id", "requestId", "requestID", "response_id"])
    }

    private static func captureBilling(
        _ result: inout UsageMetadata, usage: [String: Any], record: [String: Any]
    ) throws {
        if let value = record["durationMilliseconds"] ?? record["durationMs"] ?? record["duration_ms"] ?? usage[
            "durationMilliseconds"] ?? usage["duration_ms"] {
            let duration: Double?
            if let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() {
                duration = number.doubleValue
            } else if let text = value as? String {
                duration = Double(text)
            } else {
                duration = nil
            }
            guard let duration, duration.isFinite, duration >= 0 else {
                throw LoaderError.message("Duracao de consumo invalida.")
            }
            result.durationMilliseconds = duration
        }
        if result.durationMilliseconds == nil,
            let start = JSONValue.date(record["started_at"]) ?? DatabaseUsage.date(record["started_at"] as? String),
            let end = JSONValue.date(record["completed_at"]) ?? DatabaseUsage.date(record["completed_at"] as? String),
            end >= start {
            result.durationMilliseconds = end.timeIntervalSince(start) * 1000
        }
        let cost = record["cost"] ?? usage["cost"] ?? usage["total_cost"]
        result.cost = JSONValue.string(cost) ?? (cost as? NSNumber)?.stringValue
        result.currency =
            JSONValue.firstString(record, keys: ["currency", "cost_currency"])
            ?? JSONValue.firstString(usage, keys: ["currency", "cost_currency"])
        if result.cost == nil, let nanoAIU = usage["total_nano_aiu"] {
            result.cost = JSONValue.string(nanoAIU) ?? (nanoAIU as? NSNumber)?.stringValue
            result.currency = "nano-AIU"
        }
    }

    private static func rawUsage(_ usage: [String: Any], record: [String: Any]) throws -> String {
        // Somente o objeto de uso: textos, mensagens e credenciais nao entram no espelho.
        func sanitize(_ value: Any) -> Any {
            if let object = value as? [String: Any] {
                return object.filter {
                    !["content", "text", "prompt", "messages", "api_key", "token", "authorization"].contains(
                        $0.key.lowercased())
                }
                .mapValues(sanitize)
            }
            if let values = value as? [Any] { return values.map(sanitize) }
            return value
        }
        var captured = usage
        let contextKeys: Set<String> = [
            "requestedEffort", "effectiveEffort", "reasoningEffort", "effort", "requestedModel", "requested_model",
            "model_requested", "resolvedModel", "servedModel", "wireModel", "durationMs", "firstOutputMs", "status",
            "usageStatus", "request_multiplier", "requestedServiceTier", "responseServiceTier", "assistant_message_id",
            "assistantMessageId", "message_id", "created_at", "response_created_at", "started_generation_at"
        ]
        let context = record.filter { contextKeys.contains($0.key) }
        if !context.isEmpty { captured["recordMetadata"] = context }
        let sanitized = sanitize(captured)
        let raw = try JSONSerialization.data(withJSONObject: sanitized, options: [.sortedKeys])
        guard raw.count <= 64 * 1024 else {
            throw LoaderError.message("Metadados de consumo excedem o limite de 64 KiB.")
        }
        return String(data: raw, encoding: .utf8)!
    }
}
