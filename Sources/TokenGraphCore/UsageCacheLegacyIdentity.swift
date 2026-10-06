import Foundation

extension UsageCache {
    struct LegacyUsageVector: Hashable {
        let tool: ToolID
        let model: String
        let input: Int
        let output: Int
        let cache: Int
        let total: Int
        let scope: String?

        init(_ event: TokenEvent, includeScope: Bool = true) {
            tool = event.tool
            model = Aggregation.normalizedModel(event.model)
            input = event.input
            output = event.output
            cache = event.cache
            total = event.total
            scope = includeScope ? UsageCache.legacyProducerScope(event) : nil
        }
    }

    static func recordLegacyReadFailure(
        _ error: Error, source: URL, archive: URL,
        stamp: FileStamp? = nil, content: Data? = nil, replay: Bool = false
    ) throws {
        let warning =
            "Cache legado nao importado (\(source.lastPathComponent)): \(error.localizedDescription)"
        AppLog.cache.error("\(warning, privacy: .public)")
        if replay {
            guard let stamp else { throw UsageArchive.Failure.invalidEvent }
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            let detail = "\(warning) [stamp: \(try UsageArchive.jsonString(stamp, encoder: encoder))]"
            try UsageArchive.recordLegacyReplayFailure(
                path: source.path, stamp: stamp, detail: detail, at: archive)
            return
        }
        try UsageArchive.recordLegacyFailure(
            path: source.path, detail: warning, at: archive,
            stamp: stamp, content: content)
    }

    static func legacyProducerScope(_ event: TokenEvent) -> String? {
        guard let path = event.metadata?.sourcePath else { return nil }
        return UsageIdentity.rolloutID(path) ?? path
    }

    static func rolloutTotals(_ events: [TokenEvent]) throws -> [String: [Int]] {
        var totals: [String: [Int]] = [:]
        for event in events where event.tool == .codex {
            try Task.checkCancellation()
            guard let scope = UsageIdentity.rolloutID(event.metadata?.sourcePath) else { continue }
            var value = totals[scope] ?? [0, 0, 0, 0]
            for (index, count) in [event.input, event.output, event.cache, event.total].enumerated() {
                let next = value[index].addingReportingOverflow(count)
                guard count >= 0, !next.overflow else { throw UsageArchive.Failure.invalidEvent }
                value[index] = next.partialValue
            }
            totals[scope] = value
        }
        return totals
    }

    static func scopedLegacyIdentity(_ event: TokenEvent) throws -> String? {
        guard let path = event.metadata?.sourcePath else { return nil }
        let file = URL(fileURLWithPath: path)
        let name = file.deletingPathExtension().lastPathComponent
        let hasRolloutID =
            file.pathExtension.lowercased() == "jsonl" && name.hasPrefix("rollout-")
            && UUID(uuidString: String(name.suffix(36))) != nil
        let scope = hasRolloutID ? name : path
        return scope + "|" + (try UsageIdentity.fingerprint(event, normalizedModel: ""))
    }

    static func legacyCanonicalEvents(in events: [TokenEvent]) throws -> [String: TokenEvent] {
        var unique: [String: TokenEvent] = [:]
        var ambiguous: Set<String> = []
        for event in events {
            try Task.checkCancellation()
            guard let key = try scopedLegacyIdentity(event), !ambiguous.contains(key) else { continue }
            if unique[key] != nil {
                unique[key] = nil
                ambiguous.insert(key)
            } else {
                unique[key] = event
            }
        }
        return unique
    }

    static func prepareLegacyMigration(_ original: UsageSnapshot) -> UsageSnapshot {
        var snapshot = original
        normalizeLegacySnapshot(&snapshot)
        return snapshot
    }

    static func normalizeLegacySnapshot(_ snapshot: inout UsageSnapshot) {
        guard snapshot.version < 13 else { return }
        if snapshot.hasValidFileRanges, let ranges = snapshot.fileRanges {
            for (path, range) in ranges {
                for index in range {
                    if snapshot.events[index].metadata == nil {
                        snapshot.events[index].metadata = UsageMetadata()
                    }
                    snapshot.events[index].metadata?.sourcePath = path
                }
            }
        }
        for index in snapshot.events.indices where snapshot.events[index].tool == .opencodex {
            let event = snapshot.events[index]
            let sum = event.input.addingReportingOverflow(event.output)
            guard !sum.overflow, sum.partialValue > event.total,
                event.input >= event.cache
            else { continue }
            // O escritor OpenCodex ja inclui cache no input e reasoning no output.
            // Os leitores anteriores a v13 somavam novamente; TOTAL e preservado.
            let input = event.input - event.cache
            guard input <= event.total else { continue }
            let output = event.total - input
            guard output <= event.output else { continue }
            snapshot.events[index].input = input
            snapshot.events[index].output = output
        }
    }

}
