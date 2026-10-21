import Foundation

struct SurfaceRecordID: Hashable {
    let session: String
    let record: String
}

enum SurfaceRecords {
    static func read(_ file: URL, _ body: ([String: Any]) throws -> Void) throws {
        do {
            try FileWalker.forEachJSONL(in: file) { line in
                let value = try JSONSerialization.jsonObject(with: Data(line.utf8))
                if let object = JSONValue.object(value) { try body(object) }
            }
        } catch let error as LoaderError {
            throw LoaderError.message("\(file.path): \(error.localizedDescription)")
        } catch {
            throw ExtraJSONLLoader.FileError(file: file, underlying: error)
        }
    }
}

enum QwenLoader {
    /// 1: sessao retomada soma o resto de cada execucao do `usage_record.jsonl`.
    static let readerVersion = 1
    // Qwen 0.23 tokenUsageService grava uma linha por resposta de API, com ID
    // proprio e modelo efetivo. Chats gravam o modelo da conversa e podem omitir
    // chamadas auxiliares. Escolher uma fonte por sessao, sem comparar timestamps.
    static func load(
        root: URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".qwen"),
        historicalEvents: [TokenEvent] = []
    ) throws -> [TokenEvent] {
        var events: [TokenEvent] = []
        var usageSessions = Set<String>()
        var incompleteSessions = Set<String>()
        var seen: [SurfaceRecordID: TokenEvent] = [:]
        let usageRoot = root.appendingPathComponent("usage")
        let files = try FileWalker.filesChecked(in: usageRoot, extensions: ["jsonl"])
        for file in files.sorted(by: { $0.path < $1.path }) {
            guard UsageSources.accepts(file, tool: .qwen, in: root) else { continue }
            try SurfaceRecords.read(file) { object in
                guard let session = JSONValue.string(object["sessionId"]) else {
                    throw LoaderError.message("Qwen: registro API sem sessionId valido.")
                }
                guard JSONValue.int(object["schemaVersion"]) == 1,
                    let id = JSONValue.string(object["id"])
                else {
                    incompleteSessions.insert(session)
                    return
                }
                let total = try totalTokens(object)
                var event = try TokenExtractor.checkedEvent(tool: .qwen, object: object)
                guard event != nil || (total == 0 && TokenExtractor.date(from: object) != nil) else {
                    incompleteSessions.insert(session)
                    return
                }
                event?.sourceEventID = "\(session):\(id)"
                event?.metadata?.sourcePath = file.path
                usageSessions.insert(session)
                guard let event else { return }
                let key = SurfaceRecordID(session: session, record: id)
                if let earlier = seen[key] { try UsageIdentity.validateCopies(earlier, event) } else {
                    seen[key] = event; events.append(event)
                }
            }
        }
        guard usageSessions.isDisjoint(with: incompleteSessions) else {
            throw LoaderError.message(
                "Qwen: cobertura API parcial por sessao; registros sem data, ID ou schema suportado. "
                    + "Importacao interrompida antes de suprimir chats, sem mesclar fontes."
            )
        }
        var recordSessions = try readUsageRecord(
            root, usageSessions: usageSessions, events: &events, historicalEvents: historicalEvents)
        recordSessions.formUnion(usageSessions)
        try readChats(root, usageSessions: recordSessions, seen: &seen, events: &events)
        return events.sorted { $0.date < $1.date }
    }

    private static func totalTokens(_ object: [String: Any]) throws -> Int {
        guard let input = JSONValue.int(object["inputTokens"]), input >= 0,
            let output = JSONValue.int(object["outputTokens"]), output >= 0,
            let total = JSONValue.int(object["totalTokens"]), total >= 0
        else {
            throw LoaderError.message("Qwen: contagem de tokens invalida.")
        }
        guard total > 0 || (input == 0 && output == 0) else {
            throw LoaderError.message("Qwen: TOTAL zero com IN/OUT positivos.")
        }
        return total
    }

    /// usage_record.jsonl (versoes novas do CLI): uma linha por sessao com o
    /// consumo agregado por modelo. totalTokens = input + output (input ja
    /// inclui cache; thoughtsTokens e informativo, somar duplicaria). Sessoes
    /// cobertas pelos registros de API ficam de fora (a API e por resposta e
    /// prevalece).
    private static func readChats(
        _ root: URL, usageSessions: Set<String>, seen: inout [SurfaceRecordID: TokenEvent], events: inout [TokenEvent]
    ) throws {
        seen.removeAll(keepingCapacity: true)
        let projects = root.appendingPathComponent("projects")
        for file in try FileWalker.filesChecked(in: projects, extensions: ["jsonl"]).sorted(by: { $0.path < $1.path }) {
            guard UsageSources.accepts(file, tool: .qwen, in: root) else { continue }
            try SurfaceRecords.read(file) { object in
                guard JSONValue.string(object["type"]) == "assistant",
                    let session = JSONValue.string(object["sessionId"]), !usageSessions.contains(session),
                    let id = JSONValue.string(object["uuid"]),
                    JSONValue.object(object["usageMetadata"]) != nil,
                    var event = try TokenExtractor.checkedEvent(tool: .qwen, object: object)
                else { return }
                event.sourceEventID = "chat:\(session):\(id)"
                event.metadata?.sourcePath = file.path
                let key = SurfaceRecordID(session: session, record: id)
                if let earlier = seen[key] { try UsageIdentity.validateCopies(earlier, event) } else {
                    seen[key] = event; events.append(event)
                }
            }
        }
    }

}

enum GrokLoader {
    /// 1: grava o `session_kind` do `summary.json` (origem: Grok headless).
    static let readerVersion = 1

