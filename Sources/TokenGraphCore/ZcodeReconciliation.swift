import Foundation

extension ZcodeLoader {
    static func reconcile(
        _ records: [Record], transcripts: [String: [TokenEvent]],
        exactIDs: Set<String>, exactEvents: [TokenEvent], historicalEvents: [TokenEvent]
    ) throws -> (events: [TokenEvent], detail: String?) {
        var exactEvents = exactEvents
        let context = HistoricalContext(records: records, events: historicalEvents, exactIDs: exactIDs)
        // Correspondencias explicitas preservam todas as subchamadas do ledger.
        var databaseEvents: [String: [TokenEvent]] = [:]
        for record in records {
            if let message = record.message,
                exactIDs.contains(message) || context.historicalMessages[record.session]?.contains(message) == true {
                exactEvents.append(record.event)
            } else {
                databaseEvents[record.session, default: []].append(record.event)
            }
        }
        var transcripts = transcripts
        try retainHistorical(
            records: records, transcripts: &transcripts, databaseEvents: &databaseEvents,
            exactEvents: &exactEvents, context: context)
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
            var winners = transcriptTotal > storedTotal ? transcript : stored
            let losers = transcriptTotal > storedTotal ? stored : transcript
            if !winners.isEmpty, !losers.isEmpty {
                let earlier = winners[0].metadata?.supersededSourceEventIDs ?? []
                winners[0].metadata?.supersededSourceEventIDs = earlier + losers.compactMap(\.sourceEventID)
                let fingerprints = winners[0].metadata?.supersededLegacyFingerprints ?? []
                winners[0].metadata?.supersededLegacyFingerprints =
                    fingerprints + (try losers.map { try UsageIdentity.fingerprint($0) })
            }
            exactEvents.append(contentsOf: winners)
        }
        let detail: String? = compared == 0 ? nil
            : "Zcode: \(compared) sessoes reconciliadas por TOTAL; \(differences) divergencias; "
                + "diferenca entre fontes de \(differenceTokens) tokens; "
                + "transcript maior em \(transcriptWins) sessoes. "
                + "Maior fonte selecionada; empate preserva banco. Reconciliacao nao exata sem ID comum; "
                + "chamadas complementares podem nao estar representadas."
        return (exactEvents, detail)
    }

    private struct HistoricalContext {
        let events: [TokenEvent]
        let exactIDs: Set<String>
        let recordsByMessage: [String: [Record]]
        let historicalMessages: [String: Set<String>]

        init(records: [Record], events: [TokenEvent], exactIDs: Set<String>) {
            self.events = events
            self.exactIDs = exactIDs
            var messages: [String: [Record]] = [:]
            for record in records {
                if let message = record.message { messages[message, default: []].append(record) }
            }
            recordsByMessage = messages
            var historical: [String: Set<String>] = [:]
            for event in events where event.tool == .zcode {
                if let id = event.sourceEventID, let session = event.metadata?.sessionID {
                    historical[session, default: []].insert(id)
                }
            }
            historicalMessages = historical
        }
    }

    private static func retainHistorical(
        records: [Record], transcripts: inout [String: [TokenEvent]], databaseEvents: inout [String: [TokenEvent]],
        exactEvents: inout [TokenEvent], context: HistoricalContext
    ) throws {
        let currentIDs = Set(
            records.compactMap { $0.event.sourceEventID }
                + transcripts.values.flatMap { $0.compactMap(\.sourceEventID) }
                + exactEvents.compactMap(\.sourceEventID))
        let exactIndices = exactEvents.enumerated().reduce(into: [String: Int]()) { indices, pair in
            if let id = pair.element.sourceEventID, indices[id] == nil { indices[id] = pair.offset }
        }
        for event in context.events where event.tool == .zcode {
            guard let id = event.sourceEventID, !currentIDs.contains(id),
                let session = event.metadata?.sessionID
            else { continue }
            let record = context.recordsByMessage[id]?.first { $0.session == session }
            var replacementIndex = record?.event.sourceEventID.flatMap { exactIndices[$0] }
            if replacementIndex == nil, let raw = event.metadata?.rawUsageJSON,
                let usage = JSONValue.object(JSONValue.parse(Data(raw.utf8))),
                let provenance = JSONValue.object(usage["recordMetadata"]),
                let message = JSONValue.firstString(provenance, keys: ["assistant_message_id", "assistantMessageId"]),
                context.exactIDs.contains(message) {
                replacementIndex = exactIndices[message]
            }
            if let index = replacementIndex {
                let earlier = exactEvents[index].metadata?.supersededSourceEventIDs ?? []
                exactEvents[index].metadata?.supersededSourceEventIDs = earlier + [id]
                let fingerprints = exactEvents[index].metadata?.supersededLegacyFingerprints ?? []
                exactEvents[index].metadata?.supersededLegacyFingerprints =
                    fingerprints + [try UsageIdentity.fingerprint(event)]
                continue
            }
            guard let path = event.metadata?.sourcePath else { continue }
            let ext = URL(fileURLWithPath: path).pathExtension
            if ext == "jsonl" {
                transcripts[session, default: []].append(event)
            } else if ["sqlite", "db"].contains(ext) {
                databaseEvents[session, default: []].append(event)
            }
        }
    }

}
