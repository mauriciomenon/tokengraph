import Foundation

struct LegacyMigrationReference {
    let archiveURL: URL
    var canonical: [String: TokenEvent]?
    var referenceTotals: [String: [Int]]?
    var otherReference: [UsageCache.LegacyUsageVector: Set<String>]?
    var unknownReference: [UsageCache.LegacyUsageVector: Set<String>]?
    var identifiedReference: [String: [String]]?
    mutating func identifyAnonymous(in migrated: inout UsageSnapshot) throws {
        guard migrated.events.contains(where: { $0.sourceEventID == nil }) else { return }
        if identifiedReference == nil {
            let reference =
                FileManager.default.fileExists(atPath: archiveURL.path)
                ? try UsageArchive.events(at: archiveURL, excludingLegacy: true) : []
            var identities: [String: [String]] = [:]
            for event in reference {
                try Task.checkCancellation()
                guard let id = event.sourceEventID else { continue }
                let fingerprint = try UsageIdentity.fingerprint(event)
                identities["fingerprint|" + fingerprint, default: []].append(id)
                if let scope = UsageCache.legacyProducerScope(event) {
                    identities["source|" + scope + "|" + fingerprint, default: []].append(id)
                }
            }
            identifiedReference = identities
        }
        var occurrences: [String: Int] = [:]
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
            guard let ids = identifiedReference?[identity] else { continue }
            var ordinal = occurrences[identity, default: 0]
            while ordinal < ids.count && matchedIDs.contains(event.tool.rawValue + "|" + ids[ordinal]) {
                ordinal += 1
            }
            occurrences[identity] = ordinal + 1
            guard ordinal < ids.count else { continue }
            migrated.events[index].sourceEventID = ids[ordinal]
            matchedIDs.insert(event.tool.rawValue + "|" + ids[ordinal])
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
