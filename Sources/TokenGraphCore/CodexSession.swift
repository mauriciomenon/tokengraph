import Foundation

struct PendingResponse {
    let id: String
    let usage: CodexUsage
    let cumulative: CodexUsage?
}

struct CodexSession {
    var events: [TokenEvent] = []
    var previous: CodexUsage?
    var currentModel = ""
    var responses: [String: TokenEvent] = [:]
    var pending: [PendingResponse] = []
    var lastLegacy: (index: Int, cumulative: CodexUsage)?
    /// Acumulados vistos em cada tipo de registro. Sao contadores diferentes: depois de uma
    /// compactacao o da resposta (`thread_token_usage`) fica acima do do `token_count`, e
    /// compara-los entre si fazia cada chamada parecer uma volta atras.
    var observedCumulative: CodexUsage?
    var observedThread: CodexUsage?
    var sessionID: String?
    var selectedModel: String?
    var selectedContext: [String: Any] = [:]
    var sessionContext: [String: Any] = [:]
    let sourcePath: String
    var legacyOccurrences: [Double: Int] = [:]
    /// Identidades dos registros de uso copiados do pai (ver `discardReplayed`).
    var replayedIDs: [String] = []
    private var sawMeta = false
    private var childStart: Date?
    /// Sessao filha (fork ou subagente) grava no inicio uma copia do historico do
    /// pai, com todos os horarios reescritos para o instante da criacao. Chamada
    /// de modelo real leva mais que isso para terminar.
    static let replayWindow: TimeInterval = 1

    /// O primeiro `session_meta` aponta o pai: bifurcacao ou subagente gerado.
    private static func isChild(_ meta: [String: Any]) -> Bool {
        // `"forked_from_id": null` nao e pai: so texto conta.
        if JSONValue.string(meta["forked_from_id"]) != nil || JSONValue.string(meta["parent_thread_id"]) != nil {
            return true
        }
        let spawn = JSONValue.object(JSONValue.object(JSONValue.object(meta["source"])?["subagent"])?["thread_spawn"])
        return spawn?["parent_thread_id"] != nil
    }

    mutating func append(_ object: [String: Any]) throws {
        let type = JSONValue.string(object["type"])
        var payload = JSONValue.object(object["payload"]) ?? [:]
        payload["timestamp"] = object["timestamp"]
        if type == "session_meta" {
            if !sawMeta {
                sawMeta = true
                if Self.isChild(payload) { childStart = JSONValue.date(object["timestamp"]) }
            }
            sessionID = JSONValue.string(payload["id"])
            // Projeto, git e cliente da sessao acompanham cada evento. Sessao
            // bifurcada repete o meta da origem depois do proprio: vale o primeiro.
            if sessionContext.isEmpty {
                let keys: Set<String> = ["cwd", "git", "cli_version", "originator", "model_provider"]
                sessionContext = payload.filter { keys.contains($0.key) }
            }
        }
        if type == "turn_context" {
            let keys: Set<String> = ["effort", "reasoning_effort", "root_turn_id", "turn_id", "model_context_window"]
            selectedContext = payload.filter { keys.contains($0.key) }
        }
        if let model = CodexLoader.extractModel(from: payload) {
            currentModel = model
            if type == "turn_context" { selectedModel = model }
        }
        if type == "token_usage_record" {
            try appendResponse(payload, date: JSONValue.date(object["timestamp"]))
        } else if type == "event_msg", JSONValue.string(payload["type"]) == "token_count" {
            guard let date = JSONValue.date(object["timestamp"]) else {
                let info = JSONValue.object(payload["info"]) ?? [:]
                let last = try CodexUsage.parse(JSONValue.object(info["last_token_usage"]))
                let cumulative = try CodexUsage.parse(JSONValue.object(info["total_token_usage"]))
                if (last?.total ?? 0) > 0 || (cumulative?.total ?? 0) > 0 {
                    throw LoaderError.message("Codex: consumo legado sem data valida.")
                }
                return
            }
            if let childStart, date.timeIntervalSince(childStart) < Self.replayWindow {
                try discardReplayed(payload, date: date)
            } else {
                try appendLegacy(payload, date: date)
            }
        }
    }

    /// Registro copiado do pai: nao e consumo da sessao filha (o pai ja o tem).
    /// Atualiza so o acumulado de referencia, para a primeira chamada real da filha
    /// contar apenas o que ela mesma gastou, e guarda a identidade que as leituras
    /// anteriores davam a ele, para aposentar a linha ja gravada.
    private mutating func discardReplayed(_ payload: [String: Any], date: Date) throws {
        let stamp = date.timeIntervalSince1970
        let occurrence = legacyOccurrences[stamp, default: 0]
        legacyOccurrences[stamp] = occurrence + 1
        let info = JSONValue.object(payload["info"]) ?? [:]
        let last = try CodexUsage.parse(JSONValue.object(info["last_token_usage"]), preserveZero: true)
        let totalUsage = try CodexUsage.parse(JSONValue.object(info["total_token_usage"]))
        _ = try legacyDelta(last: last, cumulative: totalUsage)
        lastLegacy = nil
        replayedIDs.append("codex-legacy:\(sessionID ?? sourcePath):\(stamp):\(occurrence)")
    }

