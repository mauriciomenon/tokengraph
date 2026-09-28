import Foundation

// OpenCodex grava uma linha por request com o consumo reportado pelo
// provedor: modelo efetivo, tokens de entrada/saida (incluindo cache e
// raciocinio separados) e timestamp em milissegundos.
enum OpenCodexLoader {
    static func load(
        file: URL = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".opencodex/usage.jsonl")
    ) throws -> [TokenEvent] {
        guard FileManager.default.fileExists(atPath: file.path) else { return [] }
        var events: [TokenEvent] = []
        var seen = Set<String>()
        var unreported = 0
        try FileWalker.forEachJSONL(in: file) { line in
            guard let data = line.data(using: .utf8),
                  let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
                  let id = JSONValue.string(object["requestId"]) else {
                throw LoaderError.message("OpenCodex: registro sem requestId valido.")
            }
            guard JSONValue.string(object["usageStatus"]) == "reported" else {
                unreported += 1
                return
            }
            guard let timestamp = JSONValue.int(object["timestamp"]), timestamp > 0 else {
                throw LoaderError.message("OpenCodex: registro sem timestamp valido.")
            }
            let usage = JSONValue.object(object["usage"]) ?? [:]
            let input = JSONValue.int(usage["inputTokens"]) ?? 0
            let output = JSONValue.int(usage["outputTokens"]) ?? 0
            let cached = JSONValue.int(usage["cachedInputTokens"]) ?? 0
            let reasoning = JSONValue.int(usage["reasoningOutputTokens"]) ?? 0
            let total = JSONValue.int(object["totalTokens"]) ?? 0
            guard input >= 0, output >= 0, cached >= 0, reasoning >= 0, total >= 0 else {
                throw LoaderError.message("OpenCodex: contagem de tokens invalida.")
            }
            // IN = input + cache (convencao da casa); OUT = output + raciocinio.
            let fullInput = input + cached
            let fullOutput = output + reasoning
            guard fullInput + fullOutput > 0 else { return }
            guard seen.insert(id).inserted else { return }
            events.append(TokenEvent(
                date: Date(timeIntervalSince1970: Double(timestamp) / 1000),
                tool: .opencodex,
                model: JSONValue.string(object["model"]) ?? "",
                input: fullInput, output: fullOutput, cache: cached, total: total
            ))
        }
        if unreported > 0 {
            AppLog.cache.notice("OpenCodex: \(unreported, privacy: .public) requests sem uso reportado ignorados")
        }
        return events.sorted { $0.date < $1.date }
    }
}
