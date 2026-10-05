import Foundation

extension LegacyMigrationReference {
    mutating func uncertainOverlaps(original: LegacyMigrationInput, migrated: UsageSnapshot) throws -> Set<
        String
    > {
        var overlaps: Set<String> = []
        if otherReference == nil {
            let tools = Set(ToolID.allCases).subtracting([.codex])
            let reference =
                FileManager.default.fileExists(atPath: archiveURL.path)
                ? try UsageArchive.events(at: archiveURL, tools: tools, excludingLegacy: true) : []
            var vectors: [UsageCache.LegacyUsageVector: Set<String>] = [:]
            var unknown: [UsageCache.LegacyUsageVector: Set<String>] = [:]
            for event in reference {
                try Task.checkCancellation()
                let fingerprint = try UsageIdentity.fingerprint(event)
                let global = UsageCache.LegacyUsageVector(event, includeScope: false)
                vectors[global, default: []].insert(fingerprint)
                if UsageCache.legacyProducerScope(event) != nil {
                    vectors[UsageCache.LegacyUsageVector(event), default: []].insert(fingerprint)
                } else {
                    unknown[global, default: []].insert(fingerprint)
                }
            }
            otherReference = vectors
            unknownReference = unknown
        }
        for event in migrated.events where event.tool != .codex && event.sourceEventID == nil {
            let candidates =
                otherReference?[UsageCache.LegacyUsageVector(event)]
                ?? unknownReference?[UsageCache.LegacyUsageVector(event, includeScope: false)]
            guard let candidates else { continue }
            let fingerprint = try UsageIdentity.fingerprint(event)
            if !candidates.contains(fingerprint) { overlaps.insert(fingerprint) }
        }
        try includeOpenCodexOverlaps(original: original, migrated: migrated, overlaps: &overlaps)
        return overlaps
    }

    func includeOpenCodexOverlaps(
        original: LegacyMigrationInput, migrated: UsageSnapshot, overlaps: inout Set<String>
    ) throws {
        // Um SQLite gravado fora do migrador pode conter a soma antiga
        // OpenCodex. Preservar a correcao em quarentena evita somar a
        // mesma chamada novamente sem reescrever o registro atual.
        for index in migrated.events.indices
        where migrated.events[index].tool == .opencodex
            && migrated.events[index].sourceEventID == nil {
            let event = migrated.events[index]
            guard let originalCounters = original.openCodexCounters[index],
                event.input != originalCounters.input || event.output != originalCounters.output
            else { continue }
            var before = event
            before.input = originalCounters.input
            before.output = originalCounters.output
            let previous =
                otherReference?[UsageCache.LegacyUsageVector(before)]
                ?? unknownReference?[UsageCache.LegacyUsageVector(before, includeScope: false)]
            guard previous?.contains(try UsageIdentity.fingerprint(before)) == true else { continue }
            let fingerprint = try UsageIdentity.fingerprint(event)
            let current =
                otherReference?[UsageCache.LegacyUsageVector(event)]
                ?? unknownReference?[UsageCache.LegacyUsageVector(event, includeScope: false)]
            if current?.contains(fingerprint) != true { overlaps.insert(fingerprint) }
        }
    }
}
