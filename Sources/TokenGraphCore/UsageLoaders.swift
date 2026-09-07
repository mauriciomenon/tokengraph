import Foundation

enum UsageLoaders {
    static func loadAll() -> (events: [TokenEvent], statuses: [ToolStatus]) {
        var events: [TokenEvent] = []
        var statuses: [ToolStatus] = []
        for tool in ToolID.allCases {
            let result = load(tool)
            events.append(contentsOf: result.events)
            statuses.append(result.status)
        }
        return (events, statuses)
    }

    static func load(_ tool: ToolID) -> (events: [TokenEvent], status: ToolStatus) {
        do {
            let events: [TokenEvent]
            switch tool {
            case .claude:
                events = try ClaudeLoader.load()
            case .codex:
                events = try CodexLoader.load()
            case .cursor:
                events = try CursorLoader.load()
            case .opencode:
                events = try OpenCodeLoader.load()
            case .pi:
                events = try PiLoader.load()
            case .gemini:
                events = try GeminiLoader.load()
            case .zcode:
                events = try ZcodeLoader.load()
            case .omp, .agy, .hermes, .grok, .mimo, .codewhale, .vscode, .cursorAgent, .qcoder, .devin, .minicode, .kimi, .ccswitch, .openclaude, .cline, .continueAgent, .factory, .kiro, .openclaw, .qwen, .roo, .copilot, .aider, .kilocode, .minimax, .augment, .codeium, .ccMirror, .windsurf, .amp:
                events = try ExtraJSONLLoader.load(tool)
            }
            let input = events.reduce(0) { $0 + $1.input }
            let output = events.reduce(0) { $0 + $1.output }
            let total = events.reduce(0) { $0 + $1.total }
            return (
                events,
                ToolStatus(
                    tool: tool,
                    available: !events.isEmpty || tool.isPresentOnDisk,
                    eventCount: events.count,
                    input: input,
                    output: output,
                    total: total
                )
            )
        } catch {
            return (
                [],
                ToolStatus(tool: tool, available: false, eventCount: 0, warning: error.localizedDescription)
            )
        }
    }
}

enum ClaudeLoader {
    static func load() throws -> [TokenEvent] {
        let roots = [
            FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude/projects"),
            FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".config/claude/projects"),
        ]
        var events: [TokenEvent] = []
        var seen = Set<String>()
        for root in roots where FileManager.default.fileExists(atPath: root.path) {
            for file in FileWalker.files(in: root, extensions: ["jsonl"]) {
                FileWalker.forEachJSONL(in: file) { line in
                    guard let object = JSONValue.object(JSONValue.parse(Data(line.utf8))) else { return }
                    guard let message = JSONValue.object(object["message"]),
                          let usage = JSONValue.object(message["usage"]),
                          let date = JSONValue.date(object["timestamp"]) else { return }
                    let cacheRead = JSONValue.int(usage["cache_read_input_tokens"]) ?? 0
                    let cacheWrite = JSONValue.int(usage["cache_creation_input_tokens"]) ?? 0
                    let input = (JSONValue.int(usage["input_tokens"]) ?? 0) + cacheRead + cacheWrite
                    let output = JSONValue.int(usage["output_tokens"]) ?? 0
                    let total = input + output
                    guard total > 0 else { return }
                    let key = JSONValue.string(message["id"]) ?? "\(file.lastPathComponent)-\(date.timeIntervalSince1970)"
                    if seen.insert(key).inserted {
                        events.append(
                            TokenEvent(
                                date: date,
                                tool: .claude,
                                model: JSONValue.string(message["model"]) ?? "",
                                input: input,
                                output: output,
                                cache: cacheRead + cacheWrite,
                                total: total
                            )
                        )
                    }
                }
            }
        }
        return events
    }
}

