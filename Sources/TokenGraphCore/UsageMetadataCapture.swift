import Foundation
import os

enum UsageMetadataCapture {
    static let rawUsageLimit = 64 * 1024
    private static let timestampKeys: Set<String> = [
        "timestamp", "created_at", "createdAt", "updated_at", "started_at", "completed_at",
        "response_created_at", "started_generation_at", "time", "ended_at", "first_seen", "last_seen",
        "startedAt", "date", "Date", "datetime", "time_updated", "request_header_time", "request_context_time"
    ]
    static func preservingMetadata(_ old: UsageMetadata?, current: UsageMetadata?) throws -> UsageMetadata? {
        guard let old, let current else { return current ?? old }
        return try autoreleasepool {
            let encoder = JSONEncoder()
            var merged = try JSONSerialization.jsonObject(with: encoder.encode(old)) as? [String: Any] ?? [:]
            let newer = try JSONSerialization.jsonObject(with: encoder.encode(current)) as? [String: Any] ?? [:]
            merged.merge(newer) { _, new in new }
            merged["requestedModel"] = preservedRequestedModel(old, current: current)
            if old.rawUsageJSON != current.rawUsageJSON,
               let olderRaw = old.rawUsageJSON.flatMap({ JSONValue.parse(Data($0.utf8)) })
                .flatMap(JSONValue.object),
               let newerRaw = current.rawUsageJSON.flatMap({ JSONValue.parse(Data($0.utf8)) })
                .flatMap(JSONValue.object) {
                // A mescla passa pela mesma limpeza da captura: credencial de um bruto antigo nao sobrevive.
                let raw = sanitized(mergingRaw(olderRaw, newerRaw))
                merged["rawUsageJSON"] = String(
                    data: try JSONSerialization.data(withJSONObject: raw, options: [.sortedKeys]), encoding: .utf8)
                // O registro original nao e o JSON mesclado: sem a chave explicita, `UsageMetadata` leria o bruto.
                merged["sourceUsageJSON"] = current.sourceUsageJSON ?? current.rawUsageJSON
            }
            return try JSONDecoder().decode(UsageMetadata.self, from: JSONSerialization.data(withJSONObject: merged))
        }
    }

    static func preservedRequestedModel(_ old: UsageMetadata, current: UsageMetadata) -> String? {
        if let requested = current.requestedModel { return requested }
        guard let requested = old.requestedModel, old.sessionModel == nil,
              current.sessionModel == requested, old.modelOrigin != "selected" else {
            return old.requestedModel
        }
        var sessionFallback = false
        var originalRequested: String?
        for raw in [old.sourceUsageJSON, old.rawUsageJSON].compactMap({ $0 }) {
            guard let object = JSONValue.parse(Data(raw.utf8)).flatMap(JSONValue.object) else {
                return requested
            }
            let context = JSONValue.object(object["recordMetadata"]) ?? [:]
            if originalRequested == nil {
                originalRequested = [object, context].compactMap {
                    JSONValue.firstString($0, keys: ["requestedModel", "requested_model", "model_requested"])
                }.first
            }
            sessionFallback = sessionFallback || JSONValue.string(context["session_model"]) == requested
            if sessionFallback, let originalRequested { return originalRequested }
        }
        // Sem prova de rotulo da sessao, conservar o campo historico.
        return sessionFallback ? nil : requested
    }

