import Foundation

public enum Aggregation {
    public static func range(
        preset: PeriodPreset, from: Date, to end: Date, now: Date = Date(), calendar: Calendar = .current
    ) -> ClosedRange<Date> {
        if preset == .custom {
            return min(from, end)...max(from, end)
        }
        guard let components = preset.duration, let start = calendar.date(byAdding: components, to: now) else {
            return from...end
        }
        return start...now
    }

    public static func granularity(for range: ClosedRange<Date>) -> BucketGranularity {
        let seconds = range.upperBound.timeIntervalSince(range.lowerBound)
        return seconds <= (92 * 86400 + 3600) ? .hour : .day
    }

    public static func filtered(_ events: [TokenEvent], range: ClosedRange<Date>, tools: Set<ToolID>) -> [TokenEvent] {
        Array(lazyFiltered(events, range: range, tools: tools))
    }

    static func lazyFiltered(
        _ events: [TokenEvent], range: ClosedRange<Date>, tools: Set<ToolID>
    ) -> LazyFilterSequence<[TokenEvent]> {
        events.lazy.filter { event in
            tools.contains(event.tool) && range.contains(event.date)
        }
    }

    public static func buckets(
        events: [TokenEvent],
        range: ClosedRange<Date>,
        tools: Set<ToolID>,
        calendar: Calendar = .current
    ) -> [TimeBucket] {
        let granularity = granularity(for: range)
        var totals: [BucketKey: Int] = [:]
        var floorCache: [Int: Date] = [:]
        let divisor: Double = granularity == .hour ? 3600 : 86400
        for event in lazyFiltered(events, range: range, tools: tools) {
            let offset = Double(calendar.timeZone.secondsFromGMT(for: event.date))
            let slot = Int((event.date.timeIntervalSince1970 + offset) / divisor)
            let floored: Date
            if let cached = floorCache[slot] {
                floored = cached
            } else {
                floored = floor(event.date, granularity: granularity, calendar: calendar)
                floorCache[slot] = floored
            }
            let key = BucketKey(date: floored, tool: event.tool)
            totals[key, default: 0] += event.total
        }
        return totals
            .map { TimeBucket(date: max($0.key.date, range.lowerBound), tool: $0.key.tool, tokens: $0.value) }
            .sorted { lhs, rhs in
                if lhs.date != rhs.date {
                    return lhs.date < rhs.date
                }
                return lhs.tool.rawValue < rhs.tool.rawValue
            }
    }

    public static func combinedBuckets(from buckets: [TimeBucket]) -> [(date: Date, tokens: Int)] {
        var totals: [Date: Int] = [:]
        for bucket in buckets {
            totals[bucket.date, default: 0] += bucket.tokens
        }
        return totals.keys.sorted().map { ($0, totals[$0] ?? 0) }
    }

    public static func cumulative(from buckets: [TimeBucket]) -> [(date: Date, tokens: Int)] {
        var running = 0
        return combinedBuckets(from: buckets).map { date, tokens in
            running += tokens
            return (date, running)
        }
    }

    /// Preenche cada slot do período com 0 quando não há eventos — evita diagonal no gráfico de linha.
    public static func denseBuckets(
        from buckets: [TimeBucket],
        range: ClosedRange<Date>,
        tools: Set<ToolID>,
        calendar: Calendar = .current
    ) -> [TimeBucket] {
        let granularity = granularity(for: range)
        var byTool: [ToolID: [Date: Int]] = [:]
        for bucket in buckets where tools.contains(bucket.tool) {
            byTool[bucket.tool, default: [:]][max(bucket.date, range.lowerBound), default: 0] += bucket.tokens
        }
        let orderedTools = tools.sorted { $0.rawValue < $1.rawValue }
        guard !orderedTools.isEmpty else { return [] }
        let start = floor(range.lowerBound, granularity: granularity, calendar: calendar)
        let end = floor(range.upperBound, granularity: granularity, calendar: calendar)
        var result: [TimeBucket] = []
        result.reserveCapacity(
            orderedTools.count * max(1, Int(end.timeIntervalSince(start) / (granularity == .hour ? 3600 : 86400)) + 1))
        var cursor = start
        while cursor <= end {
            for tool in orderedTools {
                result.append(
                    TimeBucket(
                        date: max(cursor, range.lowerBound), tool: tool,
                        tokens: byTool[tool]?[max(cursor, range.lowerBound)] ?? 0))
            }
            let component: Calendar.Component = granularity == .hour ? .hour : .day
            guard let next = calendar.date(byAdding: component, value: 1, to: cursor), next > cursor else {
                break
            }
            cursor = next
        }
        return result
    }