enum CodexLoader {
    static func load() throws -> [TokenEvent] {
        let root = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".codex/sessions")
        guard FileManager.default.fileExists(atPath: root.path) else { return [] }
        var events: [TokenEvent] = []
        for file in FileWalker.files(in: root, extensions: ["jsonl"]) {
            var previous: CodexUsage?
            var currentModel = ""
            FileWalker.forEachJSONL(in: file) { line in
                guard let object = JSONValue.object(JSONValue.parse(Data(line.utf8))) else { return }
                let type = JSONValue.string(object["type"])
                let payload = JSONValue.object(object["payload"]) ?? [:]
                let payloadType = JSONValue.string(payload["type"])
                if let model = extractModel(from: payload) {
                    currentModel = model
                }
                if type == "turn_context" {
                    return
                }
                guard type == "event_msg", payloadType == "token_count" else { return }
                let info = JSONValue.object(payload["info"]) ?? [:]
                guard let date = JSONValue.date(object["timestamp"]) else { return }
                let last = CodexUsage.parse(JSONValue.object(info["last_token_usage"]))
                let totalUsage = CodexUsage.parse(JSONValue.object(info["total_token_usage"]))
                let delta: CodexUsage?
                if let totalUsage {
                    if let previous, totalUsage.rolledBack(from: previous) {
                        delta = last ?? totalUsage
                    } else {
                        delta = totalUsage.subtracting(previous)
                    }
                    previous = totalUsage
                } else {
                    delta = last
                    if let last {
                        previous = (previous ?? .zero).adding(last)
                    }
                }
                guard let delta, delta.total > 0 else { return }
                events.append(
                    TokenEvent(
                        date: date,
                        tool: .codex,
                        model: currentModel,
                        input: delta.input,
                        output: delta.output,
                        cache: delta.cached,
                        total: delta.total
                    )
                )
            }
        }
        return events
    }

    private static func extractModel(from payload: [String: Any]) -> String? {
        if let model = JSONValue.string(payload["model"]) ?? JSONValue.string(payload["model_name"]) {
            return model
        }
        if let info = JSONValue.object(payload["info"]) {
            if let model = JSONValue.string(info["model"]) ?? JSONValue.string(info["model_name"]) {
                return model
            }
            if let metadata = JSONValue.object(info["metadata"]), let model = JSONValue.string(metadata["model"]) {
                return model
            }
        }
        if let metadata = JSONValue.object(payload["metadata"]) {
            return JSONValue.string(metadata["model"])
        }
        return nil
    }
}

private struct CodexUsage {
    var input: Int
    var cached: Int
    var output: Int
    var total: Int

    static let zero = CodexUsage(input: 0, cached: 0, output: 0, total: 0)

    static func parse(_ object: [String: Any]?) -> CodexUsage? {
        guard let object else { return nil }
        let input = JSONValue.int(object["input_tokens"]) ?? 0
        let cached = JSONValue.int(object["cached_input_tokens"]) ?? JSONValue.int(object["cache_read_input_tokens"]) ?? 0
        let output = JSONValue.int(object["output_tokens"]) ?? 0
        let total = JSONValue.int(object["total_tokens"]) ?? (input + output)
        if input == 0 && output == 0 && total == 0 {
            return nil
        }
        return CodexUsage(input: input, cached: cached, output: output, total: total)
    }

    func adding(_ other: CodexUsage) -> CodexUsage {
        CodexUsage(
            input: input + other.input,
            cached: cached + other.cached,
            output: output + other.output,
            total: total + other.total
        )
    }

    func subtracting(_ other: CodexUsage?) -> CodexUsage {
        CodexUsage(
            input: max(input - (other?.input ?? 0), 0),
            cached: max(cached - (other?.cached ?? 0), 0),
            output: max(output - (other?.output ?? 0), 0),
            total: max(total - (other?.total ?? 0), 0)
        )
    }

    func rolledBack(from previous: CodexUsage) -> Bool {
        input < previous.input || cached < previous.cached || output < previous.output || total < previous.total
    }
}

enum CursorLoader {
    static func load() throws -> [TokenEvent] {
        let db = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Cursor/User/globalStorage/state.vscdb")
        guard FileManager.default.fileExists(atPath: db.path) else { return [] }
        let rows = try SQLite.withSnapshot(of: db) { path in
            try SQLite.query(
                path,
                sql: "SELECT value FROM ItemTable WHERE key = ? LIMIT 1",
                bind: ["cursorAuth/accessToken"]
            )
        }
        guard let token = rows.first?["value"], !token.isEmpty else {
            throw LoaderError.message("Cursor autenticado não encontrado em state.vscdb")
        }
        let csv = try fetchCSV(token: token)
        return parseCSV(csv)
    }

