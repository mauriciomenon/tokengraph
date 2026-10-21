import Foundation

extension QwenLoader {
    static func readUsageRecord(
        _ root: URL, usageSessions: Set<String>, events: inout [TokenEvent], historicalEvents: [TokenEvent]
    ) throws -> Set<String> {
        var covered = Set<String>()
        let details = UsageMetadataCapture.reconciliationEvents(
            current: events,
            historical: historicalEvents.filter { $0.tool == .qwen && $0.metadata?.timePrecision == "event" })
        let detailedGroups = Dictionary(grouping: details) { event in
            SurfaceRecordID(session: event.metadata?.sessionID ?? "", record: event.model)
        }
        var reconciliation = RecordReconciliation(events: events)
        let record = root.appendingPathComponent("usage_record.jsonl")
        guard FileManager.default.fileExists(atPath: record.path) else { return covered }
        try SurfaceRecords.read(record) { object in
            guard JSONValue.int(object["version"]) == 1,
                let session = JSONValue.string(object["sessionId"]),
                let timestamp = JSONValue.int(object["timestamp"]), timestamp > 0,
                let models = JSONValue.object(object["models"])
            else {
                throw LoaderError.message("Qwen: registro de uso da sessao com schema invalido.")
            }
            if usageSessions.contains(session) {
                AppLog.loader.notice("Qwen: agregado e API da mesma sessao; reconciliacao por modelo e contadores.")
            }
            let context = SessionRecord(
                session: session, date: Date(timeIntervalSince1970: Double(timestamp) / 1000),
                timestamp: timestamp, record: object, source: record, groups: detailedGroups)
            for (model, raw) in models {
                guard let totals = JSONValue.object(raw) else { continue }
                try reconciliation.consume(model, totals: totals, context: context)
            }
        }
        events = reconciliation.events
        covered.formUnion(reconciliation.covered)
        return covered
    }

    private struct SessionRecord {
        let session: String
        let date: Date
        let timestamp: Int
        let record: [String: Any]
        let source: URL
        let groups: [SurfaceRecordID: [TokenEvent]]
    }

    private struct RecordReconciliation {
        var events: [TokenEvent]
        var covered = Set<String>()
        var aggregatePositions: [String: Int] = [:]
        /// Identidade de cada registro por sessao e modelo, pelo carimbo do registro.
        var recordIdentities: [String: [Int: String]] = [:]

        /// Uma linha por execucao: o Qwen grava o registro ao sair, e ao retomar a
        /// sessao reconstroi as metricas so com a telemetria guardada na conversa.
        /// Os extras de cada execucao (chamadas fora da conversa: compressao,
        /// memoria) ficam so no registro daquela execucao, entao cada registro
        /// tem resto proprio e os restos somam. A primeira linha mantem a
        /// identidade antiga; linha repetida (mesmo carimbo) nao conta de novo.
        mutating func aggregateIdentity(_ base: String, timestamp: Int) -> String {
            if let existente = recordIdentities[base]?[timestamp] { return existente }
            let identidade = (recordIdentities[base]?.isEmpty ?? true) ? base : "\(base):\(timestamp)"
            recordIdentities[base, default: [:]][timestamp] = identidade
            return identidade
        }

        mutating func consume(_ model: String, totals: [String: Any], context: SessionRecord) throws {
            let input = try DatabaseUsage.count(totals["inputTokens"])
            let output = try DatabaseUsage.count(totals["outputTokens"])
            let cache = try DatabaseUsage.count(totals["cachedTokens"])
            let total = try DatabaseUsage.count(totals["totalTokens"])
            guard input >= 0, output >= 0, total >= 0, cache >= 0 else {
                throw LoaderError.message("Qwen: contagem de tokens invalida no registro da sessao.")
            }
            guard total > 0 else { return }
            guard total == (try DatabaseUsage.sum([input, output])) else {
                throw LoaderError.message(
                    "Qwen: TOTAL diverge de IN + OUT no registro da sessao."
                )
            }
            let date = context.date
            let base = "session:\(context.session):\(model)"
            let aggregateID = aggregateIdentity(base, timestamp: context.timestamp)
            let originalFingerprint = try UsageIdentity.fingerprint(
                TokenEvent(
                    date: date, tool: .qwen,
                    model: model, input: input, output: output, cache: cache, total: total))
            let detailed = (context.groups[SurfaceRecordID(session: context.session, record: model)] ?? []).filter {
                $0.metadata?.timePrecision == "event" && $0.date <= date
            }
            let indices = events.indices.filter {
                events[$0].metadata?.sessionID == context.session && events[$0].model == model
                    && events[$0].date <= date
            }
            let usedInput = try DatabaseUsage.sum(detailed.map(\.input))
            let usedOutput = try DatabaseUsage.sum(detailed.map(\.output))
            let usedCache = try DatabaseUsage.sum(detailed.map(\.cache))
            let usedTotal = try DatabaseUsage.sum(detailed.map(\.total))
            guard input >= usedInput, output >= usedOutput, cache >= usedCache, total >= usedTotal else {
                throw LoaderError.message("Qwen: agregado menor que API; cobertura parcial nao reconciliavel.")
            }
            if total == usedTotal {
                // Execucao posterior sem resto nunca teve linha propria: nada a aposentar.
                let alvo = aggregateID == base ? indices : []
                markSuperseded(indices: alvo, identity: aggregateID, fingerprint: originalFingerprint)
                covered.insert(context.session)
                return
            }
            let metadata = try residualMetadata(
                totals, context: context, model: model,
                fingerprint: originalFingerprint, detailed: detailed)
            let residual = TokenEvent(
                date: date, tool: .qwen, model: model,
                input: input - usedInput, output: output - usedOutput, cache: cache - usedCache,
                total: total - usedTotal,
                sourceEventID: aggregateID, metadata: metadata)
            storeResidual(residual, identity: aggregateID)
            covered.insert(context.session)
        }
        private mutating func markSuperseded(indices: [Int], identity: String, fingerprint: String) {
            if let index = indices.first {
                events[index].metadata?.supersededSourceEventIDs = [identity]
                let fingerprints = events[index].metadata?.supersededLegacyFingerprints ?? []
                events[index].metadata?.supersededLegacyFingerprints = fingerprints + [fingerprint]
            }
        }

        private mutating func storeResidual(_ residual: TokenEvent, identity: String) {
            if let index = aggregatePositions[identity] {
                if events[index].date <= residual.date { events[index] = residual }
            } else {
                aggregatePositions[identity] = events.count
                events.append(residual)
            }
        }

        private func residualMetadata(
            _ totals: [String: Any], context: SessionRecord, model: String,
            fingerprint originalFingerprint: String, detailed: [TokenEvent]
        ) throws -> UsageMetadata {
            var metadata = try UsageMetadataCapture.capture(
                usage: totals, record: context.record, model: model, source: context.source, precision: "session")
            metadata.sessionID = context.session
            metadata.reconciledResidual = !detailed.isEmpty
            if !detailed.isEmpty { metadata.supersededLegacyFingerprints = [originalFingerprint] }
            return metadata
        }

    }
}
