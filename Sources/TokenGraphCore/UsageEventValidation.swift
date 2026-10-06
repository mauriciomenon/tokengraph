import Foundation

enum UsageEventValidation {
    static func validate(_ event: TokenEvent) throws {
        guard event.input >= 0, event.output >= 0, event.cache >= 0, event.total >= 0,
              event.cache <= event.input, event.date.timeIntervalSince1970.isFinite,
              event.date >= Date.distantPast, event.date <= Date.distantFuture else {
            throw UsageArchive.Failure.invalidEvent
        }
        if let identity = event.sourceEventID, identity.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            throw UsageArchive.Failure.invalidEvent
        }
        guard let metadata = event.metadata else { return }
        let counts = [metadata.reasoningTokens, metadata.cacheReadTokens, metadata.cacheWriteTokens]
        guard counts.compactMap({ $0 }).allSatisfy({ $0 >= 0 }) else {
            throw UsageArchive.Failure.invalidEvent
        }
        if let duration = metadata.durationMilliseconds, !duration.isFinite || duration < 0 {
            throw UsageArchive.Failure.invalidEvent
        }
        try autoreleasepool {
            let evidence = [metadata.rawUsageJSON, metadata.sourceUsageJSON, metadata.sourceTimestampsJSON]
            for json in evidence.compactMap({ $0 }) {
                guard JSONValue.object(JSONValue.parse(Data(json.utf8))) != nil else {
                    throw UsageArchive.Failure.invalidEvent
                }
            }
        }
        try validateTimestamp(metadata, date: event.date)
    }

    static func validateTimestamp(_ metadata: UsageMetadata, date: Date) throws {
        guard let field = metadata.eventDateField else { return }
        try autoreleasepool {
            guard !field.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  let json = metadata.sourceTimestampsJSON,
                  let timestamps = JSONValue.object(JSONValue.parse(Data(json.utf8))) else {
                throw UsageArchive.Failure.invalidEvent
            }
            var value: Any? = timestamps
            for component in field.split(separator: ".", omittingEmptySubsequences: false) {
                value = JSONValue.object(value)?[String(component)]
            }
            guard let reported = JSONValue.date(value) ?? DatabaseUsage.date(value as? String) else {
                throw UsageArchive.Failure.invalidEvent
            }
            let timestamp = date.timeIntervalSinceReferenceDate
            let reportedTimestamp = reported.timeIntervalSinceReferenceDate
            let tolerance = max(0.000002, max(timestamp.ulp, reportedTimestamp.ulp))
            guard abs(timestamp - reportedTimestamp) <= tolerance else {
                throw UsageArchive.Failure.invalidEvent
            }
        }
    }
}