    private static func fetchCSV(token: String) throws -> String {
        let url = URL(string: "https://cursor.com/api/dashboard/export-usage-events-csv?strategy=tokens")!
        var attempts: [[String: String]] = [
            ["Authorization": "Bearer \(token)"],
        ]
        attempts.append(["Cookie": "WorkosCursorSessionToken=\(token)"])
        if let payload = jwtSubject(token) {
            attempts.append(["Cookie": "WorkosCursorSessionToken=\(payload)::\(token)"])
        }
        var last = "sem resposta"
        for headers in attempts {
            var request = URLRequest(url: url)
            request.setValue("text/csv,text/plain;q=0.9,*/*;q=0.8", forHTTPHeaderField: "Accept")
            for (key, value) in headers {
                request.setValue(value, forHTTPHeaderField: key)
            }
            let result = FetchBox()
            let semaphore = DispatchSemaphore(value: 0)
            URLSession.shared.dataTask(with: request) { body, urlResponse, taskError in
                result.data = body
                result.response = urlResponse
                result.error = taskError
                semaphore.signal()
            }.resume()
            semaphore.wait()
            if let error = result.error {
                last = error.localizedDescription
                continue
            }
            if let http = result.response as? HTTPURLResponse, (200..<300).contains(http.statusCode), let data = result.data, let text = String(data: data, encoding: .utf8) {
                return text
            }
            last = "HTTP \((result.response as? HTTPURLResponse)?.statusCode ?? 0)"
        }
        throw LoaderError.message("Falha ao exportar CSV do Cursor: \(last)")
    }

    private static func jwtSubject(_ token: String) -> String? {
        let parts = token.split(separator: ".")
        guard parts.count >= 2 else { return nil }
        var payload = String(parts[1])
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let remainder = payload.count % 4
        if remainder > 0 {
            payload += String(repeating: "=", count: 4 - remainder)
        }
        guard let data = Data(base64Encoded: payload),
              let object = JSONValue.object(JSONValue.parse(data)) else {
            return nil
        }
        return JSONValue.string(object["sub"])
    }

    private static func parseCSV(_ text: String) -> [TokenEvent] {
        let lines = text.split(whereSeparator: \.isNewline).map(String.init)
        guard let headerLine = lines.first else { return [] }
        let headers = splitCSV(headerLine)
        var events: [TokenEvent] = []
        for line in lines.dropFirst() {
            let values = splitCSV(line)
            var row: [String: String] = [:]
            for (index, header) in headers.enumerated() where index < values.count {
                row[header] = values[index]
            }
            guard let date = JSONValue.date(row["Date"]),
                  let total = JSONValue.int(row["Total Tokens"]) ?? JSONValue.int(row["Tokens"]),
                  total > 0 else { continue }
            let input = (JSONValue.int(row["Input (w/ Cache Write)"]) ?? 0)
                + (JSONValue.int(row["Input (w/o Cache Write)"]) ?? 0)
                + (JSONValue.int(row["Cache Read"]) ?? 0)
            let output = JSONValue.int(row["Output Tokens"]) ?? 0
            events.append(
                TokenEvent(
                    date: date,
                    tool: .cursor,
                    model: row["Model"] ?? "",
                    input: input,
                    output: output,
                    cache: JSONValue.int(row["Cache Read"]) ?? 0,
                    total: total
                )
            )
        }
        return events
    }

    private static func splitCSV(_ line: String) -> [String] {
        var values: [String] = []
        var current = ""
        var inQuotes = false
        var iterator = line.makeIterator()
        while let char = iterator.next() {
            if char == "\"" {
                inQuotes.toggle()
                continue
            }
            if char == "," && !inQuotes {
                values.append(current)
                current = ""
                continue
            }
            current.append(char)
        }
        values.append(current)
        return values
    }
}

