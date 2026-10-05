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

    static func reconcileMessages(_ incoming: [TokenEvent], historicalEvents: [TokenEvent]) throws -> [TokenEvent] {
        var events = try uniqueMessages(incoming)
        let knownMessages = canonicalScopes(events + historicalEvents)
        var scopes: [ResponseScope: Set<Int>] = [:]
        var aliases: [Int: Set<String>] = [:]
        var fingerprints: [Int: Set<String>] = [:]
        for (index, event) in events.enumerated() {
            if isCanonicalMessage(event), let scope = ResponseScope(event) {
                scopes[scope, default: []].insert(index)
            }
        }
        for old in historicalEvents where old.tool == .devin {
            try Task.checkCancellation()
            guard let scope = ResponseScope(old), let candidates = scopes[scope], candidates.count == 1,
                  knownMessages[scope]?.count == 1,
                  let index = candidates.first,
                  !isCanonicalMessage(old) || old.sourceEventID == events[index].sourceEventID,
                  sameUsage(old, events[index]), compatibleContext(old, events[index]) else { continue }
            guard var metadata = try preservingMetadata(old.metadata, current: events[index].metadata) else {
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
        for index in events.indices {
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
            if isCanonicalMessage(event), let scope = ResponseScope(event), let id = event.sourceEventID {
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
        chosen.metadata = try preservingMetadata(
            preferIncoming ? previous.metadata : incoming.metadata, current: chosen.metadata)
        return chosen
    }

    private static func sameUsage(_ lhs: TokenEvent, _ rhs: TokenEvent) -> Bool {
        lhs.input == rhs.input && lhs.output == rhs.output && lhs.cache == rhs.cache && lhs.total == rhs.total
            && Aggregation.normalizedModel(lhs.model) == Aggregation.normalizedModel(rhs.model)
    }

    private static func compatibleContext(_ lhs: TokenEvent, _ rhs: TokenEvent) -> Bool {
        let fields = [\UsageMetadata.threadID, \UsageMetadata.turnID]
        return fields.allSatisfy { field in
            guard let old = lhs.metadata?[keyPath: field], let new = rhs.metadata?[keyPath: field] else { return true }
            return old == new
        }
    }

    static func isCanonicalMessage(_ event: TokenEvent) -> Bool {
        guard let session = event.metadata?.sessionID, !session.isEmpty, let identity = event.sourceEventID else {
            return false
        }
        let prefix = session + ":message:"
        return identity.hasPrefix(prefix) && identity.count > prefix.count
    }

    private static func preservingMetadata(_ old: UsageMetadata?, current: UsageMetadata?) throws -> UsageMetadata? {
        guard let old, let current else { return current ?? old }
        let encoder = JSONEncoder()
        var merged = try JSONSerialization.jsonObject(with: encoder.encode(old)) as? [String: Any] ?? [:]
        let newer = try JSONSerialization.jsonObject(with: encoder.encode(current)) as? [String: Any] ?? [:]
        merged.merge(newer) { _, new in new }
        if let olderRaw = old.rawUsageJSON.flatMap({ JSONValue.parse(Data($0.utf8)) }).flatMap(JSONValue.object),
           let newerRaw = current.rawUsageJSON.flatMap({ JSONValue.parse(Data($0.utf8)) }).flatMap(JSONValue.object) {
            let raw = mergingRaw(olderRaw, newerRaw)
            merged["rawUsageJSON"] = String(data: try JSONSerialization.data(withJSONObject: raw), encoding: .utf8)
        }
        return try JSONDecoder().decode(UsageMetadata.self, from: JSONSerialization.data(withJSONObject: merged))
    }

    private static func mergingRaw(_ old: [String: Any], _ current: [String: Any]) -> [String: Any] {
        old.merging(current) { previous, newer in
            if let left = previous as? [String: Any], let right = newer as? [String: Any] {
                return mergingRaw(left, right)
            }
            return newer
        }
    }
}
