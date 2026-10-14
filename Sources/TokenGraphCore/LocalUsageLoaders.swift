import Foundation
import os

enum ClaudeLoader {
    /// Versao da leitura dos clientes no formato do Claude Code (CC Mirror, Qoder).
    /// 1: leitor proprio no lugar do generico, identidade `requestId:messageId`.
    /// 2: declara a identidade do leitor generico (`<sessionId>:<id>`) como substituida.
    static let clientReaderVersion = 2

    /// Arquivos por lote da leitura paralela (granularidade do cancelamento).
    static let readBatch = 64

    static func load(tool: ToolID = .claude, roots: [URL]? = nil) throws -> [TokenEvent] {
        let resolvedRoots = roots ?? tool.sessionRoots
        var found: [URL] = []
        for root in resolvedRoots where FileManager.default.fileExists(atPath: root.path) {
            found += try FileWalker.filesChecked(in: root, extensions: ["jsonl"])
        }
        let files = found
        // Um arquivo por tarefa. Cada fatia guarda o resultado do seu arquivo e a juncao segue a ordem
        // da lista, entao `ClaudeResponseCopies` recebe os registros na mesma sequencia da leitura serial.
        let slices = ParallelSlices<[ClaudeResponseCopies.Record]>(count: files.count)
        // Lotes: nas threads do GCD a Task chamadora nao existe, entao so entre os lotes o cancelamento vale.
        // Os maiores arquivos entram primeiro (cada lote espera o mais lento); o resultado segue a ordem da lista.
        let sizes = files.map { (try? $0.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0 }
        let order = files.indices.sorted { sizes[$0] > sizes[$1] }
        var start = 0
        while start < order.count {
            try Task.checkCancellation()
            let base = start
            let end = min(base + readBatch, order.count)
            DispatchQueue.concurrentPerform(iterations: end - base) { offset in
                let index = order[base + offset]
                slices.store(Result { try cachedRecords(in: files[index], tool: tool) }, at: index)
            }
            start = end
        }
        try Task.checkCancellation()
        let present = Set(files.map { recordKey(tool, $0) })
        recordCache.withLock { cache in
            cache = cache.filter { !$0.key.hasPrefix(tool.rawValue + "|") || present.contains($0.key) }
        }
        return try ClaudeResponseCopies.events(try slices.values().flatMap { $0 })
    }

    /// Registros por arquivo da ultima leitura, so em memoria: arquivo com o mesmo carimbo (tamanho,
    /// datas e inode) nao e relido. A fusao das copias entre arquivos (`ClaudeResponseCopies`) roda
    /// sempre sobre o conjunto inteiro, entao o resultado e o mesmo da leitura completa.
    private static let recordCache = OSAllocatedUnfairLock(
        initialState: [String: (stamp: FileStamp, records: [ClaudeResponseCopies.Record])]())

    private static func recordKey(_ tool: ToolID, _ file: URL) -> String { tool.rawValue + "|" + file.path }

    private static func cachedRecords(in file: URL, tool: ToolID) throws -> [ClaudeResponseCopies.Record] {
        let key = recordKey(tool, file)
        let before = try UsageCache.checkedStamp(for: file)
        if let hit = recordCache.withLock({ $0[key] }), hit.stamp == before { return hit.records }
        let parsed = try records(in: file, tool: tool)
        // Arquivo que mudou durante a leitura nao entra no cache: a proxima recarga le de novo.
        if try UsageCache.checkedStamp(for: file) == before {
            recordCache.withLock { $0[key] = (before, parsed) }
        }
        return parsed
    }

    private static func records(in file: URL, tool: ToolID) throws -> [ClaudeResponseCopies.Record] {
        var records: [ClaudeResponseCopies.Record] = []
        // So linha com `message.usage` vira evento, e o Claude grava a chave sem escape:
        // 5 em cada 6 linhas (prompts, resultados de ferramenta) saem antes de virar
        // String e de passar pelo parse do JSON, que eram o custo da leitura.
        try FileWalker.forEachJSONL(in: file, requiring: Data("\"usage\"".utf8)) { line in
            guard let object = JSONValue.object(try JSONSerialization.jsonObject(with: Data(line.utf8))) else {
                return
            }
            guard let message = JSONValue.object(object["message"]),
                let usage = JSONValue.object(message["usage"])
            else { return }
            let cacheRead = try DatabaseUsage.count(usage["cache_read_input_tokens"])
            let cacheWrite = try DatabaseUsage.count(usage["cache_creation_input_tokens"])
            let input = try DatabaseUsage.sum([
                DatabaseUsage.count(usage["input_tokens"]), cacheRead, cacheWrite
            ])
            let output = try DatabaseUsage.count(usage["output_tokens"])
            let total = try DatabaseUsage.sum([input, output])
            guard total > 0 else { return }
            guard let date = JSONValue.date(object["timestamp"]) else {
                throw LoaderError.message("Claude: consumo sem data valida.")
            }
            let messageID = JSONValue.string(message["id"])
            let requestID = JSONValue.firstString(object, keys: ["requestId", "request_id", "requestID"])
            let sourceEventID: String?
            // Clientes no formato do Claude Code (CC Mirror, Qoder) repetem o id da mensagem entre
            // pedidos: a identidade inclui o pedido. O Claude segue so com o id da mensagem.
            if tool != .claude, let requestID, let messageID {
                sourceEventID = "\(requestID):\(messageID)"
            } else {
                sourceEventID = messageID
            }
            var event = TokenEvent(
                date: date,
                tool: tool,
                model: JSONValue.string(message["model"]) ?? "",
                input: input,
                output: output,
                cache: try DatabaseUsage.sum([cacheRead, cacheWrite]),
                total: total, sourceEventID: sourceEventID,
                metadata: try UsageMetadataCapture.capture(
                    usage: usage, record: message.merging(object) { _, rhs in rhs },
                    model: JSONValue.string(message["model"]) ?? "", source: file, dateField: "timestamp")
            )
            // Ate a 0.214 o leitor generico gravava estes clientes como `<sessionId>:<id>`: a linha
            // antiga fica no banco como historico e contaria em dobro sem a substituicao declarada.
            if tool != .claude, let messageID,
               let session = JSONValue.firstString(object, keys: ["sessionId", "session_id", "sessionID"]) {
                event.metadata?.supersededSourceEventIDs = ["\(session):\(messageID)"]
            }
            records.append(try ClaudeResponseCopies.Record(event: event, usage: usage, object: object))
        }
        return records
    }
}

/// Resultados por indice, gravados de varias threads (uma posicao por tarefa) e lidos em ordem.
final class ParallelSlices<Value: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var slots: [Result<Value, Error>?]

