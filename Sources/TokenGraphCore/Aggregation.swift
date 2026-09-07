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
        Array(lazyFiltered(events, range: range, tools: tools))
    }

    private static func lazyFiltered(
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
        result.reserveCapacity(orderedTools.count * max(1, Int(end.timeIntervalSince(start) / (granularity == .hour ? 3600 : 86400)) + 1))
        var cursor = start
        while cursor <= end {
            for tool in orderedTools {
                result.append(TimeBucket(date: max(cursor, range.lowerBound), tool: tool, tokens: byTool[tool]?[max(cursor, range.lowerBound)] ?? 0))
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
                result.append(ModelPoint(date: max(cursor, range.lowerBound), model: model, tokens: byModel[model]?[max(cursor, range.lowerBound)] ?? 0))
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

    public static func heatmapCells(
        events: [TokenEvent],
        range: ClosedRange<Date>,
        tools: Set<ToolID>,
        calendar: Calendar = .current,
        maxColumns: Int = 52
    ) -> (cells: [HeatmapCell], max: Int, rows: Int, columns: Int, rowLabels: [String]) {
        let granularity = granularity(for: range)
        if granularity == .hour {
            let columnHours = heatmapColumnHours(for: range, maxColumns: maxColumns, calendar: calendar)
            let rowHours = heatmapRowHours(for: range, calendar: calendar)
            let rows = 24 / rowHours
            let lowerDay = calendar.startOfDay(for: range.lowerBound)
            let origin = calendar.isDate(range.lowerBound, inSameDayAs: range.upperBound)
                ? lowerDay : range.lowerBound
            let originSeconds = origin.timeIntervalSince1970 + Double(calendar.timeZone.secondsFromGMT(for: origin))
            let endSeconds = range.upperBound.timeIntervalSince1970 + Double(calendar.timeZone.secondsFromGMT(for: range.upperBound))
            let columns = max(24 / columnHours, Int(ceil((endSeconds - originSeconds) / Double(columnHours * 3600))))
            let originComponents = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: origin)
            var cells = (0..<columns).flatMap { column in
                var components = originComponents
                components.hour = (components.hour ?? 0) + column * columnHours
                let date = calendar.date(from: components) ?? origin
                components.hour = (components.hour ?? 0) + columnHours
                let end = calendar.date(from: components) ?? date
                let outside = date > range.upperBound || end <= range.lowerBound
                return (0..<rows).map { row in
                    HeatmapCell(date: date, tokens: outside ? -1 : 0, weekIndex: column, rowIndex: row)
                }
            }
            var maxTokens = 0
            for event in lazyFiltered(events, range: range, tools: tools) {
                let civilSeconds = event.date.timeIntervalSince1970 + Double(calendar.timeZone.secondsFromGMT(for: event.date))
                let hour = (Int(Foundation.floor(civilSeconds / 3600)) % 24 + 24) % 24
                let seconds = civilSeconds - originSeconds
                // Horas civis agrupam a hora repetida do DST na mesma celula.
                let column = min(columns - 1, max(0, Int(seconds / Double(columnHours * 3600))))
                let index = column * rows + hour / rowHours
                cells[index].tokens = max(0, cells[index].tokens) + event.total
                maxTokens = max(maxTokens, cells[index].tokens)
            }
            return (cells, maxTokens, rows, columns, (0..<rows).map { String(format: "%02dh", $0 * rowHours) })
        }

        let combined = combinedBuckets(from: buckets(events: events, range: range, tools: tools, calendar: calendar))
        let byDate = Dictionary(uniqueKeysWithValues: combined.map { ($0.date, $0.tokens) })
        var calendar = calendar
        calendar.firstWeekday = 2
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

    /// Dias de conteúdo do período (duração), não contagem inclusiva (7 ≠ 8).
    public static func heatmapContentDays(for range: ClosedRange<Date>, calendar: Calendar = .current) -> Int {
        let offset = calendar.timeZone.secondsFromGMT(for: range.upperBound) - calendar.timeZone.secondsFromGMT(for: range.lowerBound)
        return max(1, Int(ceil((range.upperBound.timeIntervalSince(range.lowerBound) + Double(offset)) / 86400)))
    }

    /// Horas por coluna no eixo X. Quadrado fixo; 1/2/4/6/8/12h conforme período e largura.
    public static func heatmapColumnHours(for range: ClosedRange<Date>, maxColumns: Int = 52, calendar: Calendar = .current) -> Int {
        let totalHours = max(heatmapContentDays(for: range, calendar: calendar) * 24, 1)
        let cap = max(maxColumns, 8)
        for hours in [1, 2, 4, 6, 8, 12] {
            if (totalHours + hours - 1) / hours <= cap {
                return hours
            }
        }
        return 24
    }

    /// Faixas do eixo Y (hora do dia). Independente do X — multi-dia nunca vira 1 linha.
    public static func heatmapRowHours(for range: ClosedRange<Date>, calendar: Calendar = .current) -> Int {
        let days = heatmapContentDays(for: range, calendar: calendar)
        if days <= 1 {
            return 24 // 1 dia: tempo no eixo X (colunas de 1h)
        }
        if days <= 21 {
            return 4 // semana: 00h…20h (6 linhas)
        }
        return 2 // mês: 12 linhas de 2h
    }

    /// slotsPerDay = colunas por dia (eixo X); rowHours = faixa vertical (eixo Y). Escalas separadas.
    public static func heatmapPlan(for range: ClosedRange<Date>, maxColumns: Int = 52) -> (slotsPerDay: Int, rowHours: Int) {
        let columnHours = heatmapColumnHours(for: range, maxColumns: maxColumns)
        let rowHours = heatmapRowHours(for: range)
        let slotsPerDay = max(1, 24 / columnHours)
        return (slotsPerDay, rowHours)
    }

    public static func insights(
        events: [TokenEvent],
        range: ClosedRange<Date>,
        tools: Set<ToolID>,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> HeatmapInsights {
        let selected = filtered(events, range: range, tools: tools)
        let rangeDays = heatmapContentDays(for: range, calendar: calendar)
        let recentWindowDays = min(30, rangeDays)
        let anchor = min(now, range.upperBound)
        let recentStart = max(range.lowerBound, calendar.date(byAdding: .day, value: -recentWindowDays, to: anchor) ?? anchor)
        let recentSelected = selected.filter { $0.date >= recentStart }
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
            topModels: topModels(in: selected, limit: 4),
            recentModels: topModels(in: recentSelected, limit: 4),
            recentWindowDays: recentWindowDays,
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

    private static func topModels(in events: [TokenEvent], limit: Int) -> [ModelStat] {
        var totals: [String: Int] = [:]
        var normCache: [String: String] = [:]
        for event in events {
            let name = cachedNormalizedModel(event.model, cache: &normCache)
            guard !name.isEmpty else { continue }
            totals[name, default: 0] += event.total
        }
        return totals
            .filter { $0.value > 0 }
            .map { ModelStat(name: $0.key, tokens: $0.value) }
            .sorted {
                if $0.tokens != $1.tokens { return $0.tokens > $1.tokens }
                return $0.name < $1.name
            }
            .prefix(max(limit, 0))
            .map { $0 }
    }

    private static func topModel(in events: [TokenEvent]) -> ModelStat? {
        topModels(in: events, limit: 1).first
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
        calendar: Calendar = .current,
        maxLabels: Int = 10
    ) -> [(column: Int, text: String)] {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "pt_BR")
        formatter.timeZone = calendar.timeZone
        // Ano (7 linhas Seg–Dom): mês. Faixa horária (1 linha): hora se cabe, senão dd/MM.
        // Demais grades dia×hora: sempre dd/MM (nunca "Ago." numa semana).
        if rows == 7 {
            formatter.dateFormat = "MMM"
        } else if rows <= 1 {
            formatter.dateFormat = columns > 24 ? "dd/MM" : "HH:mm"
        } else {
            formatter.dateFormat = "dd/MM"
        }
        guard columns > 0 else { return [] }

        func label(for column: Int) -> String? {
            guard let cell = cells.first(where: { $0.weekIndex == column && $0.rowIndex == 0 })
                    ?? cells.first(where: { $0.weekIndex == column }) else {
                return nil
            }
            return formatter.string(from: cell.date)
        }

        // No modo diário (hora×dia), limitar rótulos para não empilhar dd/MM.
        let limit = max(2, maxLabels)
        let step = max(1, Int(ceil(Double(columns) / Double(limit))))
        var marks: [(column: Int, text: String)] = []
        var lastText = ""
        var column = 0
        while column < columns {
            if let text = label(for: column), text != lastText || marks.isEmpty {
                marks.append((column, text))
                lastText = text
            }
            column += step
        }
        let lastColumn = columns - 1
        if let text = label(for: lastColumn) {
            if let previous = marks.last {
                // Só acrescenta o fim se couber sem colidir com o anterior.
                if lastColumn - previous.column >= step, text != previous.text {
                    marks.append((lastColumn, text))
                }
            } else {
                marks.append((lastColumn, text))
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
        for event in lazyFiltered(events, range: range, tools: tools) {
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
        for event in lazyFiltered(events, range: range, tools: tools) {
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
        guard grand > 0 else { return [] }
        let significant = rows.filter { Double($0.tokens) / Double(grand) >= 0.01 }
        return Array(significant.prefix(max(1, limit)))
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
        for event in lazyFiltered(events, range: range, tools: tools) {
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
            .map { ModelPoint(date: max($0.key.date, range.lowerBound), model: $0.key.model, tokens: $0.value) }
            .sorted { lhs, rhs in
                if lhs.date != rhs.date {
                    return lhs.date < rhs.date
                }
                return lhs.model < rhs.model
            }
    }

    public static func totals(events: [TokenEvent], range: ClosedRange<Date>, tools: Set<ToolID>) -> (input: Int, output: Int, total: Int) {
        var input = 0
        var output = 0
        var total = 0
        for event in lazyFiltered(events, range: range, tools: tools) {
            input += event.input
            output += event.output
            total += event.total
        }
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

    public static func heatmapColumnCaption(columns: Int, range: ClosedRange<Date>, maxColumns: Int = 52) -> String {
        if granularity(for: range) != .hour {
            return "\(columns) semanas"
        }
        let days = heatmapContentDays(for: range)
        let columnHours = heatmapColumnHours(for: range, maxColumns: maxColumns)
        if columnHours < 24 {
            return "\(days) dias · \(columnHours)h"
        }
        let rowHours = heatmapRowHours(for: range)
        if rowHours != 2 {
            return "\(days) dias · \(rowHours)h"
        }
        return "\(days) dias"
    }

    /// Passo do eixo X: 2h quando o intervalo cabe; senão 1/4, 1/3 ou 1/2 dia; depois dia/semana.
    public static func axisStep(for range: ClosedRange<Date>) -> TimeInterval {
        let duration = max(range.upperBound.timeIntervalSince(range.lowerBound), 3600)
        let twoHours: TimeInterval = 2 * 3600
        let quarterDay: TimeInterval = 6 * 3600
        let thirdDay: TimeInterval = 8 * 3600
        let halfDay: TimeInterval = 12 * 3600
        let day: TimeInterval = 86400
        let maxTicks = 12.0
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
        } else if ticks.count > 1, ticks[1].timeIntervalSince(ticks[0]) < step / 2 {
            ticks.remove(at: 1)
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
    /// Tamanho fixo de exibição: nunca muda entre semana/mês/ano.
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
        let natural = availableWidth / cols - gap
        let side = min(maxCell, max(minCell, natural))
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
