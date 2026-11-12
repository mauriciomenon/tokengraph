import Foundation

// Funcoes comuns aos leitores de bancos: contadores validados, schema e datas.
enum DatabaseUsage {
    static func columns(_ session: SQLite.ReadSession, table: String) throws -> Set<String> {
        precondition(["sessions", "session_model_usage", "message", "session"].contains(table))
        return Set(try SQLite.query(session, sql: "PRAGMA table_info(\(table))").compactMap { $0["name"] })
    }

    static func count(_ value: Any?) throws -> Int {
        guard let value, !(value is NSNull) else { return 0 }
        guard let number = JSONValue.int(value), number >= 0 else {
            throw LoaderError.message("Contador de consumo invalido.")
        }
        return number
    }

    static func sum(_ values: [Int]) throws -> Int {
        try values.reduce(0) { current, value in
            let sum = current.addingReportingOverflow(value)
            guard !sum.overflow else { throw LoaderError.message("Contador de consumo excede o limite.") }
            return sum.partialValue
        }
    }

    static func date(_ value: String?) -> Date? {
        guard let value, let number = Double(value), number.isFinite, number > 0 else { return nil }
        return JSONValue.date(number)
    }
}

enum OpenCodeLoader {
    static func load(
        root: URL = ToolID.dataHome()
            .appendingPathComponent("opencode"),
        historicalEvents: [TokenEvent] = []
    ) throws -> [TokenEvent] {
        guard FileManager.default.fileExists(atPath: root.path) else { return [] }
        let databases = try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
            .filter { UsageSources.accepts($0, tool: .opencode, in: root) }
            .sorted {
                let left = $0.lastPathComponent
                let right = $1.lastPathComponent
                return (left == "opencode.db" ? 0 : 1, left) < (right == "opencode.db" ? 0 : 1, right)
            }
        var collected = CollectedUsage()
        for database in databases {
            do {
                // No proprio banco, numa transacao de leitura; copia integral so como reserva.
                try SQLite.withSnapshot(of: database, onlyWAL: true) { session in
                    try collected.readDatabase(session, source: database)
                }
            } catch {
                // O contrato publico nao informa sucesso parcial; a falha deve ser explicita.
                throw LoaderError.message(
                    "OpenCode: falha na fonte \(database.lastPathComponent); importacao incompleta. "
                        + error.localizedDescription
                )
            }
        }
        try collected.readLegacy(root)
        return try collected.reconcile(historicalEvents: historicalEvents)
    }

    private struct CollectedUsage {
        var events: [TokenEvent] = []
        var seen: [String: TokenEvent] = [:]
        var covered = Set<String>()
        var aggregates: [String: [String: String]] = [:]

        mutating func readDatabase(_ snapshot: SQLite.ReadSession, source: URL) throws {
            let columns = try DatabaseUsage.columns(snapshot, table: "message")
            if !columns.isEmpty {
                guard columns.isSuperset(of: ["id", "session_id", "data"]) else {
                    throw LoaderError.message("Schema de message nao suportado.")
                }
                try readMessages(snapshot, source: source)
            }
            let sessionColumns = try DatabaseUsage.columns(snapshot, table: "session")
            if sessionColumns.isSuperset(of: ["id", "tokens_input", "tokens_output", "time_updated"]) {
                let fields = [
                    "id", "model", "time_updated", "tokens_input", "tokens_output", "tokens_reasoning",
                    "tokens_cache_read", "tokens_cache_write", "cost"
                ]
                let select = fields.map { sessionColumns.contains($0) ? $0 : "NULL AS \($0)" }.joined(
                    separator: ",")
                for row in try SQLite.query(snapshot, sql: "SELECT \(select) FROM session")
                where aggregates[row["id"] ?? ""] == nil {
                    var aggregate = row
                    aggregate["_source_path"] = source.path
                    aggregates[row["id"] ?? ""] = aggregate
                }
            } else if columns.isEmpty {
                throw LoaderError.message("Schema OpenCode nao suportado.")
            }
        }

        mutating func readMessages(_ snapshot: SQLite.ReadSession, source: URL) throws {
            try SQLite.forEachRow(snapshot, sql: "SELECT id,session_id,data FROM message") { row in
                guard let raw = row["data"], let data = raw.data(using: .utf8),
                    let object = JSONValue.object(JSONValue.parse(data))
                else {
                    throw LoaderError.message("Mensagem OpenCode com JSON invalido.")
                }
                guard var event = try event(object) else { return }
                event.sourceEventID = row["id"]
                event.metadata?.sessionID = row["session_id"]
                event.metadata?.sourcePath = source.path
                covered.insert(row["session_id"] ?? "")
                guard let id = event.sourceEventID, !id.isEmpty else {
                    throw LoaderError.message("OpenCode: mensagem com consumo sem ID.")
                }
                if let earlier = seen[id] {
                    _ = try ExtraJSONLLoader.uniqueEvents([earlier, event])
                } else {
                    seen[id] = event; events.append(event)
                }
            }
        }

