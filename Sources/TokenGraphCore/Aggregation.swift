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
        let seconds = range.upperBound.timeIntervalSince(range.lowerBound)
        return seconds <= (92 * 86400 + 3600) ? .hour : .day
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
        var floorCache: [Int: Date] = [:]
        let divisor: Double = granularity == .hour ? 3600 : 86400
        for event in filtered(events, range: range, tools: tools) {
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
            let firstDay = calendar.startOfDay(for: range.lowerBound)
            let lastDay = calendar.startOfDay(for: range.upperBound)
            let gridEnd = calendar.date(byAdding: .hour, value: 23, to: lastDay) ?? range.upperBound
            var merged: [String: (date: Date, tokens: Int, column: Int, row: Int)] = [:]
            var consumedHours: Set<Date> = []
            var cursor = firstDay
            var maxTokens = 0
            var column = 0
            var lastDayNumber = calendar.component(.day, from: firstDay)
            while cursor <= gridEnd {
                let day = calendar.component(.day, from: cursor)
                if day != lastDayNumber {
                    column += 1
                    lastDayNumber = day
                }
                let hour = calendar.component(.hour, from: cursor)
                let row = hour / 2
                let floored = floor(cursor, granularity: .hour, calendar: calendar)
                let hourEnd = calendar.date(byAdding: .hour, value: 1, to: cursor) ?? cursor.addingTimeInterval(3600)
                let inRange = cursor <= range.upperBound && hourEnd > range.lowerBound
                let tokens: Int
                if !inRange {
                    tokens = -1
                } else if consumedHours.contains(floored) {
                    tokens = 0
                } else {
                    tokens = byDate[floored] ?? 0
                    consumedHours.insert(floored)
                }
                let key = "\(column)-\(row)"
                if var current = merged[key] {
                    if tokens >= 0 {
                        current.tokens = max(current.tokens, 0) + tokens
                    }
                    merged[key] = current
                } else {
                    merged[key] = (cursor, tokens, column, row)
                }
                cursor = calendar.date(byAdding: .hour, value: 1, to: cursor) ?? gridEnd.addingTimeInterval(1)
            }
            let cells = merged.values.map { item in
                maxTokens = max(maxTokens, item.tokens)
                return HeatmapCell(date: item.date, tokens: item.tokens, weekIndex: item.column, rowIndex: item.row)
            }
            let labels = (0..<12).map { String(format: "%02dh", $0 * 2) }
            return (cells, maxTokens, 12, max(column + 1, 1), labels)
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

    public static func insights(
        events: [TokenEvent],
        range: ClosedRange<Date>,
        tools: Set<ToolID>,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> HeatmapInsights {
        let selected = filtered(events, range: range, tools: tools)
        let mostUsed = topModel(in: selected)
        let anchor = min(now, range.upperBound)
        let recentStart = calendar.startOfDay(for: calendar.date(byAdding: .day, value: -29, to: anchor) ?? anchor)
        let recentUsed = topModel(in: selected.filter { $0.date >= recentStart })
        var dayCache: [Int: Date] = [:]
        var daySet = Set<Date>()
        for event in selected where event.total > 0 {
            let dayOffset = Double(calendar.timeZone.secondsFromGMT(for: event.date))
            let slot = Int((event.date.timeIntervalSince1970 + dayOffset) / 86400)
            let day: Date
            if let cached = dayCache[slot] {
                day = cached
            } else {
                day = calendar.startOfDay(for: event.date)
                dayCache[slot] = day
            }
            daySet.insert(day)
        }
        let days = daySet.sorted()
        return HeatmapInsights(
            mostUsed: mostUsed,
            recentUsed: recentUsed,
            longestStreak: longestStreak(days: days, calendar: calendar),
            currentStreak: currentStreak(days: days, end: calendar.startOfDay(for: min(now, range.upperBound)), calendar: calendar)
        )
    }

    private static let modelProviderPrefixes: Set<String> = [
        "zai-org", "z-ai", "zai", "opencode-go", "xai", "tencent", "cohere",
        "nvidia", "minimaxai", "google", "anthropic", "openai", "meta-llama",
        "meta", "deepseek", "mistralai", "mistral", "qwen", "amazon",
        "microsoft", "moonshotai", "kimi", "openrouter",
    ]

    private static let modelGenericRemainders: Set<String> = ["free", "auto", "router", "latest", ""]

    static func normalizedModel(_ name: String) -> String {
        var text = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if let slash = text.firstIndex(of: "/") {
            let prefix = text[..<slash].lowercased()
            let remainder = text[text.index(after: slash)...].lowercased()
            if modelProviderPrefixes.contains(prefix), !modelGenericRemainders.contains(remainder) {
                text = String(text[text.index(after: slash)...])
            }
        }
        if let colon = text.firstIndex(of: ":") {
            let suffix = text[colon...].lowercased()
            if suffix == ":free" || suffix == ":beta" {
                text = String(text[..<colon])
            }
        }
        text = text.lowercased()
        if text.count > 9 {
            let suffix = text.suffix(9)
            if suffix.first == "-", suffix.dropFirst().allSatisfy(\.isNumber) {
                text = String(text.dropLast(9))
            }
        }
        return text
    }

    private static func topModel(in events: [TokenEvent]) -> ModelStat? {
        var totals: [String: Int] = [:]
        var normCache: [String: String] = [:]
        for event in events {
            let name = cachedNormalizedModel(event.model, cache: &normCache)
            guard !name.isEmpty else { continue }
            totals[name, default: 0] += event.total
        }
        guard let best = totals.max(by: { $0.value < $1.value }), best.value > 0 else {
            return nil
        }
        return ModelStat(name: best.key, tokens: best.value)
    }

    private static func cachedNormalizedModel(_ raw: String, cache: inout [String: String]) -> String {
        if let cached = cache[raw] { return cached }
        let normalized = normalizedModel(raw)
        cache[raw] = normalized
        return normalized
    }

    private static func longestStreak(days: [Date], calendar: Calendar) -> Int {
        guard let first = days.first else { return 0 }
        var longest = 1
        var running = 1
        var previous = first
        for day in days.dropFirst() {
            if let next = calendar.date(byAdding: .day, value: 1, to: previous), next == day {
                running += 1
                longest = max(longest, running)
            } else {
                running = 1
            }
            previous = day
        }
        return longest
    }

    private static func currentStreak(days: [Date], end: Date, calendar: Calendar) -> Int {
        guard let last = days.last else { return 0 }
        if last != end, calendar.date(byAdding: .day, value: 1, to: last) != end {
            return 0
        }
        var current = 1
        var cursor = last
        for day in days.dropLast().reversed() {
            guard calendar.date(byAdding: .day, value: 1, to: day) == cursor else { break }
            current += 1
            cursor = day
        }
        return current
    }

    public static func headingMarks(
        cells: [HeatmapCell],
        columns: Int,
        rows: Int,
        calendar: Calendar = .current
    ) -> [(column: Int, text: String)] {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "pt_BR")
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = rows > 7 ? "dd/MM" : "MMM"
        var marks: [(column: Int, text: String)] = []
        var last = ""
        for column in 0..<columns {
            guard let cell = cells.first(where: { $0.weekIndex == column && $0.rowIndex == 0 })
                    ?? cells.first(where: { $0.weekIndex == column }) else {
                continue
            }
            let text = formatter.string(from: cell.date)
            if text != last {
                marks.append((column, text))
                last = text
            }
        }
        return marks
    }

    public static func totalsByTool(
        events: [TokenEvent],
        range: ClosedRange<Date>
    ) -> [ToolID: (input: Int, output: Int, total: Int)] {
        var result: [ToolID: (input: Int, output: Int, total: Int)] = [:]
        for event in events where range.contains(event.date) {
            var current = result[event.tool] ?? (0, 0, 0)
            current.input += event.input
            current.output += event.output
            current.total += event.total
            result[event.tool] = current
        }
        return result
    }

    public static func modelGrandTotal(
        events: [TokenEvent],
        range: ClosedRange<Date>,
        tools: Set<ToolID>
    ) -> Int {
        var normCache: [String: String] = [:]
        var sum = 0
        for event in filtered(events, range: range, tools: tools) {
            if !cachedNormalizedModel(event.model, cache: &normCache).isEmpty {
                sum += event.total
            }
        }
        return sum
    }

    public static func modelBars(
        events: [TokenEvent],
        range: ClosedRange<Date>,
        tools: Set<ToolID>,
        limit: Int = 12
    ) -> [ModelStat] {
        var totals: [String: Int] = [:]
        var normCache: [String: String] = [:]
        for event in filtered(events, range: range, tools: tools) {
            let name = cachedNormalizedModel(event.model, cache: &normCache)
            guard !name.isEmpty else { continue }
            totals[name, default: 0] += event.total
        }
        let rows = totals
            .map { ModelStat(name: $0.key, tokens: $0.value) }
            .sorted { lhs, rhs in
                if lhs.tokens != rhs.tokens {
                    return lhs.tokens > rhs.tokens
                }
                return lhs.name.localizedCompare(rhs.name) == .orderedAscending
            }
        let grand = rows.reduce(0) { $0 + $1.tokens }
        guard grand > 0 else { return rows }
        let cutoff = max(1, grand / 100)
        var significant = rows.filter { $0.tokens >= cutoff }
        if significant.count < 5 {
            significant = Array(rows.prefix(5))
        }
        let cap = max(1, limit)
        if significant.count > cap {
            significant = Array(significant.prefix(cap))
        }
        return significant
    }

    public static func modelBuckets(
        events: [TokenEvent],
        range: ClosedRange<Date>,
        tools: Set<ToolID>,
        topModels: Set<String>,
        calendar: Calendar = .current
    ) -> [ModelPoint] {
        guard !topModels.isEmpty else { return [] }
        let granularity = granularity(for: range)
        let divisor: Double = granularity == .hour ? 3600 : 86400
        var floorCache: [Int: Date] = [:]
        var normCache: [String: String] = [:]
        var totals: [ModelBucketKey: Int] = [:]
        for event in filtered(events, range: range, tools: tools) {
            let name = cachedNormalizedModel(event.model, cache: &normCache)
            guard topModels.contains(name) else { continue }
            let offset = Double(calendar.timeZone.secondsFromGMT(for: event.date))
            let slot = Int((event.date.timeIntervalSince1970 + offset) / divisor)
            let floored: Date
            if let cached = floorCache[slot] {
                floored = cached
            } else {
                floored = floor(event.date, granularity: granularity, calendar: calendar)
                floorCache[slot] = floored
            }
            totals[ModelBucketKey(date: floored, model: name), default: 0] += event.total
        }
        return totals
            .map { ModelPoint(date: $0.key.date, model: $0.key.model, tokens: $0.value) }
            .sorted { lhs, rhs in
                if lhs.date != rhs.date {
                    return lhs.date < rhs.date
                }
                return lhs.model < rhs.model
            }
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

    public static func heatmapColumnCaption(columns: Int, range: ClosedRange<Date>) -> String {
        let unit = granularity(for: range) == .hour ? "dias" : "semanas"
        return "\(columns) \(unit)"
    }

    /// Passo do eixo X: 2h quando o intervalo cabe; senão 1/4, 1/3 ou 1/2 dia; depois dia/semana.
    public static func axisStep(for range: ClosedRange<Date>) -> TimeInterval {
        let duration = max(range.upperBound.timeIntervalSince(range.lowerBound), 3600)
        let twoHours: TimeInterval = 2 * 3600
        let quarterDay: TimeInterval = 6 * 3600
        let thirdDay: TimeInterval = 8 * 3600
        let halfDay: TimeInterval = 12 * 3600
        let day: TimeInterval = 86400
        let maxTicks = 16.0
        if granularity(for: range) == .hour {
            let candidates: [TimeInterval] = [twoHours, quarterDay, thirdDay, halfDay, day, 2 * day, 7 * day]
            return candidates.first { duration / $0 <= maxTicks } ?? 14 * day
        }
        let candidates: [TimeInterval] = [day, 2 * day, 7 * day, 14 * day]
        return candidates.first { duration / $0 <= maxTicks } ?? 30 * day
    }

    public static func axisTicks(for range: ClosedRange<Date>, calendar: Calendar = .current) -> [Date] {
        let step = axisStep(for: range)
        var ticks: [Date] = []
        if step >= 86400 {
            let days = max(Int((step / 86400).rounded()), 1)
            var cursor = calendar.startOfDay(for: range.lowerBound)
            if cursor < range.lowerBound {
                ticks.append(range.lowerBound)
                cursor = calendar.date(byAdding: .day, value: days, to: cursor) ?? cursor
            }
            while cursor <= range.upperBound {
                ticks.append(cursor)
                cursor = calendar.date(byAdding: .day, value: days, to: cursor) ?? range.upperBound.addingTimeInterval(1)
                if ticks.count > 20 { break }
            }
        } else {
            let hours = max(Int((step / 3600).rounded()), 2)
            var cursor = alignToHourStep(range.lowerBound, hours: hours, calendar: calendar)
            if cursor < range.lowerBound {
                ticks.append(range.lowerBound)
                cursor = calendar.date(byAdding: .hour, value: hours, to: cursor) ?? cursor
            }
            while cursor <= range.upperBound {
                ticks.append(cursor)
                cursor = calendar.date(byAdding: .hour, value: hours, to: cursor) ?? range.upperBound.addingTimeInterval(1)
                if ticks.count > 20 { break }
            }
        }
        if ticks.isEmpty {
            ticks = [range.lowerBound]
        }
        return ticks
    }

    public static func hoverLabel(_ date: Date, range: ClosedRange<Date>, calendar: Calendar = .current) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "pt_BR")
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = granularity(for: range) == .hour ? "dd/MM HH:mm" : "dd/MM"
        return formatter.string(from: date)
    }

    public static func axisLabel(_ date: Date, range: ClosedRange<Date>, calendar: Calendar = .current) -> String {
        let step = axisStep(for: range)
        let days = range.upperBound.timeIntervalSince(range.lowerBound) / 86400
        let dayMonth = dayMonthLabel(date, calendar: calendar)
        if step >= 86400 {
            return dayMonth
        }
        let hour = calendar.component(.hour, from: date)
        let minute = calendar.component(.minute, from: date)
        let time = String(format: "%02d:%02d", hour, minute)
        if days <= 1 {
            return time
        }
        if hour == 0 && minute == 0 {
            return dayMonth
        }
        return time
    }

    private static func dayMonthLabel(_ date: Date, calendar: Calendar) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "pt_BR")
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "dd/MM"
        return formatter.string(from: date)
    }

    private static func alignToHourStep(_ date: Date, hours: Int, calendar: Calendar) -> Date {
        let start = calendar.startOfDay(for: date)
        let hour = calendar.component(.hour, from: date)
        let aligned = (hour / hours) * hours
        return calendar.date(byAdding: .hour, value: aligned, to: start) ?? date
    }
}

public enum HeatmapLayout {
    public static let minCell = 8.0
    /// Teto que preenche a largura no ano (53 semanas) sem virar mega quadrado em ranges curtos.
    public static let maxCell = 24.0
    public static let gap = 3.0
    public static let labelWidth = 28.0

    public static func cell(
        availableWidth: Double,
        availableHeight: Double,
        columns: Int,
        rows: Int
    ) -> (width: Double, height: Double) {
        let cols = Double(max(columns, 1))
        let side = min(maxCell, max(minCell, availableWidth / cols - gap))
        _ = availableHeight
        _ = rows
        return (side, side)
    }

    public static func canvasHeight(rows: Int, cell: Double) -> Double {
        Double(max(rows, 1)) * (cell + gap)
    }
}

private struct BucketKey: Hashable {
    var date: Date
    var tool: ToolID
}

private struct ModelBucketKey: Hashable {
    var date: Date
    var model: String
}
