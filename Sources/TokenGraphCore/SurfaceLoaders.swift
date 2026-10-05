import Foundation

private struct SurfaceRecordID: Hashable {
    let session: String
    let record: String
}

private enum SurfaceRecords {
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
    // Qwen 0.23 tokenUsageService grava uma linha por resposta de API, com ID
    // proprio e modelo efetivo. Chats gravam o modelo da conversa e podem omitir
    // chamadas auxiliares. Escolher uma fonte por sessao, sem comparar timestamps.
    static func load(
        root: URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".qwen"), historicalEvents: [TokenEvent] = []
    ) throws -> [TokenEvent] {
        var events: [TokenEvent] = []
        var usageSessions = Set<String>()
        var incompleteSessions = Set<String>()
        var seen = Set<SurfaceRecordID>()
        let usageRoot = root.appendingPathComponent("usage")
        let files = try FileWalker.filesChecked(in: usageRoot, extensions: ["jsonl"])
        for file in files.sorted(by: { $0.path < $1.path }) {
            guard UsageSources.accepts(file, tool: .qwen, in: root) else { continue }
            try SurfaceRecords.read(file) { object in
                guard let session = JSONValue.string(object["sessionId"]) else {
                    throw LoaderError.message("Qwen: registro API sem sessionId valido.")
                }
                guard JSONValue.int(object["schemaVersion"]) == 1,
                      let id = JSONValue.string(object["id"]) else {
                    incompleteSessions.insert(session)
                    return
                }
                guard let input = JSONValue.int(object["inputTokens"]), input >= 0,
                      let output = JSONValue.int(object["outputTokens"]), output >= 0,
                      let total = JSONValue.int(object["totalTokens"]), total >= 0 else {
                    throw LoaderError.message("Qwen: contagem de tokens invalida.")
                }
                guard total > 0 || (input == 0 && output == 0) else {
                    throw LoaderError.message("Qwen: TOTAL zero com IN/OUT positivos.")
                }
                var event = try TokenExtractor.checkedEvent(tool: .qwen, object: object)
                guard event != nil || (total == 0 && TokenExtractor.date(from: object) != nil) else {
                    incompleteSessions.insert(session)
                    return
                }
                event?.sourceEventID = "\(session):\(id)"
                event?.metadata?.sourcePath = file.path
                usageSessions.insert(session)
                if let event, seen.insert(SurfaceRecordID(session: session, record: id)).inserted {
                    events.append(event)
                }
            }
        }
        guard usageSessions.isDisjoint(with: incompleteSessions) else {
            throw LoaderError.message(
                "Qwen: cobertura API parcial por sessao; registros sem data, ID ou schema suportado. "
                    + "Importacao interrompida antes de suprimir chats, sem mesclar fontes."
            )
        }
        var recordSessions = try readUsageRecord(root, usageSessions: usageSessions, events: &events, historicalEvents: historicalEvents)
        recordSessions.formUnion(usageSessions)
        try readChats(root, usageSessions: recordSessions, seen: &seen, events: &events)
        return events.sorted { $0.date < $1.date }
    }

    /// usage_record.jsonl (versoes novas do CLI): uma linha por sessao com o
    /// consumo agregado por modelo. totalTokens = input + output (input ja
    /// inclui cache; thoughtsTokens e informativo, somar duplicaria). Sessoes
    /// cobertas pelos registros de API ficam de fora (a API e por resposta e
    /// prevalece).
    private static func readUsageRecord(
        _ root: URL, usageSessions: Set<String>, events: inout [TokenEvent], historicalEvents: [TokenEvent]
    ) throws -> Set<String> {
        var covered = Set<String>()
        let details = UsageMetadataCapture.reconciliationEvents(current: events,
            historical: historicalEvents.filter { $0.tool == .qwen && $0.metadata?.timePrecision == "event" })
        let detailedGroups = Dictionary(grouping: details) { event in
            SurfaceRecordID(session: event.metadata?.sessionID ?? "", record: event.model)
        }
        var aggregatePositions: [String: Int] = [:]
        let record = root.appendingPathComponent("usage_record.jsonl")
        guard FileManager.default.fileExists(atPath: record.path) else { return covered }
        try SurfaceRecords.read(record) { object in
            guard JSONValue.int(object["version"]) == 1,
                  let session = JSONValue.string(object["sessionId"]),
                  let timestamp = JSONValue.int(object["timestamp"]), timestamp > 0,
                  let models = JSONValue.object(object["models"]) else {
                throw LoaderError.message("Qwen: registro de uso da sessao com schema invalido.")
            }
            if usageSessions.contains(session) {
                AppLog.loader.notice("Qwen: agregado e API da mesma sessao; reconciliacao por modelo e contadores.")
            }
            for (model, raw) in models {
                guard let totals = JSONValue.object(raw) else { continue }
                let input = try DatabaseUsage.count(totals["inputTokens"])
                let output = try DatabaseUsage.count(totals["outputTokens"])
                let cache = try DatabaseUsage.count(totals["cachedTokens"])
                let total = try DatabaseUsage.count(totals["totalTokens"])
                guard input >= 0, output >= 0, total >= 0, cache >= 0 else {
                    throw LoaderError.message("Qwen: contagem de tokens invalida no registro da sessao.")
                }
                guard total > 0 else { continue }
                guard total == (try DatabaseUsage.sum([input, output])) else {
                    throw LoaderError.message(
                        "Qwen: TOTAL diverge de IN + OUT no registro da sessao."
                    )
                }
                let date = Date(timeIntervalSince1970: Double(timestamp) / 1000)
                let aggregateID = "session:\(session):\(model)"
                let originalFingerprint = try UsageIdentity.fingerprint(TokenEvent(date: date, tool: .qwen,
                    model: model, input: input, output: output, cache: cache, total: total))
                let detailed = (detailedGroups[SurfaceRecordID(session: session, record: model)] ?? []).filter { $0.metadata?.timePrecision == "event" && $0.date <= date }
                let indices = events.indices.filter { events[$0].metadata?.sessionID == session && events[$0].model == model && events[$0].date <= date }
                let usedInput = try DatabaseUsage.sum(detailed.map(\.input))
                let usedOutput = try DatabaseUsage.sum(detailed.map(\.output))
                let usedCache = try DatabaseUsage.sum(detailed.map(\.cache))
                let usedTotal = try DatabaseUsage.sum(detailed.map(\.total))
                guard input >= usedInput, output >= usedOutput, cache >= usedCache, total >= usedTotal else {
                    throw LoaderError.message("Qwen: agregado menor que API; cobertura parcial nao reconciliavel.")
                }
                if total == usedTotal {
                    if let index = indices.first {
                        events[index].metadata?.supersededSourceEventIDs = [aggregateID]
                        let fingerprints = events[index].metadata?.supersededLegacyFingerprints ?? []
                        events[index].metadata?.supersededLegacyFingerprints = fingerprints + [originalFingerprint]
                    }
                    covered.insert(session)
                    continue
                }
                var metadata = try UsageMetadataCapture.capture(usage: totals, record: object, model: model, source: record, precision: "session")
                metadata.sessionID = session
                metadata.reconciledResidual = !detailed.isEmpty
                if !detailed.isEmpty { metadata.supersededLegacyFingerprints = [originalFingerprint] }
                let residual = TokenEvent(date: date, tool: .qwen, model: model,
                    input: input - usedInput, output: output - usedOutput, cache: cache - usedCache, total: total - usedTotal,
                    sourceEventID: aggregateID, metadata: metadata)
                if let index = aggregatePositions[aggregateID] {
                    if events[index].date <= date { events[index] = residual }
                } else {
                    aggregatePositions[aggregateID] = events.count
                    events.append(residual)
                }
                covered.insert(session)
            }
        }
        return covered
    }

    private static func readChats(
        _ root: URL, usageSessions: Set<String>, seen: inout Set<SurfaceRecordID>, events: inout [TokenEvent]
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
                      var event = try TokenExtractor.checkedEvent(tool: .qwen, object: object) else { return }
                event.sourceEventID = "chat:\(session):\(id)"
                event.metadata?.sourcePath = file.path
                if seen.insert(SurfaceRecordID(session: session, record: id)).inserted { events.append(event) }
            }
        }
    }

}

