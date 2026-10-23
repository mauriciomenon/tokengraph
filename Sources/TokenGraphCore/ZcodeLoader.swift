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
        // Um arquivo por tarefa; a juncao (e a deduplicacao entre arquivos) segue a ordem por caminho,
        // igual a leitura serial.
        for entry in try parseTranscripts(agents: agents).joined() {
            if let id = entry.transcriptKey {
                guard transcriptIDs.insert(id).inserted else { continue }
            }
            if let message = entry.message {
                exactIDs.insert(message)
                if messageIDs.insert(message).inserted { exactEvents.append(entry.event) }
            } else {
                transcripts[entry.session, default: []].append(entry.event)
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
            // Leitura no proprio banco, numa transacao de leitura unica (consistente entre as consultas);
            // a copia integral (~350 MB) fica so como reserva quando o banco nao abre ou esta ocupado.
            try SQLite.withSnapshot(of: database, onlyWAL: true) { session in
                let tables = Set(
                    try SQLite.query(session, sql: "SELECT name FROM sqlite_master WHERE type='table'").compactMap {
                        $0["name"]
                    })
                guard tables.contains("message") || tables.contains("model_usage") else {
                    throw LoaderError.message("Zcode: banco sem message ou model_usage.")
                }
                if tables.contains("model_usage") {
                    try readLedger(session, source: database, records: &records, messageIDs: &messageIDs)
                }
                if tables.contains("message") {
                    try readMessages(session, source: database, records: &records, messageIDs: &messageIDs)
                }
            }
        }

        return records.map { record in
            var event = record.event
            event.metadata?.sourcePath = database.path
            return Record(session: record.session, message: record.message, event: event)
        }
    }

    private static func readLedger(
        _ session: SQLite.ReadSession, source: URL, records: inout [Record], messageIDs: inout Set<String>
    ) throws {
        var requests = Set<String>()
        try SQLite.forEachRow(
            session,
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
                        metadata: try ledgerMetadata(row, requestID: id, source: source))))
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
        _ session: SQLite.ReadSession, source: URL, records: inout [Record], messageIDs: inout Set<String>
    ) throws {
        try SQLite.forEachRow(session, sql: "SELECT id, session_id, data FROM message ORDER BY id") { row in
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
                            model: JSONValue.string(object["modelID"]) ?? "", source: source,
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
