import Foundation

/// Eventos por chamada no session-store.db; shutdowns e data.db reconciliam
/// historico sem eventos detalhados, sem repetir cache ou raciocinio.
enum CopilotLoader {
    private struct Record {
        let session: String
        let event: TokenEvent
        let start: Date?
    }

    static func load(directory: URL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent(".copilot")) throws -> (events: [TokenEvent], detail: String) {
        try load(roots: [directory])
    }

    static func load(database: URL) throws -> (events: [TokenEvent], detail: String) {
        try load(roots: [database])
    }

    static func load(roots: [URL]) throws -> (events: [TokenEvent], detail: String) {
        let files = try sourceFiles(roots: roots)
        guard !files.isEmpty else { return ([], "Fontes do Copilot ausentes.") }
        var calls: [Record] = []
        var legacy: [Record] = []
        var snapshots: [String: Record] = [:]
        var seen: Set<String> = []
        var warnings: [String] = []
        for file in files where file.pathExtension == "db" {
            try SQLite.withSnapshot(of: file, timeout: .seconds(30)) { snapshot in
                let modernColumns = Set(try SQLite.query(snapshot, sql: "PRAGMA table_info(assistant_usage_events)")
                    .compactMap { $0["name"] })
                let legacyColumns = Set(try SQLite.query(snapshot, sql: "PRAGMA table_info(sessions)")
                    .compactMap { $0["name"] })
                let hasLegacyUsage = legacyColumns.isSuperset(of: [
                    "created_at", "total_input_tokens", "total_output_tokens"
                ])
                guard !modernColumns.isEmpty || hasLegacyUsage else {
                    throw LoaderError.message("Copilot: schema de consumo nao suportado em \(file.lastPathComponent).")
                }
                if !modernColumns.isEmpty {
                    calls += try readCalls(snapshot, columns: modernColumns, seen: &seen, warnings: &warnings)
                }
                if hasLegacyUsage {
                    legacy += try readLegacy(snapshot, columns: legacyColumns, seen: &seen, warnings: &warnings)
                }
            }
        }
        for file in files where file.pathExtension == "jsonl" {
            for (key, snapshot) in try readShutdowns(file, warnings: &warnings)
            where snapshots[key].map({ $0.event.date > snapshot.event.date }) != true {
                snapshots[key] = snapshot
            }
        }
        let events = try reconciled(calls: calls, legacy: legacy, snapshots: snapshots, warnings: &warnings)
        let detail = "Copilot: chamadas detalhadas e historico reconciliado por sessao/segmento."
            + (warnings.isEmpty ? "" : " \(warnings.count) aviso(s): \(Set(warnings).sorted().joined(separator: " "))")
        if !warnings.isEmpty { AppLog.loader.error("\(detail, privacy: .public)") }
        return (events, detail)
    }

    private static func reconciled(
        calls: [Record], legacy: [Record], snapshots: [String: Record], warnings: inout [String]
    ) throws -> [TokenEvent] {
        var records = calls
        let callsBySession = Dictionary(grouping: calls, by: \.session)
        for snapshot in snapshots.values.sorted(by: { $0.event.date < $1.event.date }) {
            let covered = (callsBySession[snapshot.session] ?? []).filter { record in
                record.event.model == snapshot.event.model && record.event.date <= snapshot.event.date
                    && (snapshot.start.map { record.event.date >= $0 } ?? true)
            }
            if snapshot.start == nil, !(callsBySession[snapshot.session] ?? []).isEmpty {
                warnings.append("Shutdown sem inicio de segmento; chamadas detalhadas preservadas.")
                continue
            }
            if let remaining = try residual(snapshot.event, covered: covered.map(\.event), warnings: &warnings) {
                records.append(Record(session: snapshot.session, event: remaining, start: snapshot.start))
            }
        }
        let coveredBySession = Dictionary(grouping: records, by: \.session)
        for aggregate in legacy {
            if let remaining = try residual(aggregate.event,
                covered: (coveredBySession[aggregate.session] ?? []).map(\.event), warnings: &warnings) {
                records.append(Record(session: aggregate.session, event: remaining, start: nil))
            }
        }
        return records.map(\.event).sorted { $0.date < $1.date }
    }

