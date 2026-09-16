import Foundation

enum ZcodeLoader {
    static func load(
        database: URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
            ".zcode/cli/db/db.sqlite"),
        agents: URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".zcode/cli/agents")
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
                guard let event = try process(line: object, currentModel: &currentModel) else { return }
                let payload = JSONValue.object(object["payload"]) ?? [:]
                let message = JSONValue.string(payload["assistantMessageId"])
                    ?? JSONValue.string(payload["assistant_message_id"])
                    ?? JSONValue.string(object["assistantMessageId"])
                    ?? JSONValue.string(object["assistant_message_id"])
                let session = JSONValue.string(object["sessionId"]) ?? "arquivo:" + file.path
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
        return try reconcile(records, transcripts: transcripts, exactIDs: exactIDs, exactEvents: exactEvents)
    }

    private struct Record {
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

        return records
    }

    private static func readLedger(
        _ snapshot: URL, records: inout [Record], messageIDs: inout Set<String>
    ) throws {
        var requests = Set<String>()
        try SQLite.forEachRow(snapshot, sql: """
            SELECT id, session_id, assistant_message_id, model_id, started_at, completed_at,
                   input_tokens, output_tokens, cache_read_input_tokens, cache_creation_input_tokens,
                   computed_total_tokens
            FROM model_usage ORDER BY id
            """) { row in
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
                                     input: input, output: output, cache: cache, total: total)))
            if let message = JSONValue.string(row["assistant_message_id"]) { messageIDs.insert(message) }
        }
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
                  let usage = JSONValue.object(object["tokens"]) else { return }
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
                  date.timeIntervalSince1970 > 0 else {
                throw LoaderError.message("Zcode: mensagem com consumo sem data valida.")
            }
            records.append(
                Record(
                    session: session, message: id,
                    event: TokenEvent(
                        date: date, tool: .zcode, model: JSONValue.string(object["modelID"]) ?? "",
                                     input: input, output: output, cache: cache, total: total)))
            messageIDs.insert(id)
        }
    }

    private static func reconcile(
        _ records: [Record], transcripts: [String: [TokenEvent]],
        exactIDs: Set<String>, exactEvents: [TokenEvent]
    ) throws -> (events: [TokenEvent], detail: String?) {
        var exactEvents = exactEvents
        // Correspondencias explicitas preservam todas as subchamadas do ledger.
        var databaseEvents: [String: [TokenEvent]] = [:]
        for record in records {
            if let message = record.message, exactIDs.contains(message) {
                exactEvents.append(record.event)
            } else {
                databaseEvents[record.session, default: []].append(record.event)
            }
        }
        var compared = 0
        var differences = 0
        var differenceTokens = 0
        var transcriptWins = 0
        for session in Set(databaseEvents.keys).union(transcripts.keys).sorted() {
            let stored = databaseEvents[session] ?? []
            let transcript = transcripts[session] ?? []
            let storedTotal = try DatabaseUsage.sum(stored.map(\.total))
            let transcriptTotal = try DatabaseUsage.sum(transcript.map(\.total))
            if !stored.isEmpty && !transcript.isEmpty {
                compared += 1
                if storedTotal != transcriptTotal {
                    differences += 1
                    differenceTokens = try DatabaseUsage.sum([differenceTokens, abs(storedTotal - transcriptTotal)])
                    if transcriptTotal > storedTotal { transcriptWins += 1 }
                }
            }
            // Sem identidade comum, escolher a maior fonte evita somar sobreposicoes.
            exactEvents.append(contentsOf: transcriptTotal > storedTotal ? transcript : stored)
        }
        let detail: String? = compared == 0 ? nil
            : "Zcode: \(compared) sessoes reconciliadas por TOTAL; \(differences) divergencias; "
            + "diferenca entre fontes de \(differenceTokens) tokens; transcript maior em \(transcriptWins) sessoes. "
            + "Maior fonte selecionada; empate preserva banco. Reconciliacao nao exata sem ID comum; "
            + "chamadas complementares podem nao estar representadas."
        return (exactEvents, detail)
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
              let usage = JSONValue.object(payload["usage"]) else { return nil }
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
        return TokenEvent(
            date: date, tool: .zcode, model: currentModel, input: input, output: output, cache: cache, total: total)
    }
}