    mutating func observeThread(_ cumulative: CodexUsage) {
        if let observedThread, cumulative.rolledBack(from: observedThread) {
            pending.removeAll()
            lastLegacy = nil
        }
        observedThread = cumulative
    }

    mutating func observe(_ cumulative: CodexUsage) {
        if let observedCumulative, cumulative.rolledBack(from: observedCumulative) {
            pending.removeAll()
            lastLegacy = nil
        }
        observedCumulative = cumulative
    }

    mutating func appendResponse(_ payload: [String: Any], date: Date?) throws {
        guard let date,
            let id = JSONValue.string(payload["response_id"]), !id.isEmpty,
            let rawUsage = JSONValue.object(payload["usage"])
        else {
            throw LoaderError.message("Registro de resposta Codex incompleto.")
        }
        let usage = try CodexUsage.parse(rawUsage, preserveZero: true)
        let cumulative = try CodexUsage.parse(
            JSONValue.object(payload["thread_token_usage"]),
            preserveZero: true)
        guard let usage, usage.total > 0 else { return }
        var responseMetadata = try metadata(
            rawUsage, payload: payload, reported: CodexLoader.extractModel(from: payload))
        var event = TokenEvent(
            date: date, tool: .codex, model: currentModel,
            input: usage.input, output: usage.output,
            cache: usage.cached, total: usage.total, sourceEventID: "codex-response:\(id)",
            metadata: responseMetadata)
        if let existing = responses[id] {
            try UsageIdentity.validateCopies(existing, event)
            return
        }
        responses[id] = event
        if let cumulative {
            observeThread(cumulative)
        }
        if let cumulative, let legacy = lastLegacy, legacy.cumulative == cumulative,
            CodexUsage(event: events[legacy.index]).contains(usage) {
            responseMetadata.supersededLegacyFingerprints = [try UsageIdentity.fingerprint(events[legacy.index])]
            let remaining = CodexUsage(event: events[legacy.index]).subtracting(usage)
            events[legacy.index].input = remaining.input
            events[legacy.index].output = remaining.output
            events[legacy.index].cache = remaining.cached
            events[legacy.index].total = remaining.total
            if remaining.total == 0, let legacyID = events[legacy.index].sourceEventID {
                responseMetadata.supersededSourceEventIDs = [legacyID]
            }
        } else {
            pending.append(PendingResponse(id: id, usage: usage, cumulative: cumulative))
        }
        event.metadata = responseMetadata
        events.append(event)
    }

    mutating func appendLegacy(_ payload: [String: Any], date: Date) throws {
        let stamp = date.timeIntervalSince1970
        let occurrence = legacyOccurrences[stamp, default: 0]
        legacyOccurrences[stamp] = occurrence + 1
        let identity = "codex-legacy:\(sessionID ?? sourcePath):\(stamp):\(occurrence)"
        let info = JSONValue.object(payload["info"]) ?? [:]
        let last = try CodexUsage.parse(JSONValue.object(info["last_token_usage"]), preserveZero: true)
        let totalUsage = try CodexUsage.parse(JSONValue.object(info["total_token_usage"]))
        let delta = try legacyDelta(last: last, cumulative: totalUsage)
        guard var delta, delta.total > 0 else { return }
        let originalFingerprint = try UsageIdentity.fingerprint(
            TokenEvent(
                date: date, tool: .codex, model: currentModel,
                input: delta.input, output: delta.output, cache: delta.cached, total: delta.total))
        let baseline = totalUsage?.subtracting(delta)
        let coveredResponses = coverPending(delta: &delta, last: last, totalUsage: totalUsage, baseline: baseline)
        if let index = events.firstIndex(where: { $0.sourceEventID.map(coveredResponses.contains) == true }) {
            let fingerprints = events[index].metadata?.supersededLegacyFingerprints ?? []
            events[index].metadata?.supersededLegacyFingerprints = fingerprints + [originalFingerprint]
        }
        guard delta.total > 0 else {
            if let index = events.firstIndex(where: { $0.sourceEventID.map(coveredResponses.contains) == true }) {
                let earlier = events[index].metadata?.supersededSourceEventIDs ?? []
                events[index].metadata?.supersededSourceEventIDs = earlier + [identity]
            }
            return
        }
        if let totalUsage { lastLegacy = (events.count, totalUsage) }
        events.append(
            TokenEvent(
                date: date,
                tool: .codex,
                model: currentModel,
                input: delta.input,
                output: delta.output,
                cache: delta.cached,
                total: delta.total, sourceEventID: identity,
                metadata: try metadata(
                    JSONValue.object(info["last_token_usage"]) ?? JSONValue.object(info["total_token_usage"]) ?? [:],
                    payload: payload, reported: CodexLoader.extractModel(from: payload))
            )
        )
    }