    private static func sourceFiles(roots: [URL]) throws -> [URL] {
        var files: Set<URL> = []
        for root in roots {
            guard FileManager.default.fileExists(atPath: root.path) else { continue }
            if ["db", "jsonl"].contains(root.pathExtension.lowercased()) {
                if UsageSources.accepts(root, tool: .copilot, in: root) {
                    files.insert(root.resolvingSymlinksInPath())
                }
            } else {
                for file in try FileWalker.filesChecked(in: root, extensions: ["db", "jsonl"])
                where UsageSources.accepts(file, tool: .copilot, in: root) {
                    files.insert(file.resolvingSymlinksInPath())
                }
            }
        }
        return files.sorted { $0.path < $1.path }
    }

    private static func readCalls(
        _ database: URL, columns modernColumns: Set<String>, seen: inout Set<String>, warnings: inout [String]
    ) throws -> [Record] {
        var calls: [Record] = []
        guard modernColumns.isSuperset(of: [
            "id", "session_id", "model", "created_at", "input_tokens", "output_tokens"
        ]) else {
            throw LoaderError.message("Copilot: schema de assistant_usage_events nao suportado.")
        }
        let fields = [
            "id", "session_id", "model", "created_at", "input_tokens", "output_tokens",
            "cache_read_tokens", "cache_write_tokens"
        ]
        let selection = fields.map { modernColumns.contains($0) ? $0 : "NULL AS \($0)" }.joined(separator: ",")
        let sql = "SELECT \(selection) FROM assistant_usage_events ORDER BY created_at, id"
        try SQLite.forEachRow(database, sql: sql) { row in
            guard let id = row["id"], let session = row["session_id"], !session.isEmpty,
                  let date = JSONValue.date(row["created_at"]) else {
                warnings.append("Chamada detalhada sem identidade ou data legivel.")
                return
            }
            guard let input = Int(row["input_tokens"] ?? ""),
                  let output = Int(row["output_tokens"] ?? ""),
                  let cacheRead = Int(row["cache_read_tokens"] ?? "0"),
                  let cacheWrite = Int(row["cache_write_tokens"] ?? "0") else {
                throw LoaderError.message("Copilot: contador detalhado invalido ou fora do limite numerico.")
            }
            guard cacheRead >= 0, cacheWrite >= 0 else {
                throw LoaderError.message("Copilot: componente de cache negativo.")
            }
            if let event = try event(date: date, model: row["model"] ?? "",
                input: input, output: output, cache: sum(cacheRead, cacheWrite)),
               seen.insert("call:\(session):\(id)").inserted {
                calls.append(Record(session: session, event: event, start: nil))
            }
        }
        return calls
    }

    private static func readLegacy(
        _ database: URL, columns legacyColumns: Set<String>, seen: inout Set<String>, warnings: inout [String]
    ) throws -> [Record] {
        var legacy: [Record] = []
        guard legacyColumns.isSuperset(of: ["created_at", "total_input_tokens", "total_output_tokens"]) else {
            throw LoaderError.message("Copilot: schema de sessions nao suportado.")
        }
        let fields = [
            "id", "model", "created_at", "updated_at", "total_input_tokens", "total_output_tokens",
            "total_cached_tokens", "total_reasoning_tokens"
        ]
        let selection = fields.map { legacyColumns.contains($0) ? $0 : "NULL AS \($0)" }.joined(separator: ",")
        try SQLite.forEachRow(database, sql: "SELECT \(selection) FROM sessions") { row in
            guard let date = JSONValue.date(row["created_at"]) ?? JSONValue.date(row["updated_at"]) else {
                warnings.append("Sessao legada sem data legivel.")
                return
            }
            let session = row["id"] ?? "legacy:\(date.timeIntervalSince1970):\(row["model"] ?? "")"
            let cache = try counter(row["total_cached_tokens"])
            let input = try sum(counter(row["total_input_tokens"]), cache)
            let output = try sum(counter(row["total_output_tokens"]), counter(row["total_reasoning_tokens"]))
            if let event = try event(
                date: date, model: row["model"] ?? "", input: input, output: output, cache: cache),
               seen.insert("legacy:\(session)").inserted {
                legacy.append(Record(session: session, event: event, start: nil))
            }
        }
        return legacy
    }