enum OpenCodeLoader {
    static func load() throws -> [TokenEvent] {
        let db = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".local/share/opencode/opencode.db")
        if FileManager.default.fileExists(atPath: db.path) {
            do {
                return try loadFromDatabase(db)
            } catch {
                let legacy = loadLegacyFiles()
                if !legacy.isEmpty {
                    return legacy
                }
                throw error
            }
        }
        return loadLegacyFiles()
    }

    private static func loadFromDatabase(_ db: URL) throws -> [TokenEvent] {
        try SQLite.withSnapshot(of: db) { path in
            var events: [TokenEvent] = []
            try SQLite.forEachRow(path, sql: "SELECT id, data FROM message") { row in
                guard let data = row["data"]?.data(using: .utf8),
                      let object = JSONValue.object(JSONValue.parse(data)),
                      let parsed = event(from: object) else {
                    return
                }
                events.append(parsed)
            }
            if !events.isEmpty {
                return events
            }
            // Schema novo / message vazia: agregados por sessão ainda salvam tokens.
            try SQLite.forEachRow(
                path,
                sql: """
                SELECT model, time_updated, tokens_input, tokens_output, tokens_cache_read, tokens_cache_write
                FROM session
                WHERE tokens_input + tokens_output + tokens_cache_read + tokens_cache_write > 0
                """
            ) { row in
                let cacheRead = Int(row["tokens_cache_read"] ?? "") ?? 0
                let cacheWrite = Int(row["tokens_cache_write"] ?? "") ?? 0
                let input = (Int(row["tokens_input"] ?? "") ?? 0) + cacheRead + cacheWrite
                let output = Int(row["tokens_output"] ?? "") ?? 0
                let total = input + output
                guard total > 0 else { return }
                let millis = Double(row["time_updated"] ?? "") ?? 0
                let seconds = millis > 1_000_000_000_000 ? millis / 1000 : millis
                guard seconds > 0 else { return }
                events.append(
                    TokenEvent(
                        date: Date(timeIntervalSince1970: seconds),
                        tool: .opencode,
                        model: row["model"] ?? "",
                        input: input,
                        output: output,
                        cache: cacheRead + cacheWrite,
                        total: total
                    )
                )
            }
            return events
        }
    }

    private static func loadLegacyFiles() -> [TokenEvent] {
        let legacy = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".local/share/opencode/storage/message")
        var events: [TokenEvent] = []
        for file in FileWalker.files(in: legacy, extensions: ["json"]) {
            if let data = try? Data(contentsOf: file),
               let object = JSONValue.object(JSONValue.parse(data)),
               let event = event(from: object) {
                events.append(event)
            }
        }
        return events
    }

    private static func event(from object: [String: Any]) -> TokenEvent? {
        let tokens = JSONValue.object(object["tokens"]) ?? [:]
        let cache = JSONValue.object(tokens["cache"]) ?? [:]
        let cacheRead = JSONValue.int(cache["read"]) ?? 0
        let cacheWrite = JSONValue.int(cache["write"]) ?? 0
        let input = (JSONValue.int(tokens["input"]) ?? 0) + cacheRead + cacheWrite
        let output = JSONValue.int(tokens["output"]) ?? 0
        let total = input + output
        guard total > 0 else { return nil }
        let time = JSONValue.object(object["time"]) ?? [:]
        guard let date = JSONValue.date(time["created"]) ?? JSONValue.date(object["time"] ) else {
            return nil
        }
        return TokenEvent(
            date: date,
            tool: .opencode,
            model: JSONValue.string(object["modelID"]) ?? JSONValue.string(object["model"]) ?? "",
            input: input,
            output: output,
            cache: cacheRead + cacheWrite,
            total: total
        )
    }
}

enum PiLoader {
    static func load() throws -> [TokenEvent] {
        let root = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".pi/agent/sessions")
        guard FileManager.default.fileExists(atPath: root.path) else { return [] }
        var events: [TokenEvent] = []
        for file in FileWalker.files(in: root, extensions: ["jsonl"]) {
            FileWalker.forEachJSONL(in: file) { line in
                guard let object = JSONValue.object(JSONValue.parse(Data(line.utf8))) else { return }
                guard JSONValue.string(object["type"]) == "message" else { return }
                let message = JSONValue.object(object["message"]) ?? object
                guard JSONValue.string(message["role"]) == "assistant",
                      let usage = JSONValue.object(message["usage"]) else { return }
                guard let date = JSONValue.date(object["timestamp"]) ?? JSONValue.date(message["timestamp"]) else {
                    return
                }
                let cacheRead = JSONValue.int(usage["cacheRead"]) ?? 0
                let cacheWrite = JSONValue.int(usage["cacheWrite"]) ?? 0
                let input = (JSONValue.int(usage["input"]) ?? 0) + cacheRead + cacheWrite
                let output = JSONValue.int(usage["output"]) ?? 0
                let total = JSONValue.int(usage["totalTokens"]) ?? (input + output)
                guard total > 0 else { return }
                events.append(
                    TokenEvent(
                        date: date,
                        tool: .pi,
                        model: JSONValue.string(message["model"]) ?? "",
                        input: input,
                        output: output,
                        cache: cacheRead + cacheWrite,
                        total: total
                    )
                )
            }
        }
        return events
    }
}

