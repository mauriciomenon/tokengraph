import Foundation

/// Origem do uso na barra lateral e nos graficos de origem.
extension UsageStore {
    public func isOriginEnabled(_ kind: UsageOrigin.Kind) -> Bool {
        !settings.disabledOrigins.contains(kind.rawValue)
    }

    public func setOriginEnabled(_ kind: UsageOrigin.Kind, enabled: Bool) {
        perform {
            var origins = settings.disabledOrigins.filter { $0 != kind.rawValue }
            if !enabled { origins.append(kind.rawValue) }
            settings.disabledOrigins = UsageOrigin.Kind.allCases.map(\.rawValue).filter(origins.contains)
        }
    }

    /// Totais do periodo por classe, sem o filtro de origem (a classe desligada
    /// continua mostrando quanto pesa).
    public func originTotals(range: ClosedRange<Date>) -> [UsageOrigin.Kind: TokenTotals] {
        memoized("originTotals|\(range.lowerBound.timeIntervalSince1970)|\(range.upperBound.timeIntervalSince1970)") {
            Aggregation.originTotals(events: toolEvents, range: range)
        }
    }

    public func originBuckets(
        range: ClosedRange<Date>, tools: Set<ToolID>, detailed: Bool, interval: SampleInterval? = nil
    ) -> [ModelPoint] {
        let toolKey = tools.map(\.rawValue).sorted().joined(separator: ",")
        let key = "originBuckets|\(range.lowerBound.timeIntervalSince1970)|\(range.upperBound.timeIntervalSince1970)|"
            + "\(toolKey)|\(detailed)|\(interval?.rawValue ?? "auto")"
        return memoized(key) {
            Aggregation.originBuckets(
                events: activeEvents, range: range, tools: tools, detailed: detailed, interval: interval)
        }
    }
}
