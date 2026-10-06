import Foundation

enum ZcodeLoader {
    static func load(
        database: URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
            ".zcode/cli/db/db.sqlite"),
        agents: URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".zcode/cli/agents"),
        historicalEvents: [TokenEvent] = []
    ) throws -> (events: [TokenEvent], detail: String?) {
        var messageIDs = Set<String>()
        let records = try readDatabase(database, messageIDs: &messageIDs)
        var transcriptIDs = Set<String>()
        var exactIDs = Set<String>()
        var exactEvents: [TokenEvent] = []
        var transcripts: [String: [TokenEvent]] = [:]
        for file in try FileWalker.filesChecked(in: agents, extensions: ["jsonl"]).sorted(by: { $0.path < $1.path }) {
            var currentModel = ""
            try FileWalker.forEachJSONL(in: file) { line in
                guard let object = JSONValue.object(JSONValue.parse(Data(line.utf8))) else {
                    throw LoaderError.message("Zcode: transcript com JSON invalido.")
                }
                guard var event = try process(line: object, currentModel: &currentModel) else { return }
                let payload = JSONValue.object(object["payload"]) ?? [:]
                let message =
                    JSONValue.string(payload["assistantMessageId"])
                    ?? JSONValue.string(payload["assistant_message_id"])
                    ?? JSONValue.string(object["assistantMessageId"])
                    ?? JSONValue.string(object["assistant_message_id"])
                let session = JSONValue.string(object["sessionId"]) ?? "arquivo:" + file.path
                event.metadata?.sessionID = JSONValue.string(object["sessionId"])
                event.metadata?.sourcePath = file.path
                event.sourceEventID = message ?? JSONValue.string(object["id"]).map { "\(session):\($0)" }
                if let id = JSONValue.string(object["id"]) {
                    guard transcriptIDs.insert("\(session)/\(id)").inserted else { return }
                }
                if let message {
                    exactIDs.insert(message)
                    if messageIDs.insert(message).inserted { exactEvents.append(event) }
                } else {
                    transcripts[session, default: []].append(event)
                }
            }
        }
        return try reconcile(
            records, transcripts: transcripts, exactIDs: exactIDs, exactEvents: exactEvents,
            historicalEvents: historicalEvents)
    }

    struct Record {
        let session: String
        let message: String?
        let event: TokenEvent
    }

    private static func readDatabase(_ database: URL, messageIDs: inout Set<String>) throws -> [Record] {
        var records: [Record] = []
        if FileManager.default.fileExists(atPath: database.path) {
            let snapshot = try SQLite.onlineBackup(of: database)
            defer {
                do { try FileManager.default.removeItem(at: snapshot.deletingLastPathComponent()) } catch {
                    AppLog.loader.notice("Zcode: falha ao remover snapshot temporario.")
                }
            }
            let tables = Set(
                try SQLite.query(snapshot, sql: "SELECT name FROM sqlite_master WHERE type='table'").compactMap {
                    $0["name"]
                })
            guard tables.contains("message") || tables.contains("model_usage") else {
                throw LoaderError.message("Zcode: banco sem message ou model_usage.")
            }
            if tables.contains("model_usage") {
                try readLedger(snapshot, records: &records, messageIDs: &messageIDs)
            }
            if tables.contains("message") {
                try readMessages(snapshot, records: &records, messageIDs: &messageIDs)
            }
        }

        return records.map { record in
            var event = record.event
            event.metadata?.sourcePath = database.path
            return Record(session: record.session, message: record.message, event: event)
        }
    }

    private static func readLedger(
        _ snapshot: URL, records: inout [Record], messageIDs: inout Set<String>
    ) throws {
        var requests = Set<String>()
        try SQLite.forEachRow(
            snapshot,
            sql: """
                SELECT * FROM model_usage ORDER BY id
                """
        ) { row in
            let explicitTotal = try row["computed_total_tokens"].map { try DatabaseUsage.count($0) }
            if explicitTotal == 0 { return }
            let input = try DatabaseUsage.count(row["input_tokens"])
            let output = try DatabaseUsage.count(row["output_tokens"])
            let total = try explicitTotal ?? DatabaseUsage.sum([input, output])
            guard total > 0 else { return }
            guard let id = JSONValue.string(row["id"]), let session = JSONValue.string(row["session_id"]) else {
                throw LoaderError.message("Zcode: chamada com consumo sem identidade.")
            }
            guard requests.insert(id).inserted else { return }
            guard let date = DatabaseUsage.date(row["completed_at"]) ?? DatabaseUsage.date(row["started_at"])
            else {
                throw LoaderError.message("Zcode: chamada com consumo sem data valida.")
            }
            let cache = try DatabaseUsage.sum([
                DatabaseUsage.count(row["cache_read_input_tokens"]),
                DatabaseUsage.count(row["cache_creation_input_tokens"])
            ])
            records.append(
                Record(
                    session: session, message: JSONValue.string(row["assistant_message_id"]),
                    event: TokenEvent(
                        date: date, tool: .zcode, model: row["model_id"] ?? "",
                        input: input, output: output, cache: cache, total: total,
                        provider: row["provider_id"],
                        sourceEventID: "request:\(id)",
                        metadata: try ledgerMetadata(row, requestID: id, source: snapshot))))
            if let message = JSONValue.string(row["assistant_message_id"]) { messageIDs.insert(message) }
        }
    }

    private static let ledgerTechnicalKeys: Set<String> = [
        "id", "logical_request_id", "attempt_index", "session_id", "turn_id", "trace_id", "span_id",
        "assistant_message_id", "parent_user_message_id", "query_source", "provider_id", "model_id",
        "variant", "agent", "mode", "task_type", "status", "started_at", "first_token_at", "completed_at",
        "duration_ms", "time_to_first_token_ms", "finish_reason", "tool_call_count", "input_tokens",
        "output_tokens", "reasoning_tokens", "cache_creation_input_tokens", "cache_read_input_tokens",
        "provider_total_tokens", "computed_total_tokens", "retry_count", "retryable", "cancelled_by_user",
        "context_exceeded", "error_type", "error_code"
    ]

    private static func ledgerMetadata(
        _ row: [String: String], requestID: String, source: URL
    ) throws -> UsageMetadata {
        var record: [String: Any] = row.filter { ledgerTechnicalKeys.contains($0.key) }
        record["request_id"] = requestID
        var usage: [String: Any] = record.filter { $0.key.contains("tokens") }
        usage["ledgerMetadata"] = record
        for key in ["raw_usage_json", "provider_metadata_json"] {
            guard let value = row[key] else { continue }
            guard let object = JSONValue.object(JSONValue.parse(Data(value.utf8))) else {
                throw LoaderError.message("Zcode: JSON tecnico do ledger invalido: \(key).")
            }
            usage[key] = object
        }
        return try UsageMetadataCapture.capture(
            usage: usage, record: record, model: row["model_id"] ?? "", source: source,
            dateField: DatabaseUsage.date(row["completed_at"]) == nil ? "started_at" : "completed_at")
    }

    private static func readMessages(
        _ snapshot: URL, records: inout [Record], messageIDs: inout Set<String>
    ) throws {
        try SQLite.forEachRow(snapshot, sql: "SELECT id, session_id, data FROM message ORDER BY id") { row in
            guard let id = JSONValue.string(row["id"]), let session = JSONValue.string(row["session_id"]) else {
                throw LoaderError.message("Zcode: mensagem sem identidade.")
            }
            guard !messageIDs.contains(id) else { return }
            guard let raw = row["data"], let object = JSONValue.object(JSONValue.parse(Data(raw.utf8))) else {
                throw LoaderError.message("Zcode: mensagem com JSON invalido.")
            }
            guard JSONValue.string(object["role"]) == "assistant",
                let usage = JSONValue.object(object["tokens"])
            else { return }
            let input = try DatabaseUsage.count(usage["input"])
            let output = try DatabaseUsage.count(usage["output"])
            let cacheObject = JSONValue.object(usage["cache"]) ?? [:]
            let cache = try DatabaseUsage.sum([
                DatabaseUsage.count(cacheObject["read"]), DatabaseUsage.count(cacheObject["write"])
            ])
            let explicitTotal = usage["total"] is NSNull ? nil : usage["total"]
            let total =
                try explicitTotal.map { try DatabaseUsage.count($0) } ?? DatabaseUsage.sum([input, output])
            guard total > 0 else { return }
            let time = JSONValue.object(object["time"]) ?? [:]
            guard let date = JSONValue.date(time["completed"]) ?? JSONValue.date(time["created"]),
                date.timeIntervalSince1970 > 0
            else {
                throw LoaderError.message("Zcode: mensagem com consumo sem data valida.")
            }
            records.append(
                Record(
                    session: session, message: id,
                    event: TokenEvent(
                        date: date, tool: .zcode, model: JSONValue.string(object["modelID"]) ?? "",
                        input: input, output: output, cache: cache, total: total,
                        sourceEventID: id,
                        metadata: try UsageMetadataCapture.capture(
                            usage: usage, record: object.merging(["session_id": session]) { lhs, _ in lhs },
                            model: JSONValue.string(object["modelID"]) ?? "", source: snapshot,
                            dateField: JSONValue.date(time["completed"]) == nil ? "time.created" : "time.completed"))))
            messageIDs.insert(id)
        }
    }

    static func process(line object: [String: Any], currentModel: inout String) throws -> TokenEvent? {
        let payload = JSONValue.object(object["payload"]) ?? [:]
        if let model = JSONValue.string(payload["model"]) {
            currentModel = model
        } else if let modelObject = JSONValue.object(payload["model"]),
            let model = JSONValue.string(modelObject["modelId"]) {
            currentModel = model
        } else if let ref = JSONValue.object(payload["modelRef"]), let model = JSONValue.string(ref["modelId"]) {
            currentModel = model
        }
        guard JSONValue.string(object["type"]) == "model_complete",
            let usage = JSONValue.object(payload["usage"])
        else { return nil }
        let input = try DatabaseUsage.count(usage["inputTokens"])
        let output = try DatabaseUsage.count(usage["outputTokens"])
        let cache = try DatabaseUsage.sum([
            DatabaseUsage.count(usage["cacheReadTokens"]), DatabaseUsage.count(usage["cacheWriteTokens"])
        ])
        // IN ja inclui cache na fonte zcode.
        let explicitTotal = usage["totalTokens"] is NSNull ? nil : usage["totalTokens"]
        let total = try explicitTotal.map { try DatabaseUsage.count($0) } ?? DatabaseUsage.sum([input, output])
        guard total > 0 else { return nil }
        guard let date = JSONValue.date(object["timestamp"]), date.timeIntervalSince1970 > 0 else {
            throw LoaderError.message("Zcode: transcript com consumo sem data valida.")
        }
        var record = payload
        record["timestamp"] = object["timestamp"]
        record["sessionId"] = object["sessionId"]
        record["source_id"] = object["id"]
        return TokenEvent(
            date: date, tool: .zcode, model: currentModel, input: input, output: output, cache: cache, total: total,
            metadata: try UsageMetadataCapture.capture(
                usage: usage, record: record, model: currentModel, dateField: "timestamp"))
    }
}
