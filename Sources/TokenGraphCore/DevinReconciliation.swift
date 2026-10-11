import Foundation

extension DevinLoader {
    private struct ResponseScope: Hashable {
        let source: String
        let session: String
        let request: String

        init?(_ event: TokenEvent) {
            guard let source = event.metadata?.sourcePath, !source.isEmpty,
                  let session = event.metadata?.sessionID, !session.isEmpty,
                  let request = event.metadata?.requestID, !request.isEmpty else { return nil }
            self.source = source
            self.session = session
            self.request = request
        }
    }

    /// `frozen`: identidades de `incoming` ja reconciliadas numa recarga anterior
    /// (eventos reaproveitados do cache). Contam para os escopos e candidatos, mas
    /// nao sao fundidas de novo; devem ser unicas por identidade.
    static func reconcileMessages(
        _ incoming: [TokenEvent], historicalEvents: [TokenEvent], frozen: Set<String> = []
    ) throws -> [TokenEvent] {
        var events = try uniqueMessages(incoming)
        let frozenIndices = Set(events.indices.filter { events[$0].sourceEventID.map(frozen.contains) ?? false })
        let knownMessages = canonicalScopes(events + historicalEvents)
        var scopes: [ResponseScope: Set<Int>] = [:]
        var aliases: [Int: Set<String>] = [:]
        var fingerprints: [Int: Set<String>] = [:]
        for (index, event) in events.enumerated() {
            if UsageIdentity.hasMessageIdentity(event), let scope = ResponseScope(event) {
                scopes[scope, default: []].insert(index)
            }
        }
        for old in historicalEvents where old.tool == .devin {
            try Task.checkCancellation()
            guard let scope = ResponseScope(old), let candidates = scopes[scope], candidates.count == 1,
                  knownMessages[scope]?.count == 1,
                  let index = candidates.first, !frozenIndices.contains(index),
                  !UsageIdentity.hasMessageIdentity(old) || old.sourceEventID == events[index].sourceEventID,
                  sameUsage(old, events[index]), compatibleContext(old, events[index]) else { continue }
            guard var metadata = try UsageMetadataCapture.preservingMetadata(
                old.metadata, current: events[index].metadata) else {
                throw LoaderError.message("Devin: metadados da reconciliacao ausentes.")
            }
            aliases[index, default: []].formUnion(metadata.supersededSourceEventIDs ?? [])
            fingerprints[index, default: []].formUnion(metadata.supersededLegacyFingerprints ?? [])
            if let oldID = old.sourceEventID, oldID != events[index].sourceEventID {
                aliases[index, default: []].insert(oldID)
            } else if old.sourceEventID == nil {
                fingerprints[index, default: []].insert(try UsageIdentity.fingerprint(old))
            }
            metadata.supersededSourceEventIDs = nil
            metadata.supersededLegacyFingerprints = nil
            events[index].metadata = metadata
        }
        for index in events.indices where !frozenIndices.contains(index) {
            guard var metadata = events[index].metadata else { continue }
            metadata.supersededSourceEventIDs = aliases[index].map { $0.sorted() }
                ?? metadata.supersededSourceEventIDs
            metadata.supersededLegacyFingerprints = fingerprints[index].map { $0.sorted() }
                ?? metadata.supersededLegacyFingerprints
            events[index].metadata = metadata
        }
        return events
    }

    private static func canonicalScopes(_ events: [TokenEvent]) -> [ResponseScope: Set<String>] {
        var scopes: [ResponseScope: Set<String>] = [:]
        for event in events where event.tool == .devin {
            if UsageIdentity.hasMessageIdentity(event), let scope = ResponseScope(event), let id = event.sourceEventID {
                scopes[scope, default: []].insert(id)
            }
        }
        return scopes
    }

    private static func uniqueMessages(_ incoming: [TokenEvent]) throws -> [TokenEvent] {
        var events: [TokenEvent] = []
        var identities: [String: Int] = [:]
        for event in incoming {
            try Task.checkCancellation()
            if let id = event.sourceEventID, let index = identities[id] {
                guard sameUsage(event, events[index]),
                      event.metadata?.requestID == events[index].metadata?.requestID,
                      compatibleContext(event, events[index]) else {
                    throw LoaderError.message("Devin: copias da mesma mensagem divergem; historico preservado.")
                }
                events[index] = try timedCopy(events[index], event)
                continue
            }
            if let id = event.sourceEventID { identities[id] = events.count }
            events.append(event)
        }
        return events
    }

    private static func timedCopy(_ previous: TokenEvent, _ incoming: TokenEvent) throws -> TokenEvent {
        let previousStorage = previous.metadata?.timePrecision == "storage"
        let incomingStorage = incoming.metadata?.timePrecision == "storage"
        guard previousStorage || incomingStorage || previous.date == incoming.date else {
            throw LoaderError.message("Devin: copias da mesma mensagem divergem no horario proprio.")
        }
        let preferIncoming = previousStorage && !incomingStorage
        var chosen = preferIncoming ? incoming : previous
        if previousStorage && incomingStorage { chosen.date = min(previous.date, incoming.date) }
        chosen.metadata = try UsageMetadataCapture.preservingMetadata(
            preferIncoming ? previous.metadata : incoming.metadata, current: chosen.metadata)
        return chosen
    }

    private static func sameUsage(_ lhs: TokenEvent, _ rhs: TokenEvent) -> Bool {
        guard lhs.input == rhs.input, lhs.output == rhs.output,
              lhs.cache == rhs.cache, lhs.total == rhs.total else { return false }
        if Aggregation.normalizedModel(lhs.model) == Aggregation.normalizedModel(rhs.model) { return true }
        guard lhs.metadata?.modelOrigin == "session",
              ["response_dimensions", "auxiliary"].contains(rhs.metadata?.modelOrigin ?? "") else { return false }
        let records = [lhs, rhs].map { event in
            let raw = event.metadata?.sourceUsageJSON ?? event.metadata?.rawUsageJSON
            let object = raw.flatMap { JSONValue.parse(Data($0.utf8)) }.flatMap(JSONValue.object)
            return JSONValue.object(object?["recordMetadata"]) ?? [:]
        }
        guard let generation = JSONValue.string(records[0]["generation_model"]),
              auxiliaryGenerators.contains(generation),
              generation == JSONValue.string(records[1]["generation_model"]),
              let session = lhs.metadata?.sessionModel ?? JSONValue.string(records[0]["session_model"])
        else { return false }
        return Aggregation.normalizedModel(lhs.model) == Aggregation.normalizedModel(session)
    }

    private static func compatibleContext(_ lhs: TokenEvent, _ rhs: TokenEvent) -> Bool {
        let fields = [\UsageMetadata.threadID, \UsageMetadata.turnID]
        return fields.allSatisfy { field in
            guard let old = lhs.metadata?[keyPath: field], let new = rhs.metadata?[keyPath: field] else { return true }
            return old == new
        }
    }

}