    /// Mesma ideia para modelos: buracos viram 0, sem reta diagonal.
    public static func denseModelPoints(
        from points: [ModelPoint],
        range: ClosedRange<Date>,
        models: Set<String>,
        calendar: Calendar = .current
    ) -> [ModelPoint] {
        let granularity = granularity(for: range)
        var byModel: [String: [Date: Int]] = [:]
        for point in points where models.contains(point.model) {
            byModel[point.model, default: [:]][max(point.date, range.lowerBound), default: 0] += point.tokens
        }
        let ordered = models.sorted()
        guard !ordered.isEmpty else { return [] }
        let start = floor(range.lowerBound, granularity: granularity, calendar: calendar)
        let end = floor(range.upperBound, granularity: granularity, calendar: calendar)
        var result: [ModelPoint] = []
        var cursor = start
        while cursor <= end {
            for model in ordered {
                result.append(
                    ModelPoint(
                        date: max(cursor, range.lowerBound), model: model,
                        tokens: byModel[model]?[max(cursor, range.lowerBound)] ?? 0))
            }
            let component: Calendar.Component = granularity == .hour ? .hour : .day
            guard let next = calendar.date(byAdding: component, value: 1, to: cursor), next > cursor else {
                break
            }
            cursor = next
        }
        return result
    }

    /// Acumulado denso: nos buracos mantém o valor (degrau), nunca desce nem sobe em diagonal.
    public static func denseCumulative(
        from buckets: [TimeBucket],
        range: ClosedRange<Date>,
        calendar: Calendar = .current
    ) -> [(date: Date, tokens: Int)] {
        let granularity = granularity(for: range)
        var byDate: [Date: Int] = [:]
        for bucket in buckets {
            byDate[max(bucket.date, range.lowerBound), default: 0] += bucket.tokens
        }
        let start = floor(range.lowerBound, granularity: granularity, calendar: calendar)
        let end = floor(range.upperBound, granularity: granularity, calendar: calendar)
        var running = 0
        var result: [(date: Date, tokens: Int)] = []
        var cursor = start
        while cursor <= end {
            running += byDate[max(cursor, range.lowerBound)] ?? 0
            result.append((max(cursor, range.lowerBound), running))
            let component: Calendar.Component = granularity == .hour ? .hour : .day
            guard let next = calendar.date(byAdding: component, value: 1, to: cursor), next > cursor else {
                break
            }
            cursor = next
        }
        return result
    }

    public static func totalsByTool(
        events: [TokenEvent],
        range: ClosedRange<Date>
    ) -> [ToolID: TokenTotals] {
        var result: [ToolID: TokenTotals] = [:]
        for event in events where range.contains(event.date) {
            var current = result[event.tool] ?? TokenTotals()
            current.input += event.input
            current.output += event.output
            current.total += event.total
            result[event.tool] = current
        }
        return result
    }

    public static func totals(events: [TokenEvent], range: ClosedRange<Date>, tools: Set<ToolID>) -> TokenTotals {
        var input = 0
        var output = 0
        var total = 0
        for event in lazyFiltered(events, range: range, tools: tools) {
            input += event.input
            output += event.output
            total += event.total
        }
        return TokenTotals(input: input, output: output, total: total)
    }

    public static func resolvedRange(
        global: ClosedRange<Date>,
        panel: ChartPanel,
        events: [TokenEvent],
        now: Date = Date()
    ) -> ClosedRange<Date> {
        let base: ClosedRange<Date>
        if panel.usesCustomScale {
            if panel.scalePreset == .custom {
                base = min(panel.scaleFrom, panel.scaleTo)...max(panel.scaleFrom, panel.scaleTo)
            } else {
                base = panel.scaleFrom...panel.scaleTo
            }
        } else {
            base = global
        }
        guard panel.bestFit else { return base }
        return trimLeadingEmpty(events: events, range: base, tools: panel.tools)
    }

    public static func trimLeadingEmpty(
        events: [TokenEvent],
        range: ClosedRange<Date>,
        tools: Set<ToolID>
    ) -> ClosedRange<Date> {
        var first = range.upperBound
        var count = 0
        for event in lazyFiltered(events, range: range, tools: tools) {
            first = min(first, event.date)
            count += 1
        }
        guard count >= 2, first > range.lowerBound else { return range }
        return first...range.upperBound
    }

    public static func floor(_ date: Date, granularity: BucketGranularity, calendar: Calendar) -> Date {
        switch granularity {
        case .hour:
            return calendar.date(from: calendar.dateComponents([.year, .month, .day, .hour], from: date)) ?? date
        case .day:
            return calendar.startOfDay(for: date)
        }
    }

}

private struct BucketKey: Hashable {
    var date: Date
    var tool: ToolID
}