enum GrokLoader {
    // turn_completed.usage e o acumulado do prompt (inclui chamadas de subagentes),
    // nao um incremento por chunk nem o acumulado da sessao. IN ja inclui cache.
    static func load(
        root: URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".grok/sessions")
    ) throws -> [TokenEvent] {
        var prompts: [SurfaceRecordID: (date: Date, events: [TokenEvent])] = [:]
        for file in try FileWalker.filesChecked(in: root, extensions: ["jsonl"]).sorted(by: { $0.path < $1.path }) {
            guard UsageSources.accepts(file, tool: .grok, in: root) else { continue }
            try SurfaceRecords.read(file) { object in
                guard JSONValue.string(object["method"]) == "_x.ai/session/update",
                      let params = JSONValue.object(object["params"]),
                      let session = JSONValue.string(params["sessionId"]),
                      let update = JSONValue.object(params["update"]),
                      JSONValue.string(update["sessionUpdate"]) == "turn_completed",
                      let prompt = JSONValue.string(update["prompt_id"]),
                      let usage = JSONValue.object(update["usage"]),
                      let date = TokenExtractor.date(from: object) else { return }
                let events = try events(usage: usage, date: date).map { value in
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

    static func events(usage: [String: Any], date: Date) throws -> [TokenEvent] {
        let aggregate = try event(usage: usage, model: "", date: date)
        guard aggregate.total > 0 else { return [] }
        guard let models = JSONValue.object(usage["modelUsage"]), !models.isEmpty else { return [aggregate] }
        var events: [TokenEvent] = []
        var totals = (input: 0, output: 0, cache: 0, total: 0)
        for model in models.keys.sorted() {
            guard let counts = JSONValue.object(models[model]) else { return [aggregate] }
            let row: TokenEvent
            do {
                row = try event(usage: counts, model: model, date: date)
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

    private static func event(usage: [String: Any], model: String, date: Date) throws -> TokenEvent {
        guard let input = JSONValue.int(usage["inputTokens"]), input >= 0,
              let output = JSONValue.int(usage["outputTokens"]), output >= 0,
              let total = JSONValue.int(usage["totalTokens"]), total >= 0 else {
            throw LoaderError.message("Grok: contagem de tokens invalida.")
        }
        let read = try DatabaseUsage.count(usage["cachedReadTokens"])
        let write = try DatabaseUsage.count(usage["cacheCreationTokens"])
        let cache = read.addingReportingOverflow(write)
        let sum = input.addingReportingOverflow(output)
        guard read >= 0, write >= 0, !cache.overflow, !sum.overflow,
              cache.partialValue <= input, total == sum.partialValue else {
            throw LoaderError.message("Grok: totais de tokens inconsistentes.")
        }
        return TokenEvent(date: date, tool: .grok, model: model, input: input, output: output,
                          cache: cache.partialValue, total: total,
                          metadata: try UsageMetadataCapture.capture(usage: usage, model: model, precision: "prompt"))
    }
}