    init(count: Int) { slots = Array(repeating: nil, count: count) }

    func store(_ result: Result<Value, Error>, at index: Int) {
        lock.lock()
        defer { lock.unlock() }
        slots[index] = result
    }

    /// Valores na ordem dos indices; o primeiro erro (por indice) interrompe, como na leitura serial.
    func values() throws -> [Value] {
        lock.lock()
        defer { lock.unlock() }
        return try slots.map { try $0!.get() }
    }
}

enum PiLoader {
    static let readerVersion = 2

    static func load(
        root: URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".pi/agent/sessions")
    ) throws -> [TokenEvent] {
        guard FileManager.default.fileExists(atPath: root.path) else { return [] }
        var events: [TokenEvent] = []
        for file in try FileWalker.filesChecked(in: root, extensions: ["jsonl"]) {
            var sessionID: String?
            var sessionCWD: String?
            try FileWalker.forEachJSONL(in: file) { line in
                guard let object = JSONValue.object(try JSONSerialization.jsonObject(with: Data(line.utf8))) else {
                    return
                }
                if JSONValue.string(object["type"]) == "session" {
                    sessionID = JSONValue.string(object["id"])
                    sessionCWD = JSONValue.string(object["cwd"])
                    return
                }
                guard JSONValue.string(object["type"]) == "message" else { return }
                let message = JSONValue.object(object["message"]) ?? object
                guard JSONValue.string(message["role"]) == "assistant",
                    let usage = JSONValue.object(message["usage"])
                else { return }
                let cacheRead = try DatabaseUsage.count(usage["cacheRead"])
                let cacheWrite = try DatabaseUsage.count(usage["cacheWrite"])
                let input = try DatabaseUsage.sum([DatabaseUsage.count(usage["input"]), cacheRead, cacheWrite])
                let output = try DatabaseUsage.count(usage["output"])
                let total =
                    try usage["totalTokens"].map { try DatabaseUsage.count($0) } ?? DatabaseUsage.sum([input, output])
                guard total > 0 else { return }
                guard let date = JSONValue.date(object["timestamp"]) ?? JSONValue.date(message["timestamp"]) else {
                    throw LoaderError.message("Pi: consumo sem data valida.")
                }
                let record = piRecord(message: message, object: object, sessionID: sessionID, cwd: sessionCWD)
                events.append(
                    TokenEvent(
                        date: date,
                        tool: .piCLI,
                        model: JSONValue.string(message["model"]) ?? "",
                        input: input,
                        output: output,
                        cache: try DatabaseUsage.sum([cacheRead, cacheWrite]),
                        total: total,
                        provider: JSONValue.string(message["provider"]) ?? JSONValue.string(object["provider"]),
                        sourceEventID: JSONValue.string(object["id"]) ?? JSONValue.string(message["id"]),
                        metadata: try UsageMetadataCapture.capture(
                            usage: usage, record: record,
                            model: JSONValue.string(message["model"]) ?? "", origin: "selected",
                            source: file, dateField: "timestamp")
                    )
                )
            }
        }
        return try ExtraJSONLLoader.uniqueEvents(events)
    }

    /// Mensagem com o envelope; sessao e projeto do header quando a mensagem nao traz.
    private static func piRecord(
        message: [String: Any], object: [String: Any], sessionID: String?, cwd: String?
    ) -> [String: Any] {
        var record = message.merging(object) { _, rhs in rhs }
        if JSONValue.firstString(record, keys: ["session_id", "sessionId", "sessionID"]) == nil,
            let sessionID { record["sessionId"] = sessionID }
        if record["cwd"] == nil, let cwd { record["cwd"] = cwd }
        return record
    }
}

