import Foundation

struct LegacyMigrationReference {
    let archiveURL: URL
    var canonical: [String: TokenEvent]?
    var referenceTotals: [String: [Int]]?
    var otherReference: [UsageCache.LegacyUsageVector: Set<String>]?
    var unknownReference: [UsageCache.LegacyUsageVector: Set<String>]?
    var identifiedReference: [String: [(id: String, scope: [String?])]]?
    mutating func identifyAnonymous(in migrated: inout UsageSnapshot) throws {
        guard migrated.events.contains(where: { $0.sourceEventID == nil }) else { return }
        let scopeFields: [KeyPath<UsageMetadata, String?>] = [\.sessionID, \.threadID, \.turnID, \.requestID]
        if identifiedReference == nil {
            let reference =
                FileManager.default.fileExists(atPath: archiveURL.path)
                ? try UsageArchive.events(at: archiveURL, excludingLegacy: true) : []
            var identities: [String: [(id: String, scope: [String?])]] = [:]
            for event in reference {
                try Task.checkCancellation()
                guard let id = event.sourceEventID else { continue }
                let fingerprint = try UsageIdentity.fingerprint(event)
                let identity = (id: id, scope: scopeFields.map { event.metadata?[keyPath: $0] })
                identities["fingerprint|" + fingerprint, default: []].append(identity)
                if let scope = UsageCache.legacyProducerScope(event) {
                    identities["source|" + scope + "|" + fingerprint, default: []].append(identity)
                }
            }
            identifiedReference = identities
        }
        var matchedIDs = Set(
            migrated.events.compactMap { event in
                event.sourceEventID.map { event.tool.rawValue + "|" + $0 }
            })
        for index in migrated.events.indices where migrated.events[index].sourceEventID == nil {
            try Task.checkCancellation()
            let event = migrated.events[index]
            let fingerprint = try UsageIdentity.fingerprint(event)
            let identity =
                UsageCache.legacyProducerScope(event).map { "source|" + $0 + "|" + fingerprint }
                ?? "fingerprint|" + fingerprint
            let scope = scopeFields.map { event.metadata?[keyPath: $0] }
            guard let matched = identifiedReference?[identity]?.first(where: { candidate in
                !matchedIDs.contains(event.tool.rawValue + "|" + candidate.id)
                    && zip(scope, candidate.scope).allSatisfy {
                        $0.0 == nil || $0.1 == nil || $0.0 == $0.1
                    }
            }) else { continue }
            migrated.events[index].sourceEventID = matched.id
            matchedIDs.insert(event.tool.rawValue + "|" + matched.id)
        }
    }
    mutating func reconcileRollouts(in migrated: inout UsageSnapshot) throws -> RolloutCoverage {
        var covered: Set<String> = []
        var unverified: Set<String> = []
        let oldRolloutTotals = try UsageCache.rolloutTotals(migrated.events)
        if canonical == nil {
            let reference =
                FileManager.default.fileExists(atPath: archiveURL.path)
                ? try UsageArchive.events(at: archiveURL, tools: [.codex], excludingLegacy: true) : []
            canonical = try UsageCache.legacyCanonicalEvents(in: reference)
            referenceTotals = try UsageCache.rolloutTotals(reference)
        }
        for (scope, oldTotals) in oldRolloutTotals {
            guard let currentTotals = referenceTotals?[scope] else { continue }
            if oldTotals == currentTotals { covered.insert(scope) } else { unverified.insert(scope) }
        }
        var matched: Set<String> = []
        for index in migrated.events.indices where migrated.events[index].tool == .codex {
            try Task.checkCancellation()
            let event = migrated.events[index]
            if let scope = UsageIdentity.rolloutID(event.metadata?.sourcePath),
                covered.contains(scope) || unverified.contains(scope) {
                continue
            }
            guard let identity = try UsageCache.scopedLegacyIdentity(event),
                let current = canonical?[identity], matched.insert(identity).inserted,
                event.sourceEventID == nil || event.sourceEventID == current.sourceEventID
            else { continue }
            migrated.events[index].model = current.model
            migrated.events[index].sourceEventID = current.sourceEventID
            migrated.events[index].provider = current.provider ?? event.provider
            migrated.events[index].qualifiedModel = current.qualifiedModel ?? event.qualifiedModel
            migrated.events[index].modelFallback = current.modelFallback ?? event.modelFallback
            migrated.events[index].metadata?.sourcePath = current.metadata?.sourcePath
        }
        return RolloutCoverage(covered: covered, unverified: unverified)
    }

    struct RolloutCoverage {
        var covered: Set<String> = []
        var unverified: Set<String> = []
    }
}