    static func mergingRaw(_ old: [String: Any], _ current: [String: Any]) -> [String: Any] {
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
        origin: String = "reported", source: URL? = nil, precision: String = "event", dateField: String? = nil
    ) throws -> UsageMetadata {
        return try autoreleasepool {
            var result = try tokenMetadata(usage)
            captureLabels(&result, record: record, model: model, origin: origin)
            result.sourcePath = source?.path
            result.timePrecision = precision
            result.eventDateField = dateField
            var timestamps = record.filter { timestampKeys.contains($0.key) }
            if let message = JSONValue.object(record["message"]) {
                let nested = message.filter { timestampKeys.contains($0.key) }
                if !nested.isEmpty { timestamps["message"] = nested }
            }
            if !timestamps.isEmpty {
                let capturedDates = sanitized(timestamps)
                guard JSONSerialization.isValidJSONObject(capturedDates) else {
                    throw LoaderError.message("Horarios da fonte contem tipo nao representavel em JSON.")
                }
                result.sourceTimestampsJSON = String(
                    data: try JSONSerialization.data(withJSONObject: capturedDates, options: [.sortedKeys]),
                    encoding: .utf8)
            }
            try captureBilling(&result, usage: usage, record: record)
            result.rawUsageJSON = try rawUsage(usage, record: record)
            result.sourceUsageJSON = result.rawUsageJSON
            return result
        }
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
                "cached_tokens",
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
            record, keys: ["responseModel", "servedModel", "effectiveModel", "effective_model",
                           "model_effective", "resolvedModel"])
        if origin == "reported", !model.isEmpty, result.effectiveModel == nil { result.effectiveModel = model }
        if origin == "selected", !model.isEmpty, result.requestedModel == nil { result.requestedModel = model }
        result.modelOrigin = result.effectiveModel != nil ? "reported" : (model.isEmpty ? nil : origin)
        result.sessionID = JSONValue.firstString(record, keys: ["session_id", "sessionId", "sessionID"])
        result.threadID = JSONValue.firstString(
            record, keys: ["thread_id", "threadId", "threadID", "conversationId", "conversation_id"])
        result.turnID = JSONValue.firstString(record, keys: ["turn_id", "turnId", "turnID", "prompt_id"])
        result.requestID = JSONValue.firstString(record, keys: ["request_id", "requestId", "requestID", "response_id"])
        result.reasoningEffort = JSONValue.firstString(
            record, keys: ["effectiveEffort", "reasoningEffort", "reasoning_effort", "effort",
                          "requestedEffort", "perTurnEffort", "variant", "thinkingLevel"])
    }

    private static func captureBilling(
        _ result: inout UsageMetadata, usage: [String: Any], record: [String: Any]
    ) throws {
        if let value = record["durationMilliseconds"] ?? record["durationMs"] ?? record["duration_ms"] ?? usage[
            "durationMilliseconds"] ?? usage["duration_ms"] ?? usage["total_time_ms"] ?? record["apiDurationMs"] {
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
        let genericCost = record["cost"] ?? usage["cost"] ?? usage["total_cost"]
        let cost = genericCost ?? usage["actual_cost_usd"]
        if genericCost == nil, usage["actual_cost_usd"] != nil { result.currency = "USD" }
        result.cost = JSONValue.string(cost) ?? (cost as? NSNumber)?.stringValue
        result.currency =
            JSONValue.firstString(record, keys: ["currency", "cost_currency"])
            ?? JSONValue.firstString(usage, keys: ["currency", "cost_currency"]) ?? result.currency
        if result.cost == nil, let nanoAIU = usage["total_nano_aiu"] {
            result.cost = JSONValue.string(nanoAIU) ?? (nanoAIU as? NSNumber)?.stringValue
            result.currency = "nano-AIU"
        }
    }

    private static let sensitiveKeys: Set<String> = [
        "content", "text", "prompt", "messages", "apikey", "token", "authorization", "accesstoken",
        "refreshtoken", "password", "passwd", "secret", "secrets", "credentials", "cookie", "cookies",
        "customername", "email", "phone"
    ]

    /// Os nomes de campo se repetem em todos os registros (`input_tokens`, `cache_read_input_tokens`...):
    /// normalizar letra a letra cada um deles a cada registro era o maior custo da captura.
    private static let sensitiveKeyVerdicts = OSAllocatedUnfairLock(initialState: [String: Bool]())

    private static func isSensitiveKey(_ key: String) -> Bool {
        if let known = sensitiveKeyVerdicts.withLock({ $0[key] }) { return known }
        let normalized = key.lowercased().filter { $0.isLetter || $0.isNumber }
        let verdict = sensitiveKeys.contains(normalized) || UsageMetadataRedaction.isCredentialName(normalized)
        sensitiveKeyVerdicts.withLock { verdicts in
            // Chaves vem de arquivos de terceiros: o cache nao pode crescer sem limite.
            if verdicts.count < 4096 { verdicts[key] = verdict }
        }
        return verdict
    }

    private static func sanitized(_ value: Any) -> Any {
        if let date = value as? Date {
            let timestamp = date.timeIntervalSince1970
            return timestamp.isFinite ? timestamp : String(timestamp)
        }
        if let object = value as? [String: Any] {
            return object.filter { !isSensitiveKey($0.key) }.mapValues(sanitized)
        }
        if let values = value as? [Any] { return values.map(sanitized) }
        // Texto livre (URL do repositorio, erro do provedor) pode carregar credencial: so ela sai.
        if let text = value as? String { return UsageMetadataRedaction.redact(text) }
        return value
    }

    private static func rawUsage(_ usage: [String: Any], record: [String: Any]) throws -> String {
        // Somente uso e contexto tecnico aprovado, sem textos ou credenciais.
        var captured = usage
        var context = record.filter { contextKeys.contains($0.key) }
        // Envelope com `message` (OMP, MiniMax e afins): os campos tecnicos da
        // mensagem entram pela mesma lista; o do envelope vale se repetir.
        if let message = JSONValue.object(record["message"]) {
            for (key, value) in message where contextKeys.contains(key) && context[key] == nil {
                context[key] = value
            }
        }
        if !context.isEmpty { captured["recordMetadata"] = context }
        return try encodedWithinLimit(captured, context: context)
    }

    /// Uso cabe no limite; se o contexto passar, os campos de contexto maiores
    /// saem primeiro e o registro fica marcado, em vez de a leitura da
    /// ferramenta inteira falhar por um registro.
    private static func encodedWithinLimit(_ captured: [String: Any], context: [String: Any]) throws -> String {
        var captured = captured
        var context = context
        func encode() throws -> Data {
            let value = sanitized(captured)
            guard JSONSerialization.isValidJSONObject(value) else {
                throw LoaderError.message("Objeto de uso contem tipo nao representavel em JSON.")
            }
            return try JSONSerialization.data(withJSONObject: value, options: [.sortedKeys])
        }
        var raw = try encode()
        guard raw.count > rawUsageLimit else { return String(data: raw, encoding: .utf8)! }
        let sizes = context.mapValues { value -> Int in
            let wrapped = sanitized([value])
            guard JSONSerialization.isValidJSONObject(wrapped),
                  let data = try? JSONSerialization.data(withJSONObject: wrapped) else { return Int.max }
            return data.count
        }
        let bySize = context.keys.sorted { (sizes[$0] ?? 0) > (sizes[$1] ?? 0) }
        for key in bySize where raw.count > rawUsageLimit {
            context[key] = nil
            captured["recordMetadata"] = context
            captured["recordMetadataTruncated"] = true
            raw = try encode()
        }
        guard raw.count <= rawUsageLimit else {
            throw LoaderError.message("Metadados de consumo excedem o limite de 64 KiB.")
        }
        return String(data: raw, encoding: .utf8)!
    }
}