enum GeminiLoader {
    static func load(root: URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".gemini/tmp"))
        throws -> [TokenEvent] {
        guard FileManager.default.fileExists(atPath: root.path) else { return [] }
        var events: [TokenEvent] = []
        var seen: [String: TokenEvent] = [:]
        for file in try FileWalker.filesChecked(in: root, extensions: ["json"]) {
            guard UsageSources.accepts(file, tool: .gemini, in: root) else { continue }
            guard let object = JSONValue.object(try JSONSerialization.jsonObject(with: Data(contentsOf: file))) else {
                throw LoaderError.message("Gemini: historico com JSON invalido.")
            }
            let sessionId = JSONValue.string(object["sessionId"]) ?? file.lastPathComponent
            let messages = object["messages"] as? [Any] ?? []
            for (index, item) in messages.enumerated() {
                guard let message = JSONValue.object(item), var event = try event(message) else { continue }
                let identity = JSONValue.string(message["id"]).map { "id:\($0)" } ?? "index:\(index)"
                let key = "\(sessionId)-\(identity)"
                event.sourceEventID = JSONValue.string(message["id"]).map { "\(sessionId):\($0)" }
                event.metadata?.sessionID = JSONValue.string(object["sessionId"])
                event.metadata?.sourcePath = file.path
                if let previous = seen[key] {
                    try UsageIdentity.validateCopies(previous, event)
                } else {
                    seen[key] = event
                    events.append(event)
                }
            }
        }
        return events
    }

    static func event(_ message: [String: Any]) throws -> TokenEvent? {
        guard JSONValue.string(message["type"]) == "gemini",
            let tokens = JSONValue.object(message["tokens"])
        else { return nil }
        let input = try DatabaseUsage.count(tokens["input"])
        let output = try DatabaseUsage.sum([
            DatabaseUsage.count(tokens["output"]), DatabaseUsage.count(tokens["thoughts"])
        ])
        let cache = try DatabaseUsage.count(tokens["cached"])
        // promptTokenCount ja inclui cache. Tool-use nao e saida gerada.
        let reported = tokens["total"] is NSNull ? nil : tokens["total"]
        let total = try reported.map { try DatabaseUsage.count($0) } ?? DatabaseUsage.sum([input, output])
        guard total > 0 else { return nil }
        guard let date = JSONValue.date(message["timestamp"]) else {
            throw LoaderError.message("Gemini: consumo sem data valida.")
        }
        return TokenEvent(
            date: date, tool: .gemini, model: JSONValue.string(message["model"]) ?? "",
            input: input, output: output, cache: cache, total: total,
            metadata: try UsageMetadataCapture.capture(
                usage: tokens, record: message, model: JSONValue.string(message["model"]) ?? "",
                dateField: "timestamp"))
    }
}

enum LoaderError: LocalizedError {
    case message(String)

    var errorDescription: String? {
        switch self {
        case .message(let text): text
        }
    }
}
