import Foundation

public enum Aggregation {
    public static func range(preset: PeriodPreset, from: Date, to: Date, now: Date = Date(), calendar: Calendar = .current) -> ClosedRange<Date> {
        if preset == .custom {
            return min(from, to)...max(from, to)
        }
        guard let components = preset.duration, let start = calendar.date(byAdding: components, to: now) else {
            return from...to
        }
        return start...now
    }

    public static func granularity(for range: ClosedRange<Date>) -> BucketGranularity {
        let hours = range.upperBound.timeIntervalSince(range.lowerBound) / 3600
        return hours <= 48 ? .hour : .day
    }

    public static func filtered(_ events: [TokenEvent], range: ClosedRange<Date>, tools: Set<ToolID>) -> [TokenEvent] {
        events.filter { event in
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
        for event in filtered(events, range: range, tools: tools) {
            let key = BucketKey(date: floor(event.date, granularity: granularity, calendar: calendar), tool: event.tool)
            totals[key, default: 0] += event.total
        }
        return totals
            .map { TimeBucket(date: $0.key.date, tool: $0.key.tool, tokens: $0.value) }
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

    public static func heatmapCells(
        events: [TokenEvent],
        range: ClosedRange<Date>,
        tools: Set<ToolID>,
        calendar: Calendar = .current
    ) -> (cells: [HeatmapCell], max: Int, rows: Int, columns: Int, rowLabels: [String]) {
        let granularity = granularity(for: range)
        let combined = combinedBuckets(from: buckets(events: events, range: range, tools: tools, calendar: calendar))
        let byDate = Dictionary(uniqueKeysWithValues: combined.map { ($0.date, $0.tokens) })
        var calendar = calendar
        calendar.firstWeekday = 2

        if granularity == .hour {
            let start = calendar.date(from: calendar.dateComponents([.year, .month, .day, .hour], from: range.lowerBound)) ?? range.lowerBound
            let end = range.upperBound
            var cells: [HeatmapCell] = []
            var cursor = start
            var maxTokens = 0
            var column = 0
            var lastDay = calendar.component(.day, from: start)
            while cursor <= end {
                let day = calendar.component(.day, from: cursor)
                if day != lastDay {
                    column += 1
                    lastDay = day
                }
                let hour = calendar.component(.hour, from: cursor)
                let tokens = byDate[floor(cursor, granularity: .hour, calendar: calendar)] ?? 0
                maxTokens = max(maxTokens, tokens)
                cells.append(HeatmapCell(date: cursor, tokens: tokens, weekIndex: column, rowIndex: hour))
                cursor = calendar.date(byAdding: .hour, value: 1, to: cursor) ?? end.addingTimeInterval(1)
            }
            let labels = (0..<24).map { String(format: "%02dh", $0) }
            return (cells, maxTokens, 24, max(column + 1, 1), labels)
        }

        let startDay = calendar.startOfDay(for: range.lowerBound)
        let endDay = calendar.startOfDay(for: range.upperBound)
        let weekday = calendar.component(.weekday, from: startDay)
        let mondayOffset = (weekday + 5) % 7
        let gridStart = calendar.date(byAdding: .day, value: -mondayOffset, to: startDay) ?? startDay
        var cells: [HeatmapCell] = []
        var maxTokens = 0
        var cursor = gridStart
        var column = 0
        while cursor <= endDay {
            let row = (calendar.component(.weekday, from: cursor) + 5) % 7
            if row == 0 && cursor != gridStart {
                column += 1
            }
            let inRange = cursor >= startDay && cursor <= endDay
            let tokens = inRange ? (byDate[cursor] ?? 0) : 0
            maxTokens = max(maxTokens, tokens)
            cells.append(HeatmapCell(date: cursor, tokens: inRange ? tokens : -1, weekIndex: column, rowIndex: row))
            cursor = calendar.date(byAdding: .day, value: 1, to: cursor) ?? endDay.addingTimeInterval(1)
        }
        return (cells, maxTokens, 7, max(column + 1, 1), ["Seg", "Ter", "Qua", "Qui", "Sex", "Sáb", "Dom"])
    }

    public static func totals(events: [TokenEvent], range: ClosedRange<Date>, tools: Set<ToolID>) -> (input: Int, output: Int, total: Int) {
        let selected = filtered(events, range: range, tools: tools)
        let input = selected.reduce(0) { $0 + $1.input }
        let output = selected.reduce(0) { $0 + $1.output }
        let total = selected.reduce(0) { $0 + $1.total }
        return (input, output, total)
    }

    public static func resolvedRange(
        global: ClosedRange<Date>,
        panel: ChartPanel,
        events: [TokenEvent],
        now: Date = Date()
    ) -> ClosedRange<Date> {
        let base: ClosedRange<Date>
        if panel.usesCustomScale {
            base = range(preset: panel.scalePreset, from: panel.scaleFrom, to: panel.scaleTo, now: now)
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
        let selected = filtered(events, range: range, tools: tools).sorted { $0.date < $1.date }
        guard selected.count >= 2 else { return range }
        let first = selected[0].date
        if first <= range.lowerBound {
            return range
        }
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

public enum HeatmapLayout {
    public static let minCell = 8.0
    public static let gap = 3.0
    public static let labelWidth = 28.0
    public static let minHeight = 320.0

    public static func cell(
        availableWidth: Double,
        availableHeight: Double,
        columns: Int,
        rows: Int
    ) -> (width: Double, height: Double) {
        let cols = Double(max(columns, 1))
        let rowCount = Double(max(rows, 1))
        let width = max(minCell, availableWidth / cols - gap)
        let height = max(minCell, availableHeight / rowCount - gap)
        return (width, height)
    }
}

private struct BucketKey: Hashable {
    var date: Date
    var tool: ToolID
}