enum GeminiLoader {
    static func load() throws -> [TokenEvent] {
        let root = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".gemini/tmp")
        guard FileManager.default.fileExists(atPath: root.path) else { return [] }
        var events: [TokenEvent] = []
        var seen = Set<String>()
        for file in FileWalker.files(in: root, extensions: ["json"]) {
            guard file.path.contains("/chats/session-") else { continue }
            guard let data = try? Data(contentsOf: file),
                  let object = JSONValue.object(JSONValue.parse(data)) else { continue }
            let sessionId = JSONValue.string(object["sessionId"]) ?? file.lastPathComponent
            let messages = object["messages"] as? [Any] ?? []
            for item in messages {
                guard let message = JSONValue.object(item),
                      JSONValue.string(message["type"]) == "gemini",
                      let tokens = JSONValue.object(message["tokens"]),
                      let date = JSONValue.date(message["timestamp"]) else { continue }
                let cache = JSONValue.int(tokens["cached"]) ?? 0
                let input = (JSONValue.int(tokens["input"]) ?? 0) + cache
                let output = (JSONValue.int(tokens["output"]) ?? 0)
                    + (JSONValue.int(tokens["thoughts"]) ?? 0)
                    + (JSONValue.int(tokens["tool"]) ?? 0)
                let total = input + output
                guard total > 0 else { continue }
                let key = "\(sessionId)-\(JSONValue.string(message["id"]) ?? date.description)"
                if seen.insert(key).inserted {
                    events.append(
                        TokenEvent(
                            date: date,
                            tool: .gemini,
                            model: JSONValue.string(message["model"]) ?? "",
                            input: input,
                            output: output,
                            cache: cache,
                            total: total
                        )
                    )
                }
            }
        }
        return events
    }
}

enum ZcodeLoader {
    static func load() throws -> [TokenEvent] {
        let root = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".zcode/cli/agents")
        guard FileManager.default.fileExists(atPath: root.path) else { return [] }
        var events: [TokenEvent] = []
        for file in FileWalker.files(in: root, extensions: ["jsonl"]) {
            var currentModel = ""
            FileWalker.forEachJSONL(in: file) { line in
                guard let object = JSONValue.object(JSONValue.parse(Data(line.utf8))) else { return }
                if let event = process(line: object, currentModel: &currentModel) {
                    events.append(event)
                }
            }
        }
        return events
    }

    static func process(line object: [String: Any], currentModel: inout String) -> TokenEvent? {
        let payload = JSONValue.object(object["payload"]) ?? [:]
        if let model = JSONValue.string(payload["model"]) {
            currentModel = model
        } else if let modelObject = JSONValue.object(payload["model"]), let model = JSONValue.string(modelObject["modelId"]) {
            currentModel = model
        } else if let ref = JSONValue.object(payload["modelRef"]), let model = JSONValue.string(ref["modelId"]) {
            currentModel = model
        }
        guard JSONValue.string(object["type"]) == "model_complete",
              let usage = JSONValue.object(payload["usage"]),
              let date = JSONValue.date(object["timestamp"]) else { return nil }
        let input = JSONValue.int(usage["inputTokens"]) ?? 0
        let output = JSONValue.int(usage["outputTokens"]) ?? 0
        let cache = (JSONValue.int(usage["cacheReadTokens"]) ?? 0) + (JSONValue.int(usage["cacheWriteTokens"]) ?? 0)
        let total = JSONValue.int(usage["totalTokens"]) ?? (input + output + cache)
        guard total > 0 else { return nil }
        return TokenEvent(
            date: date,
            tool: .zcode,
            model: currentModel,
            input: input,
            output: output,
            cache: cache,
            total: total
        )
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

private final class FetchBox: @unchecked Sendable {
    var data: Data?
    var response: URLResponse?
    var error: Error?
}
