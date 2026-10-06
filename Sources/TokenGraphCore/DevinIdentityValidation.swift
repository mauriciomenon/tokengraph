import Foundation

extension DevinLoader {
    private struct IdentityPromotionGroup: Hashable {
        let sourcePath: String
        let sessionID: String
        let date: Date?
        let requestID: String?

        init?(_ event: TokenEvent) throws {
            guard let sourcePath = event.metadata?.sourcePath, !sourcePath.isEmpty,
                  let sessionID = event.metadata?.sessionID, !sessionID.isEmpty else { return nil }
            self.sourcePath = sourcePath
            self.sessionID = sessionID
            requestID = JSONValue.string(event.metadata?.requestID)
            if requestID != nil, let metadata = event.metadata, metadata.eventDateField != nil {
                try UsageEventValidation.validateTimestamp(metadata, date: event.date)
                date = nil
            } else {
                date = event.date
            }
        }
    }

    static func validateIdentityPromotion(events: [TokenEvent], historicalEvents: [TokenEvent]) throws {
        guard !historicalEvents.isEmpty else { return }
        let identified = Set(historicalEvents.lazy.filter { $0.tool == .devin }.compactMap(\.sourceEventID))
        let reconciled = Set(events.filter { $0.tool == .devin }.flatMap {
            $0.metadata?.supersededLegacyFingerprints ?? []
        })
        var pending: [IdentityPromotionGroup: [String: Int]] = [:]
        for event in events where event.tool == .devin {
            try Task.checkCancellation()
            guard let identity = event.sourceEventID, !identified.contains(identity),
                  let group = try IdentityPromotionGroup(event) else { continue }
            let fingerprint = try UsageIdentity.fingerprint(event)
            pending[group, default: [:]][fingerprint, default: 0] += 1
        }
        var unmatched: Set<IdentityPromotionGroup> = []
        for event in historicalEvents where event.tool == .devin && event.sourceEventID == nil {
            try Task.checkCancellation()
            guard let group = try IdentityPromotionGroup(event), pending[group] != nil else { continue }
            let fingerprint = try UsageIdentity.fingerprint(event)
            if reconciled.contains(fingerprint) { continue }
            if let count = pending[group]?[fingerprint], count > 0 {
                if count == 1 {
                    pending[group]?.removeValue(forKey: fingerprint)
                } else {
                    pending[group]?[fingerprint] = count - 1
                }
            } else {
                unmatched.insert(group)
            }
        }
        if unmatched.contains(where: { pending[$0]?.isEmpty == false }) {
            throw LoaderError.message(
                "Devin: identidade anterior mudou sem prova de correspondencia; historico preservado. "
                    + "Revise a origem antes de importar respostas com contadores alterados.")
        }
    }
}
