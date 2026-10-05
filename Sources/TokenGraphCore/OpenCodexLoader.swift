import Foundation

// OpenCodex grava uma linha por request com o consumo reportado pelo
// provedor: modelo efetivo, tokens de entrada/saida (incluindo cache e
// raciocinio como detalhes inclusivos) e timestamp em milissegundos.
enum OpenCodexLoader {
    static func load(
        file: URL = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".opencodex/usage.jsonl")
    ) throws -> [TokenEvent] {
        guard FileManager.default.fileExists(atPath: file.path) else { return [] }
        var events: [TokenEvent] = []
        var seen: [String: [Int]] = [:]
        var unreported = 0
        var divergentDetails = 0
        try FileWalker.forEachJSONL(in: file) { line in
            guard let data = line.data(using: .utf8),
                let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
                let id = JSONValue.string(object["requestId"])
            else {
                throw LoaderError.message("OpenCodex: registro sem requestId valido.")
            }
            guard JSONValue.string(object["usageStatus"]) == "reported" else {
                unreported += 1
                return
            }
            let request = try request(object, id: id, file: file)
            if request.divergent { divergentDetails += 1 }
            guard let event = request.event else { return }
            let counters = [event.input, event.output, event.cache, event.total]
            if let earlier = seen[id] {
                guard earlier == counters else {
                    throw LoaderError.message("OpenCodex: request repetido com consumo divergente.")
                }
                return
            }
            seen[id] = counters
            events.append(event)
        }
        if unreported > 0 {
            AppLog.cache.notice("OpenCodex: \(unreported, privacy: .public) requests sem uso reportado ignorados")
        }
        if divergentDetails > 0 {
            let description =
                "registros com detalhes acima de IN/OUT; "
                + "contadores reportados preservados sem soma adicional"
            AppLog.loader.notice("OpenCodex: \(divergentDetails, privacy: .public) \(description, privacy: .public)")
        }
        return events.sorted { $0.date < $1.date }
    }
    private struct RequestResult {
        let event: TokenEvent?
        let divergent: Bool
    }

    private static func request(_ object: [String: Any], id: String, file: URL) throws -> RequestResult {
        guard let timestamp = JSONValue.int(object["timestamp"]), timestamp > 0 else {
            throw LoaderError.message("OpenCodex: registro sem timestamp valido.")
        }
        let usage = JSONValue.object(object["usage"]) ?? [:]
        let input = try DatabaseUsage.count(usage["inputTokens"])
        let output = try DatabaseUsage.count(usage["outputTokens"])
        let cached = try DatabaseUsage.count(usage["cacheReadInputTokens"] ?? usage["cachedInputTokens"])
        let cacheWrite = try DatabaseUsage.count(usage["cacheCreationInputTokens"])
        let reasoning = try DatabaseUsage.count(usage["reasoningOutputTokens"])
        let total = try DatabaseUsage.count(object["totalTokens"])
        guard input >= 0, output >= 0, cached >= 0, reasoning >= 0, total >= 0 else {
            throw LoaderError.message("OpenCodex: contagem de tokens invalida.")
        }
        // O writer OpenCodex normaliza IN e OUT inclusivos antes do usage.jsonl.
        // Cache e raciocinio detalham esses contadores; soma-los duplicaria consumo.
        let cache = try DatabaseUsage.sum([cached, cacheWrite])
        let divergent = cache > input || reasoning > output
        guard try DatabaseUsage.sum([input, output]) > 0 else { return RequestResult(event: nil, divergent: divergent) }
        let event = TokenEvent(
            date: Date(timeIntervalSince1970: Double(timestamp) / 1000),
            tool: .opencodex,
            model: JSONValue.string(object["model"]) ?? "",
            input: input, output: output, cache: cache, total: total,
            provider: JSONValue.string(object["provider"]), sourceEventID: id,
            metadata: try UsageMetadataCapture.capture(
                usage: usage, record: object, model: JSONValue.string(object["model"]) ?? "", source: file)
        )
        return RequestResult(event: event, divergent: divergent)
    }

}