        mutating func readLegacy(_ root: URL) throws {
            for file in try FileWalker.filesChecked(
                in: root.appendingPathComponent("storage/message"), extensions: ["json"]) {
                guard UsageSources.accepts(file, tool: .opencode, in: root) else { continue }
                let object = try JSONSerialization.jsonObject(with: Data(contentsOf: file))
                guard let message = JSONValue.object(object) else {
                    throw LoaderError.message("Mensagem legada OpenCode invalida.")
                }
                guard var event = try event(message) else { continue }
                event.sourceEventID = JSONValue.string(message["id"])
                event.metadata?.sourcePath = file.path
                covered.insert(JSONValue.string(message["sessionID"]) ?? "")
                let id = event.sourceEventID ?? file.path
                if let earlier = seen[id] {
                    _ = try ExtraJSONLLoader.uniqueEvents([earlier, event])
                } else {
                    seen[id] = event; events.append(event)
                }
            }
        }

        mutating func reconcile(historicalEvents: [TokenEvent]) throws -> [TokenEvent] {
            var count = 0
            let details = UsageMetadataCapture.reconciliationEvents(
                current: events,
                historical: historicalEvents.filter { $0.tool == .opencode && $0.metadata?.timePrecision == "event" })
            let groups = Dictionary(grouping: details, by: { $0.metadata?.sessionID ?? "" })
            // Posicoes por sessao montadas uma vez (antes: todos os eventos varridos a cada sessao). Os
            // eventos acrescentados no laco sao da propria sessao, ja tratada, e nao deslocam as posicoes.
            let positions = Dictionary(grouping: events.indices, by: { events[$0].metadata?.sessionID })
            for (id, row) in aggregates
            where try reconcileAggregate(id, row: row, groups: groups, positions: positions[Optional(id)] ?? []) {
                count += 1
            }
            let aggregateDescription =
                "agregados por sessao atribuidos a time_updated; horarios de chamadas indisponiveis."
            if count > 0 {
                AppLog.loader.notice(
                    "OpenCode: \(count, privacy: .public) \(aggregateDescription, privacy: .public)"
                )
            }
            return events
        }
        private mutating func reconcileAggregate(
            _ id: String, row: [String: String], groups: [String: [TokenEvent]], positions: [Int]
        ) throws -> Bool {

            let cache = try DatabaseUsage.sum([
                DatabaseUsage.count(row["tokens_cache_read"]), DatabaseUsage.count(row["tokens_cache_write"])
            ])
            let input = try DatabaseUsage.sum([DatabaseUsage.count(row["tokens_input"]), cache])
            let output = try completion(row["tokens_output"], reasoning: row["tokens_reasoning"])
            let total = try DatabaseUsage.sum([input, output])
            guard total > 0 else { return false }
            guard let date = DatabaseUsage.date(row["time_updated"]) else {
                throw LoaderError.message("Agregado OpenCode sem data valida.")
            }
            // A identidade ja gravada usou o modelo COMO ESTAVA na fonte (o objeto JSON inteiro, quando era o
            // caso); so o evento novo usa o nome extraido (`id`). Por isso o fingerprint antigo parte do bruto.
            let rawModel = row["model"] ?? ""
            let originalFingerprint = try UsageIdentity.fingerprint(
                TokenEvent(
                    date: date, tool: .opencode, model: ModelNameCheck.name(fromRaw: rawModel),
                    input: input, output: output, cache: cache, total: total),
                normalizedModel: Aggregation.identityModel(rawModel))
            let measured = (groups[id] ?? []).filter { $0.date <= date }
            let indices = positions.filter { events[$0].date <= date }
            let usedInput = try DatabaseUsage.sum(measured.map(\.input))
            let usedOutput = try DatabaseUsage.sum(measured.map(\.output))
            let usedCache = try DatabaseUsage.sum(measured.map(\.cache))
            let usedTotal = try DatabaseUsage.sum(measured.map(\.total))
            guard input >= usedInput, output >= usedOutput, cache >= usedCache, total >= usedTotal else {
                AppLog.loader.error("OpenCode: agregado menor que mensagens; residual nao reconciliavel.")
                return false
            }
            guard total > usedTotal else {
                if let index = indices.first {
                    events[index].metadata?.supersededSourceEventIDs = ["session:\(id)"]
                    let fingerprints = events[index].metadata?.supersededLegacyFingerprints ?? []
                    events[index].metadata?.supersededLegacyFingerprints = fingerprints + [originalFingerprint]
                }
                return false
            }
            let metadata = try aggregateMetadata(
                row: row, measured: measured, id: id,
                originalFingerprint: originalFingerprint)
            events.append(
                TokenEvent(
                    date: date, tool: .opencode, model: ModelNameCheck.name(fromRaw: row["model"] ?? ""),
                    input: input - usedInput, output: output - usedOutput, cache: cache - usedCache,
                    total: total - usedTotal,
                    sourceEventID: "session:\(id)", metadata: metadata))
            return true
        }

