import Foundation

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
    private static let rawTokenKeys =
        inputKeys + outputKeys + labelledTotalKeys + [
            "cache_read_input_tokens", "cache_creation_input_tokens", "cacheRead", "cacheWrite"
        ]
    private static let inlineUsageKeys = Set(rawTokenKeys + cacheKeys + totalKeys + [
        "cache_read_tokens", "cache_creation_tokens", "input_tokens_details", "prompt_tokens_details",
        "output_tokens_details", "completion_tokens_details", "cache", "cost", "currency", "duration_ms",
        "reasoning_tokens", "reasoningTokens", "reasoningOutputTokens", "reasoning_output_tokens",
        "reasoning", "thoughts", "thoughtsTokens", "thoughtsTokenCount", "thoughts_token_count"
    ])
    private static let dateKeys = [
        "timestamp", "time", "created_at", "createdAt", "updated_at", "started_at",
        "startedAt", "date", "datetime"
    ]

    static func event(
        tool: ToolID, object: [String: Any], fallbackDate: Date? = nil, fallbackModel: String = "",
        fallbackProvider: String? = nil, fallbackModelFallback: Bool? = nil, fallbackQualified: String = "",
        fallbackModelOrigin: String = "declared",
        includeMessageUsage: Bool = true, onUndated: (() -> Void)? = nil
    ) -> TokenEvent? {
        do {
            return try checkedEvent(
                tool: tool, object: object, fallbackDate: fallbackDate, fallbackModel: fallbackModel,
                fallbackProvider: fallbackProvider, fallbackModelFallback: fallbackModelFallback,
                fallbackQualified: fallbackQualified, fallbackModelOrigin: fallbackModelOrigin,
                includeMessageUsage: includeMessageUsage, onUndated: onUndated)
        } catch {
            AppLog.loader.error("Consumo invalido: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    static func checkedEvent(
        tool: ToolID, object: [String: Any], fallbackDate: Date? = nil, fallbackModel: String = "",
        fallbackProvider: String? = nil, fallbackModelFallback: Bool? = nil, fallbackQualified: String = "",
        fallbackModelOrigin: String = "declared",
        includeMessageUsage: Bool = true, onUndated: (() -> Void)? = nil
    ) throws -> TokenEvent? {
        let nestedUsage = usageObject(from: object, includeMessageUsage: includeMessageUsage)
        let usage = nestedUsage ?? object
        // Um total administrativo isolado nao identifica consumo de tokens.
        let explicitKeys = rawTokenKeys.filter { $0 != "input" && $0 != "output" }
        let numericIO = [object["input"], object["output"]].contains { value in
            value is NSNumber || (value as? String).flatMap(Double.init) != nil
        }
        guard nestedUsage != nil || numericIO || explicitKeys.contains(where: { object[$0] != nil })
        else { return nil }
        let counts = try counters(usage: usage, record: object, tool: tool)
        let input = counts.input
        let output = counts.output
        let cache = counts.cache
        let total = counts.total
        guard total > 0 else { return nil }
        let ownDate = dateEvidence(from: object)
        guard let date = ownDate?.date ?? JSONValue.date(fallbackDate) else {
            onUndated?()
            throw LoaderError.message("Consumo de tokens sem data valida.")
        }
        let ownModel = model(from: object) ?? ""
        // O rotulo continua sendo o nome do proprio consumo: guardar a rota e o
        // id completo da selecao nao pode renomear o modelo na tela, senao o
        // mesmo modelo vira duas linhas conforme a sessao tenha ou nao a troca.
        let model = ownModel.isEmpty ? fallbackModel : ownModel
        // Rota, id completo e marca de desvio da sessao valem quando o consumo
        // nao declara modelo proprio ou quando declara o MESMO modelo, apenas
        // menos qualificado. Modelo diferente nao empresta nada.
        let contextApplies =
            fallbackModel.isEmpty || ownModel.isEmpty || sameModel(ownModel, session: fallbackModel)
        let qualified =
            contextApplies && !fallbackQualified.isEmpty && fallbackQualified != model
            ? fallbackQualified : nil
        let role = JSONValue.string(object["role"]) ?? JSONValue.string(JSONValue.object(object["message"])?["role"])
        let responseType = JSONValue.string(object["type"]) ?? ""
        let reported =
            role == "assistant"
            || ["model_complete", "response", "response.completed", "assistant/message"].contains(responseType)
            || JSONValue.object(object["response"]) != nil
        let origin = ownModel.isEmpty ? fallbackModelOrigin : (reported ? "reported" : "declared")
        return TokenEvent(
            date: date, tool: tool, model: model,
            input: input,
            output: output,
            cache: cache,
            total: total,
            provider: provider(from: object) ?? (contextApplies ? fallbackProvider : nil),
            qualifiedModel: qualified,
            modelFallback: modelFallback(from: object) ?? (contextApplies ? fallbackModelFallback : nil),
            sourceEventID: JSONValue.firstString(
                object, keys: ["response_id", "requestId", "request_id", "id", "uuid"]),
            metadata: try UsageMetadataCapture.capture(
                usage: nestedUsage ?? usage.filter { inlineUsageKeys.contains($0.key) },
                record: object, model: model, origin: origin, precision: ownDate == nil ? "container" : "event",
                dateField: ownDate?.field)
        )
    }

    private struct Counts {
        let input: Int
        let output: Int
        let cache: Int
        let total: Int
    }

    private static func counters(usage: [String: Any], record: [String: Any], tool: ToolID) throws -> Counts {
        func counter(_ keys: [String], in values: [String: Any]) throws -> Int? {
            for key in keys where values[key] != nil && !(values[key] is NSNull) {
                return try DatabaseUsage.count(values[key])
            }
            return nil
        }
        var input = try counter(inputKeys, in: usage) ?? 0
        var output = try counter(outputKeys, in: usage) ?? 0
        let cacheRead = try counter(["cache_read_input_tokens", "cacheRead", "cache_read_tokens"], in: usage)
        let cacheWrite = try counter(["cache_creation_input_tokens", "cacheWrite", "cache_creation_tokens"], in: usage)
        let cache: Int
        if cacheRead != nil || cacheWrite != nil {
            // OMP/Pi, Claude e o CLI do Antigravity (agy) informam cache separado
            // do input sem cache.
            let cached = (cacheRead ?? 0).addingReportingOverflow(cacheWrite ?? 0)
            let combined = input.addingReportingOverflow(cached.partialValue)
            guard !cached.overflow, !combined.overflow else {
                throw LoaderError.message("Soma de tokens fora do limite.")
            }
            cache = cached.partialValue
            let explicit = try counter(totalKeys, in: usage) ?? counter(labelledTotalKeys, in: record)
            let base = try DatabaseUsage.sum([input, output])
            let exclusive = try DatabaseUsage.sum([combined.partialValue, output])
            if explicit == base, cache <= input {
                // TOTAL prova que IN ja inclui o cache neste registro.
            } else if [.claude, .piCLI, .agy, .omp].contains(tool)
                || usage["cache_read_input_tokens"] != nil || usage["cache_creation_input_tokens"] != nil
                || explicit == exclusive {
                input = combined.partialValue
            } else {
                throw LoaderError.message("Convencao de cache nao declarada nem reconciliavel com TOTAL.")
            }
        } else {
            // OpenAI/Gemini ja incluem o cache em input/prompt tokens.
            let details =
                JSONValue.object(usage["input_tokens_details"])
                ?? JSONValue.object(usage["prompt_tokens_details"]) ?? [:]
            cache =
                try counter(cacheKeys, in: usage)
                ?? counter(["cached_tokens"], in: details) ?? 0
        }
        let total: Int
        if let explicit = try counter(totalKeys, in: usage)
            ?? counter(labelledTotalKeys, in: record) {
            total = explicit
        } else {
            let sum = input.addingReportingOverflow(output)
            guard !sum.overflow else { throw LoaderError.message("Soma de tokens fora do limite.") }
            total = sum.partialValue
        }
        output = classifiedOutput(output, input: input, total: total, usage: usage)
        guard cache <= input else { throw LoaderError.message("Cache maior que IN na fonte de consumo.") }
        return Counts(input: input, output: output, cache: cache, total: total)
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
        dateEvidence(from: object)?.date
    }

    private static func dateEvidence(from object: [String: Any]) -> (field: String, date: Date)? {
        for (prefix, container) in [("", object), ("message.", JSONValue.object(object["message"]) ?? [:])] {
            for key in dateKeys {
                if let date = JSONValue.date(container[key]) { return (prefix + key, date) }
            }
        }
        return JSONValue.date(JSONValue.object(object["time"])?["created"]).map { ("time.created", $0) }
    }

    static func model(from object: [String: Any]) -> String? {
        directModel(from: object) ?? JSONValue.string(JSONValue.object(object["message"])?["model"])
    }

    /// Modelo declarado no proprio registro, sem descer para `message`: serve
    /// para atualizar o contexto sem que o registro externo sobrescreva a rota
    /// da sessao com o nome que esta la dentro.
    static func directModel(from object: [String: Any]) -> String? {
        JSONValue.string(object["model"])
            ?? JSONValue.string(object["modelID"])
            ?? JSONValue.string(object["model_id"])
    }

    private static let providerKeys = [
        "providerID", "provider_id", "providerId", "provider", "modelProvider", "routeProvider"
    ]
    /// So chave especifica de substituicao de modelo: `isFallback` ou `fallback`
    /// genericos podem significar outra coisa (retry de transporte, fallback de
    /// ferramenta) e marcariam desvio onde nao houve.
    private static let fallbackKeys = ["resolvedModelIsFallback", "modelIsFallback"]

    /// Rota ou provedor que a ferramenta gravou junto do consumo.
    static func provider(from object: [String: Any]) -> String? {
        directProvider(from: object)
            ?? JSONValue.firstString(JSONValue.object(object["message"]) ?? [:], keys: providerKeys)
    }

    static func directProvider(from object: [String: Any]) -> String? {
        JSONValue.firstString(object, keys: providerKeys)
    }

    /// Sinal de redirecionamento declarado pela propria ferramenta.
    static func modelFallback(from object: [String: Any]) -> Bool? {
        directModelFallback(from: object)
            ?? JSONValue.firstBool(JSONValue.object(object["message"]) ?? [:], keys: fallbackKeys)
    }

    static func directModelFallback(from object: [String: Any]) -> Bool? {
        JSONValue.firstBool(object, keys: fallbackKeys)
    }

    /// O id da sessao e o MESMO modelo quando o nome do consumo e igual a ele ou
    /// quando difere apenas por build (`-0813`, `-0731`) ou por `:free`/`:beta`.
    /// Nome de produto ou de esforco (`-codex`, `-flash`, `-high`) e outro
    /// modelo: promover por hifen generico fundiria modelos distintos, que e
    /// exatamente o que a regra de agrupamento proibe.
    static func sameModel(_ own: String, session: String) -> Bool {
        guard !own.isEmpty, !session.isEmpty else { return false }
        let tail = session.split(separator: "/").last.map(String.init) ?? session
        if tail == own { return true }
        guard tail.hasPrefix(own) else { return false }
        let extra = String(tail.dropFirst(own.count))
        if extra == ":free" || extra == ":beta" { return true }
        guard extra.hasPrefix("-") else { return false }
        return extra.dropFirst().allSatisfy(\.isNumber)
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