    // turn_completed.usage e o acumulado do prompt (inclui chamadas de subagentes),
    // nao um incremento por chunk nem o acumulado da sessao. IN ja inclui cache.
    static func load(
        root: URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".grok/sessions")
    ) throws -> [TokenEvent] {
        var prompts: [SurfaceRecordID: (date: Date, events: [TokenEvent])] = [:]
        for file in try FileWalker.filesChecked(in: root, extensions: ["jsonl"]).sorted(by: { $0.path < $1.path }) {
            guard UsageSources.accepts(file, tool: .grok, in: root) else { continue }
            let record = try sessionRecord(beside: file)
            try SurfaceRecords.read(file) { object in
                guard JSONValue.string(object["method"]) == "_x.ai/session/update",
                    let params = JSONValue.object(object["params"]),
                    let session = JSONValue.string(params["sessionId"]),
                    let update = JSONValue.object(params["update"]),
                    JSONValue.string(update["sessionUpdate"]) == "turn_completed",
                    let prompt = JSONValue.string(update["prompt_id"]),
                    let usage = JSONValue.object(update["usage"]),
                    let date = TokenExtractor.date(from: object)
                else { return }
                let events = try events(usage: usage, date: date, record: record).map { value in
                    var event = value
                    event.sourceEventID = "\(session):\(prompt):\(event.model)"
                    event.metadata?.sessionID = session
                    event.metadata?.turnID = prompt
                    event.metadata?.sourcePath = file.path
                    return event
                }
                // Um snapshot final substitui repeticoes do mesmo prompt. Nao
                // subtrair prompts distintos nem inventar horarios por chamada.
                let key = SurfaceRecordID(session: session, record: prompt)
                if let previous = prompts[key], previous.date > date { return }
                prompts[key] = (date, events)
            }
        }
        return prompts.values.flatMap { $0.events }.sorted { $0.date < $1.date }
    }

    /// Tipo da sessao (`headless`, `subagent`...) gravado no `summary.json` ao lado do
    /// `updates.jsonl`: e a prova de execucao sem a pessoa na tela (`UsageOrigin`).
    /// Resumo ausente e normal (sessoes antigas); resumo que existe e nao abre, ou nao e JSON, e erro
    /// de leitura: a recarga preserva os dados anteriores e registra o erro, em vez de classificar
    /// o consumo como uso direto em silencio.
    static func sessionRecord(beside file: URL) throws -> [String: Any] {
        let summary = file.deletingLastPathComponent().appendingPathComponent("summary.json")
        guard FileManager.default.fileExists(atPath: summary.path) else { return [:] }
        let data = try Data(contentsOf: summary)
        guard let object = JSONValue.parse(data).flatMap(JSONValue.object) else {
            throw LoaderError.message("Grok: resumo da sessao ilegivel em \(summary.path).")
        }
        guard let kind = JSONValue.string(object["session_kind"]) else { return [:] }
        return ["session_kind": kind]
    }

    static func events(usage: [String: Any], date: Date, record: [String: Any] = [:]) throws -> [TokenEvent] {
        let aggregate = try event(usage: usage, model: "", date: date, record: record)
        guard aggregate.total > 0 else { return [] }
        guard let models = JSONValue.object(usage["modelUsage"]), !models.isEmpty else { return [aggregate] }
        var events: [TokenEvent] = []
        var totals = (input: 0, output: 0, cache: 0, total: 0)
        for model in models.keys.sorted() {
            guard let counts = JSONValue.object(models[model]) else { return [aggregate] }
            let row: TokenEvent
            do {
                row = try event(usage: counts, model: model, date: date, record: record)
            } catch {
                AppLog.loader.notice("Grok: contagem por modelo invalida; preservado total do prompt sem modelo.")
                return [aggregate]
            }
            let input = totals.input.addingReportingOverflow(row.input)
            let output = totals.output.addingReportingOverflow(row.output)
            let cache = totals.cache.addingReportingOverflow(row.cache)
            let total = totals.total.addingReportingOverflow(row.total)
            guard !input.overflow, !output.overflow, !cache.overflow, !total.overflow else {
                AppLog.loader.notice("Grok: soma por modelo fora do limite; preservado total do prompt sem modelo.")
                return [aggregate]
            }
            totals = (input.partialValue, output.partialValue, cache.partialValue, total.partialValue)
            if row.total > 0 { events.append(row) }
        }
        // Breakdown ausente/incompleto nao autoriza atribuir o total ao ultimo
        // modelo nem somar novamente a linha agregada.
        guard totals == (aggregate.input, aggregate.output, aggregate.cache, aggregate.total) else {
            return [aggregate]
        }
        return events
    }

    private static func event(
        usage: [String: Any], model: String, date: Date, record: [String: Any] = [:]
    ) throws -> TokenEvent {
        guard let input = JSONValue.int(usage["inputTokens"]), input >= 0,
            let output = JSONValue.int(usage["outputTokens"]), output >= 0,
            let total = JSONValue.int(usage["totalTokens"]), total >= 0
        else {
            throw LoaderError.message("Grok: contagem de tokens invalida.")
        }
        let read = try DatabaseUsage.count(usage["cachedReadTokens"])
        let write = try DatabaseUsage.count(usage["cacheCreationTokens"])
        let cache = read.addingReportingOverflow(write)
        let sum = input.addingReportingOverflow(output)
        guard read >= 0, write >= 0, !cache.overflow, !sum.overflow,
            cache.partialValue <= input, total == sum.partialValue
        else {
            throw LoaderError.message("Grok: totais de tokens inconsistentes.")
        }
        return TokenEvent(
            date: date, tool: .grok, model: model, input: input, output: output,
            cache: cache.partialValue, total: total,
            metadata: try UsageMetadataCapture.capture(usage: usage, record: record, model: model, precision: "prompt"))
    }
}