        private func aggregateMetadata(
            row: [String: String], measured: [TokenEvent], id: String, originalFingerprint: String
        ) throws -> UsageMetadata {
            var metadata = try UsageMetadataCapture.capture(
                usage: row.filter { $0.key.hasPrefix("tokens_") || $0.key == "cost" },
                record: row, model: ModelNameCheck.name(fromRaw: row["model"] ?? ""),
                precision: "session", dateField: "time_updated")
            if !measured.isEmpty { metadata.supersededLegacyFingerprints = [originalFingerprint] }
            metadata.reconciledResidual = !measured.isEmpty
            metadata.sessionID = id
            metadata.sourcePath = row["_source_path"]
            metadata.reasoningTokens = try row["tokens_reasoning"].map { try DatabaseUsage.count($0) }
            metadata.cacheReadTokens = try row["tokens_cache_read"].map { try DatabaseUsage.count($0) }
            metadata.cacheWriteTokens = try row["tokens_cache_write"].map { try DatabaseUsage.count($0) }
            for field in [
                \UsageMetadata.reasoningTokens, \UsageMetadata.cacheReadTokens, \UsageMetadata.cacheWriteTokens
            ] {
                if let value = metadata[keyPath: field] {
                    let used = try DatabaseUsage.sum(measured.compactMap { $0.metadata?[keyPath: field] })
                    metadata[keyPath: field] = value >= used ? value - used : nil
                }
            }
            return metadata
        }

    }

    static func event(_ object: [String: Any]) throws -> TokenEvent? {
        let tokens = JSONValue.object(object["tokens"]) ?? [:]
        let cached = JSONValue.object(tokens["cache"]) ?? [:]
        let cache = try DatabaseUsage.sum([DatabaseUsage.count(cached["read"]), DatabaseUsage.count(cached["write"])])
        let input = try DatabaseUsage.sum([DatabaseUsage.count(tokens["input"]), cache])
        let output = try completion(tokens["output"], reasoning: tokens["reasoning"])
        let explicitTotal = tokens["total"] is NSNull ? nil : tokens["total"]
        let total = try explicitTotal.map { try DatabaseUsage.count($0) } ?? DatabaseUsage.sum([input, output])
        guard total > 0 else { return nil }
        let time = JSONValue.object(object["time"])
        guard let date = JSONValue.date(time?["created"] ?? object["time"]), date.timeIntervalSince1970 > 0 else {
            throw LoaderError.message("Mensagem OpenCode com consumo sem data valida.")
        }
        return TokenEvent(
            date: date, tool: .opencode,
            model: JSONValue.string(object["modelID"]) ?? JSONValue.string(object["model"]) ?? "",
            input: input, output: output, cache: cache, total: total,
            provider: JSONValue.string(object["providerID"]) ?? JSONValue.string(object["provider"]),
            sourceEventID: JSONValue.string(object["id"]),
            metadata: try UsageMetadataCapture.capture(
                usage: tokens, record: object,
                model: JSONValue.string(object["modelID"]) ?? JSONValue.string(object["model"]) ?? "",
                dateField: "time.created"))
    }

    // getUsage separa reasoning de output; OUT completo recompoe ambos sem clamp.
    private static func completion(_ value: Any?, reasoning: Any?) throws -> Int {
        let signed: Int
        if let value, !(value is NSNull) {
            guard let parsed = JSONValue.int(value) else {
                throw LoaderError.message("OpenCode: contador output invalido.")
            }
            signed = parsed
        } else {
            signed = 0
        }
        let output = try DatabaseUsage.sum([signed, DatabaseUsage.count(reasoning)])
        guard output >= 0 else {
            throw LoaderError.message("OpenCode: soma output + reasoning negativa.")
        }
        return output
    }
}