    private mutating func coverPending(
        delta: inout CodexUsage, last: CodexUsage?, totalUsage: CodexUsage?, baseline: CodexUsage?
    ) -> Set<String> {
        var unaccounted: [PendingResponse] = []
        var coveredResponses = Set<String>()
        for response in pending {
            var covered = response.usage == last
            // Pelo acumulado: cobre varias respostas antes de um unico token_count. Depois de uma
            // compactacao o acumulado da resposta (thread_token_usage) passa a ficar acima do do
            // token_count, e so a igualdade do uso da chamada liga os dois registros.
            if !covered, let cumulative = response.cumulative, let totalUsage, let baseline {
                covered =
                    totalUsage.contains(cumulative)
                    && cumulative.contains(response.usage)
                    && cumulative.subtracting(response.usage).contains(baseline)
            }
            if covered, delta.contains(response.usage) {
                delta = delta.subtracting(response.usage)
                coveredResponses.insert("codex-response:\(response.id)")
            } else {
                unaccounted.append(response)
            }
        }
        pending = unaccounted
        return coveredResponses
    }

    private mutating func legacyDelta(last: CodexUsage?, cumulative totalUsage: CodexUsage?) throws -> CodexUsage? {
        if let totalUsage {
            observe(totalUsage)
        }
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
                previous = try (previous ?? .zero).adding(last)
            }
        }
        return delta
    }

    private func metadata(_ usage: [String: Any], payload: [String: Any], reported: String?) throws -> UsageMetadata {
        var record = sessionContext.merging(selectedContext) { _, turn in turn }
            .merging(payload) { _, current in current }
        if let info = JSONValue.object(payload["info"]) {
            for key in ["last_token_usage", "total_token_usage", "model_context_window"] {
                if let value = info[key] { record[key] = value }
            }
        }
        var metadata = try UsageMetadataCapture.capture(
            usage: usage, record: record,
            model: reported ?? selectedModel ?? currentModel, origin: reported == nil ? "selected" : "reported",
            dateField: "timestamp")
        metadata.sessionID = metadata.sessionID ?? sessionID
        metadata.requestedModel = metadata.requestedModel ?? selectedModel
        return metadata
    }

    mutating func finish() -> [TokenEvent] {
        if let primeiro = events.first(where: { !$0.model.isEmpty })?.model {
            for index in events.indices where events[index].model.isEmpty {
                events[index].model = primeiro
            }
        }
        return events.filter { $0.total > 0 }
    }
}

struct CodexUsage: Equatable {
    var input: Int
    var cached: Int
    var output: Int
    var total: Int

    init(input: Int, cached: Int, output: Int, total: Int) {
        self.input = input
        self.cached = cached
        self.output = output
        self.total = total
    }

    init(event: TokenEvent) {
        self.init(input: event.input, cached: event.cache, output: event.output, total: event.total)
    }

    func contains(_ other: CodexUsage) -> Bool {
        input >= other.input && cached >= other.cached && output >= other.output && total >= other.total
    }

    static let zero = CodexUsage(input: 0, cached: 0, output: 0, total: 0)

    static func parse(_ object: [String: Any]?, preserveZero: Bool = false) throws -> CodexUsage? {
        guard let object else { return nil }
        for key in [
            "input_tokens", "cached_input_tokens", "cache_read_input_tokens", "cache_write_input_tokens",
            "output_tokens", "reasoning_output_tokens", "total_tokens"
        ] {
            if let raw = object[key] {
                guard let value = JSONValue.int(raw), value >= 0 else {
                    throw LoaderError.message("Contador Codex invalido: \(key).")
                }
            }
        }
        let input = JSONValue.int(object["input_tokens"]) ?? 0
        let cached =
            JSONValue.int(object["cached_input_tokens"]) ?? JSONValue.int(object["cache_read_input_tokens"]) ?? 0
        let output = JSONValue.int(object["output_tokens"]) ?? 0
        let sum = input.addingReportingOverflow(output)
        guard !sum.overflow else { throw LoaderError.message("Soma Codex fora do limite.") }
        let total = JSONValue.int(object["total_tokens"]) ?? sum.partialValue
        if !preserveZero, input == 0 && output == 0 && total == 0 {
            return nil
        }
        return CodexUsage(input: input, cached: cached, output: output, total: total)
    }

    func adding(_ other: CodexUsage) throws -> CodexUsage {
        let sums = [
            input.addingReportingOverflow(other.input), cached.addingReportingOverflow(other.cached),
            output.addingReportingOverflow(other.output), total.addingReportingOverflow(other.total)
        ]
        guard !sums.contains(where: \.overflow) else { throw LoaderError.message("Acumulado Codex fora do limite.") }
        return CodexUsage(
            input: sums[0].partialValue, cached: sums[1].partialValue,
            output: sums[2].partialValue, total: sums[3].partialValue)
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