    private static func readShutdowns(_ file: URL, warnings: inout [String]) throws -> [String: Record] {
        var snapshots: [String: Record] = [:]
        var session = file.deletingLastPathComponent().lastPathComponent
        var start: Date?
        try FileWalker.forEachJSONL(in: file) { line in
            guard let data = line.data(using: .utf8), let record = JSONValue.object(JSONValue.parse(data)) else {
                throw LoaderError.message("Copilot: JSON invalido em \(file.lastPathComponent).")
            }
            guard let type = JSONValue.string(record["type"]),
                  let payload = JSONValue.object(record["data"]) else { return }
            if type == "session.start" || type == "session.resume" {
                session = JSONValue.string(payload["sessionId"]) ?? session
                start = JSONValue.date(payload["startTime"]) ?? JSONValue.date(payload["resumeTime"])
                    ?? JSONValue.date(record["timestamp"])
            }
            guard type == "session.shutdown" else { return }
            guard let end = JSONValue.date(record["timestamp"]),
                  let metrics = JSONValue.object(payload["modelMetrics"]) else {
                warnings.append("Shutdown sem data ou metricas legiveis.")
                return
            }
            let segmentStart = start ?? JSONValue.date(payload["sessionStartTime"])
            for (model, value) in metrics {
                guard let metric = JSONValue.object(value),
                      let usage = JSONValue.object(metric["usage"]) else { continue }
                guard let event = try event(date: end, model: model,
                    input: counter(usage["inputTokens"]), output: counter(usage["outputTokens"]),
                    cache: sum(counter(usage["cacheReadTokens"]), counter(usage["cacheWriteTokens"]))) else { continue }
                let key = "\(session):\(segmentStart?.timeIntervalSince1970 ?? end.timeIntervalSince1970):\(model)"
                if snapshots[key].map({ $0.event.date > end }) != true {
                    snapshots[key] = Record(session: session, event: event, start: segmentStart)
                }
            }
        }
        return snapshots
    }

    private static func counter(_ value: Any?) throws -> Int {
        guard let value, !(value is NSNull) else { return 0 }
        let parsed: Int?
        if let text = value as? String {
            parsed = Int(text)
        } else if let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() {
            parsed = Int(number.stringValue) ?? Int(exactly: number.doubleValue)
        } else {
            parsed = nil
        }
        guard let parsed, parsed >= 0 else {
            throw LoaderError.message("Copilot: contador invalido ou fora do limite numerico.")
        }
        return parsed
    }

    private static func event(date: Date, model: String, input: Int, output: Int, cache: Int) throws -> TokenEvent? {
        guard input >= 0, output >= 0, cache >= 0, cache <= input else {
            throw LoaderError.message("Copilot: contadores negativos ou cache maior que IN.")
        }
        let total = try sum(input, output)
        return total > 0 ? TokenEvent(date: date, tool: .copilot, model: model,
            input: input, output: output, cache: cache, total: total) : nil
    }

    private static func sum(_ lhs: Int, _ rhs: Int) throws -> Int {
        let result = lhs.addingReportingOverflow(rhs)
        guard !result.overflow else { throw LoaderError.message("Copilot: contador excede limite numerico.") }
        return result.partialValue
    }

    private static func residual(
        _ aggregate: TokenEvent, covered: [TokenEvent], warnings: inout [String]
    ) throws -> TokenEvent? {
        var input = 0, output = 0, cache = 0
        for event in covered {
            input = try sum(input, event.input)
            output = try sum(output, event.output)
            cache = try sum(cache, event.cache)
        }
        guard aggregate.input >= input, aggregate.output >= output else {
            warnings.append("Acumulado menor que chamadas detalhadas; consumo detalhado preservado.")
            return nil
        }
        let remainingInput = aggregate.input - input
        let remainingOutput = aggregate.output - output
        let remainingCache = aggregate.cache - cache
        if remainingCache < 0 || remainingCache > remainingInput {
            warnings.append("Cache acumulado incoerente com chamadas detalhadas.")
        }
        return try event(date: aggregate.date, model: aggregate.model, input: remainingInput,
            output: remainingOutput, cache: min(remainingInput, max(0, remainingCache)))
    }
}
