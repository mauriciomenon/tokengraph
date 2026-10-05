import Foundation

extension CopilotLoader {
    static func reconciled(
        calls: [Record], legacy: [Record], snapshots: [String: Record], historicalEvents: [TokenEvent],
        warnings: inout [String]
    ) throws -> [TokenEvent] {
        var records = calls
        let detailEvents = UsageMetadataCapture.reconciliationEvents(
            current: calls.map(\.event),
            historical: historicalEvents.filter { $0.tool == .copilot && $0.metadata?.timePrecision == "event" })
        let allCalls = detailEvents.map { Record(session: $0.metadata?.sessionID ?? "", event: $0, start: nil) }
        let callsBySession = Dictionary(grouping: allCalls, by: \.session)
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
            } else {
                try markSuperseded(snapshot.event, covered: covered, records: &records)
            }
        }
        let callIDs = Set(calls.compactMap { $0.event.sourceEventID })
        let historicalCalls = detailEvents.filter { $0.sourceEventID.map(callIDs.contains) != true }
        let coveredRecords =
            records + historicalCalls.map { Record(session: $0.metadata?.sessionID ?? "", event: $0, start: nil) }
        let coveredBySession = Dictionary(grouping: coveredRecords, by: \.session)
        let currentSegmentIDs = Set(snapshots.values.compactMap { $0.event.sourceEventID })
        let priorSegments = Dictionary(
            grouping: historicalEvents.filter {
                $0.tool == .copilot
                    && $0.metadata?.timePrecision == "segment"
                    && $0.sourceEventID.map(currentSegmentIDs.contains) != true
            },
            by: { $0.metadata?.sessionID ?? "" })
        try reconcileLegacy(
            legacy, coveredBySession: coveredBySession, priorSegments: priorSegments,
            records: &records, warnings: &warnings)
        return records.map(\.event).sorted { $0.date < $1.date }
    }

    private static func reconcileLegacy(
        _ legacy: [Record], coveredBySession: [String: [Record]], priorSegments: [String: [TokenEvent]],
        records: inout [Record], warnings: inout [String]
    ) throws {
        for aggregate in legacy {
            let prior = priorSegments[aggregate.session] ?? []
            guard
                prior.allSatisfy({
                    $0.input <= aggregate.event.input && $0.output <= aggregate.event.output
                        && $0.cache <= aggregate.event.cache
                })
            else {
                throw LoaderError.message(
                    "Copilot: agregado da sessao menor que segmento historico; cobertura nao reconciliavel.")
            }
            if var remaining = try residual(
                aggregate.event,
                covered: (coveredBySession[aggregate.session] ?? []).map(\.event), warnings: &warnings) {
                if !prior.isEmpty {
                    let earlier = remaining.metadata?.supersededSourceEventIDs ?? []
                    remaining.metadata?.supersededSourceEventIDs = earlier + prior.compactMap(\.sourceEventID)
                    remaining.metadata?.reconciledResidual = true
                }
                records.append(Record(session: aggregate.session, event: remaining, start: nil))
            } else {
                try markSuperseded(
                    aggregate.event, covered: coveredBySession[aggregate.session] ?? [], records: &records)
                if !prior.isEmpty, let index = records.firstIndex(where: { $0.session == aggregate.session }) {
                    var event = records[index].event
                    let earlier = event.metadata?.supersededSourceEventIDs ?? []
                    event.metadata?.supersededSourceEventIDs = earlier + prior.compactMap(\.sourceEventID)
                    records[index] = Record(session: aggregate.session, event: event, start: records[index].start)
                }
            }
        }
    }

    static func markSuperseded(_ aggregate: TokenEvent, covered: [Record], records: inout [Record]) throws {
        guard let id = aggregate.sourceEventID,
            try DatabaseUsage.sum(covered.map { $0.event.input }) == aggregate.input,
            try DatabaseUsage.sum(covered.map { $0.event.output }) == aggregate.output,
            try DatabaseUsage.sum(covered.map { $0.event.cache }) == aggregate.cache,
            let identity = covered.first?.event.sourceEventID,
            let index = records.firstIndex(where: { $0.event.sourceEventID == identity })
        else { return }
        var event = records[index].event
        let anteriores = event.metadata?.supersededSourceEventIDs ?? []
        event.metadata?.supersededSourceEventIDs = anteriores + [id]
        let fingerprints = event.metadata?.supersededLegacyFingerprints ?? []
        event.metadata?.supersededLegacyFingerprints = fingerprints + [try UsageIdentity.fingerprint(aggregate)]
        records[index] = Record(session: records[index].session, event: event, start: records[index].start)
    }

}
