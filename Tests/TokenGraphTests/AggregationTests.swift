import Foundation
import Testing
@testable import TokenGraphCore

struct AggregationTests {
    @Test(arguments: [0, 1, 2]) func aggregationFiltersKeepInclusiveBounds(count: Int) {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let end = start.addingTimeInterval(3600)
        let range = start...end
        let included = Array([
            TokenEvent(date: start, tool: .codex, model: "openai/gpt", input: 3, output: 2, total: 9),
            TokenEvent(date: end, tool: .codex, model: "gpt", input: 7, output: 4, total: 15),
        ].prefix(count))
        let excluded = [
            TokenEvent(date: start.addingTimeInterval(-1), tool: .codex, model: "other", input: 100, output: 100, total: 200),
            TokenEvent(date: end.addingTimeInterval(1), tool: .codex, model: "other", input: 100, output: 100, total: 200),
            TokenEvent(date: start, tool: .claude, model: "other", input: 100, output: 100, total: 200),
        ]
        let events = excluded + included.reversed()
        let expected = [0, 9, 24][count]
        let totals = Aggregation.totals(events: events, range: range, tools: [.codex])
        #expect(totals.input == [0, 3, 10][count])
        #expect(totals.output == [0, 2, 6][count])
        #expect(totals.total == expected)
        #expect(Aggregation.totals(events: events, range: range, tools: []).total == 0)
        #expect(Aggregation.filtered(events, range: range, tools: [.codex]) == Array(included.reversed()))
        #expect(Aggregation.buckets(events: events, range: range, tools: [.codex]).reduce(0) { $0 + $1.tokens } == expected)
        #expect(Aggregation.modelGrandTotal(events: events, range: range, tools: [.codex]) == expected)
        #expect(Aggregation.modelBars(events: events, range: range, tools: [.codex]).reduce(0) { $0 + $1.tokens } == expected)
        #expect(Aggregation.modelBuckets(events: events, range: range, tools: [.codex], topModels: ["gpt"]).reduce(0) { $0 + $1.tokens } == expected)
        let insights = Aggregation.insights(events: events, range: range, tools: [.codex], now: end)
        #expect(insights.topModels.reduce(0) { $0 + $1.tokens } == expected)
        #expect(insights.recentModels.reduce(0) { $0 + $1.tokens } == expected)
    }

    @Test(arguments: [0, 1, 2]) func trimCountsOnlySelectedEventsWithoutOrdering(count: Int) {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let range = start...start.addingTimeInterval(3600)
        let first = start.addingTimeInterval(60)
        let included = Array([
            TokenEvent(date: range.upperBound, tool: .codex, input: 0, output: 0, total: 0),
            TokenEvent(date: first, tool: .codex, input: 0, output: 0, total: 0),
        ].prefix(count))
        let events = included + [
            TokenEvent(date: start, tool: .claude, input: 1, output: 0, total: 1),
            TokenEvent(date: start.addingTimeInterval(-1), tool: .codex, input: 1, output: 0, total: 1),
        ]
        #expect(Aggregation.trimLeadingEmpty(events: events, range: range, tools: [.codex]) == (count == 2 ? first...range.upperBound : range))
        #expect(Aggregation.trimLeadingEmpty(events: events, range: range, tools: []) == range)
        if let event = included.first {
            #expect(Aggregation.trimLeadingEmpty(events: [event, event], range: range, tools: [.codex]) == event.date...range.upperBound)
            let boundary = TokenEvent(date: start, tool: .codex, input: 0, output: 0, total: 0)
            #expect(Aggregation.trimLeadingEmpty(events: [event, boundary], range: range, tools: [.codex]) == range)
        }
    }

    @Test func customRangeKeepsDateAndTime() {
        let from = Date(timeIntervalSince1970: 1_700_000_000)
        let to = Date(timeIntervalSince1970: 1_700_086_400)
        let range = Aggregation.range(preset: .custom, from: from, to: to)
        #expect(range.lowerBound == from)
        #expect(range.upperBound == to)
    }

    @Test func hourGranularityForShortWindows() {
        let now = Date(timeIntervalSince1970: 1_783_209_600)
        let range = now.addingTimeInterval(-3600 * 12)...now
        #expect(Aggregation.granularity(for: range) == .hour)
    }

    @Test func granularityAdaptsToRangeLength() {
        let now = Date(timeIntervalSince1970: 1_783_209_600)
        #expect(Aggregation.granularity(for: now.addingTimeInterval(-86400)...now) == .hour)
        #expect(Aggregation.granularity(for: now.addingTimeInterval(-86400 * 15)...now) == .hour)
        #expect(Aggregation.granularity(for: now.addingTimeInterval(-86400 * 31)...now) == .hour)
        #expect(Aggregation.granularity(for: now.addingTimeInterval(-86400 * 92)...now) == .hour)
        #expect(Aggregation.granularity(for: now.addingTimeInterval(-86400 * 183)...now) == .day)
        #expect(Aggregation.granularity(for: now.addingTimeInterval(-86400 * 365)...now) == .day)
    }

    @Test func cumulativeSumsAllTools() {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let events = [
            TokenEvent(date: start, tool: .cursor, input: 10, output: 5, total: 15),
            TokenEvent(date: start.addingTimeInterval(3600), tool: .claude, input: 20, output: 5, total: 25),
        ]
        let range = start...start.addingTimeInterval(7200)
        let buckets = Aggregation.buckets(events: events, range: range, tools: [.cursor, .claude])
        let cumulative = Aggregation.cumulative(from: buckets)
        #expect(cumulative.last?.tokens == 40)
    }

    @Test func defaultTitlesDoNotUseTodasOrEmdash() {
        let panels = ChartPanel.defaultLayout(available: [.cursor, .claude, .codex])
        #expect(panels.contains { $0.kind == .models })
        for panel in panels {
            #expect(!panel.title.lowercased().contains("todas"))
            #expect(!panel.title.contains("—"))
            #expect(!panel.title.contains("–"))
        }
    }

    @Test func yearPresetUsesLastTwelveMonths() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let range = Aggregation.range(preset: .year, from: now, to: now, now: now)
        #expect(range.upperBound == now)
        let days = range.upperBound.timeIntervalSince(range.lowerBound) / 86400
        #expect(days > 360 && days < 370)
    }

    @Test func insightsCountStreaksAndTopModel() {
        let day = Date(timeIntervalSince1970: 1_800_000_000)
        let calendar = Calendar(identifier: .gregorian)
        let start = calendar.startOfDay(for: day)
        let d0 = start
        let d1 = calendar.date(byAdding: .day, value: 1, to: start) ?? start
        let d2 = calendar.date(byAdding: .day, value: 2, to: start) ?? start
        let d5 = calendar.date(byAdding: .day, value: 5, to: start) ?? start
        let events = [
            TokenEvent(date: d0, tool: .codex, model: "gpt-5.6-sol-20260101", input: 10, output: 1, total: 11),
            TokenEvent(date: d1, tool: .codex, model: "gpt-5.6-sol", input: 20, output: 2, total: 22),
            TokenEvent(date: d2, tool: .codex, model: "other", input: 1, output: 1, total: 2),
            TokenEvent(date: d5, tool: .codex, model: "gpt-5.6-sol", input: 5, output: 1, total: 6),
            TokenEvent(date: d1, tool: .codex, model: "claude-sonnet", input: 8, output: 1, total: 9),
            TokenEvent(date: d2, tool: .codex, model: "gemini-pro", input: 7, output: 1, total: 8),
            TokenEvent(date: d0, tool: .codex, model: "qwen", input: 4, output: 1, total: 5),
        ]
        let range = d0...d5
        let info = Aggregation.insights(events: events, range: range, tools: [.codex], now: d5, calendar: calendar)
        #expect(info.mostUsed?.name == "gpt-5.6-sol")
        #expect(info.topModels.count == 4)
        #expect(info.recentWindowDays == 5) // d0...d5 = 5 dias de duração
        #expect(info.longestStreak == 3)
        #expect(info.currentStreak == 1)
        let farFuture = d5.addingTimeInterval(86400 * 400)
        let historical = Aggregation.insights(events: events, range: range, tools: [.codex], now: farFuture, calendar: calendar)
        #expect(historical.recentUsed?.name == "gpt-5.6-sol")
        #expect(historical.recentWindowDays == 5)
    }

    @Test func heatmapUsesSquareCells() {
        let wide = HeatmapLayout.cell(availableWidth: 1800, availableHeight: 320, columns: 53, rows: 7)
        #expect(wide.width == wide.height)
        #expect(wide.width > 16)
        #expect(wide.width <= 1800 / 53)
        let tight = HeatmapLayout.cell(availableWidth: 400, availableHeight: 800, columns: 53, rows: 7)
        #expect(tight.width == tight.height)
        #expect(tight.width < wide.width)
        #expect(tight.width >= HeatmapLayout.minCell)
    }

    @Test func heatmapShortRangesKeepFixedCellSize() {
        // Tamanho de exibição fixo: semana e ano compartilham o mesmo teto maxCell.
        let week = HeatmapLayout.cell(availableWidth: 1400, availableHeight: 0, columns: 7, rows: 6)
        #expect(week.width == week.height)
        #expect(week.width == HeatmapLayout.maxCell)
        let yearWide = HeatmapLayout.cell(availableWidth: 2000, availableHeight: 0, columns: 53, rows: 7)
        #expect(yearWide.width == HeatmapLayout.maxCell)
        let yearTight = HeatmapLayout.cell(availableWidth: 1400, availableHeight: 0, columns: 53, rows: 7)
        #expect(yearTight.width < HeatmapLayout.maxCell)
        #expect(yearTight.width == yearTight.height)
    }

    @Test func bestFitTrimsLeadingEmptyWhenThereAreTwoPoints() {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let events = [
            TokenEvent(date: start.addingTimeInterval(86400 * 120), tool: .cursor, input: 10, output: 1, total: 11),
            TokenEvent(date: start.addingTimeInterval(86400 * 150), tool: .cursor, input: 10, output: 1, total: 11),
        ]
        let range = start...start.addingTimeInterval(86400 * 180)
        let trimmed = Aggregation.trimLeadingEmpty(events: events, range: range, tools: [.cursor])
        #expect(trimmed.lowerBound > range.lowerBound)
        #expect(trimmed.upperBound == range.upperBound)
    }

    @Test func settingsKeepToolVisibilityDefaultsWhenMissing() throws {
        let json = Data("""
        {"theme":"system","collections":[],"activeCollectionID":"00000000-0000-0000-0000-000000000001","showEmptyTools":true,"hideZeroTools":true}
        """.utf8)
        let settings = try JSONDecoder().decode(AppSettings.self, from: json)
        #expect(settings.showPanelTools)
        #expect(settings.showSidebarTools)
        #expect(settings.toolSort == .usage)
        #expect(!settings.showNotInstalled)
        #expect(settings.hideZeroTools) // no JSON o campo veio true; sem ele o padrão é false
        #expect(settings.disabledTools.isEmpty)
        #expect(settings.enabledTools.isEmpty)
        #expect(settings.collections[0].id == settings.activeCollectionID)
    }

    @Test func peopleFormatUsesDotSuffixNotation() {
        #expect(TokenFormat.people(0) == "0")
        #expect(TokenFormat.people(999) == "999")
        #expect(TokenFormat.people(1_000) == "1.0k")
        #expect(TokenFormat.people(180_456_000) == "180.5M")
        #expect(TokenFormat.people(1_000_000) == "1.0M")
        #expect(TokenFormat.people(85_641_306_879) == "85.6B")
        #expect(TokenFormat.people(2_000_000_000) == "2.0B")
        #expect(!TokenFormat.people(7_500_000).contains(","))
        #expect(!TokenFormat.people(7_500_000).localizedCaseInsensitiveContains("e"))
    }

    @Test func modelBarsGroupByNameAndSortByTokens() {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let events = [
            TokenEvent(date: start, tool: .cursor, model: "gpt-5", input: 10, output: 1, total: 11),
            TokenEvent(date: start, tool: .claude, model: "gpt-5", input: 20, output: 2, total: 22),
            TokenEvent(date: start, tool: .cursor, model: "sonnet", input: 5, output: 1, total: 6),
            TokenEvent(date: start, tool: .cursor, model: "  ", input: 1, output: 1, total: 2),
        ]
        let rows = Aggregation.modelBars(events: events, range: start...start.addingTimeInterval(60), tools: [.cursor, .claude])
        #expect(rows.first?.name == "gpt-5")
        #expect(rows.first?.tokens == 33)
        #expect(!rows.contains { $0.name == "sem modelo" })
        #expect(rows.count == 2)
    }

    @Test func modelBarsNormalizeProvidersAndDropNulls() {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let events = [
            TokenEvent(date: start, tool: .omp, model: "zai-org/GLM-5.2", input: 10, output: 1, total: 11),
            TokenEvent(date: start, tool: .omp, model: "glm-5.2", input: 20, output: 2, total: 22),
            TokenEvent(date: start, tool: .omp, model: "GLM-5.2:free", input: 5, output: 1, total: 6),
            TokenEvent(date: start, tool: .codex, model: "", input: 100, output: 1, total: 101),
            TokenEvent(date: start, tool: .cursor, model: "cursor/auto", input: 7, output: 1, total: 8),
            TokenEvent(date: start, tool: .codex, model: "gpt-5.6-sol-20260101", input: 3, output: 1, total: 4),
        ]
        let rows = Aggregation.modelBars(events: events, range: start...start.addingTimeInterval(60), tools: [.omp, .codex, .cursor])
        #expect(rows.first?.name == "glm-5.2")
        #expect(rows.first?.tokens == 39)
        #expect(rows.contains { $0.name == "cursor/auto" && $0.tokens == 8 })
        #expect(rows.contains { $0.name == "gpt-5.6-sol" && $0.tokens == 4 })
        #expect(rows.count == 3)
    }

    @Test func bucketsRespectLocalDayBoundaries() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Sao_Paulo") ?? .current
        let day1 = calendar.date(from: DateComponents(year: 2026, month: 9, day: 4, hour: 23, minute: 30))!
        let day2 = calendar.date(from: DateComponents(year: 2026, month: 9, day: 5, hour: 0, minute: 30))!
        let events = [
            TokenEvent(date: day1, tool: .codex, input: 10, output: 1, total: 11),
            TokenEvent(date: day2, tool: .codex, input: 20, output: 2, total: 22),
        ]
        let start = calendar.startOfDay(for: day1)
        let range = start...start.addingTimeInterval(86400 * 100)
        let buckets = Aggregation.buckets(events: events, range: range, tools: [.codex], calendar: calendar)
        let midnight1 = calendar.startOfDay(for: day1)
        let midnight2 = calendar.startOfDay(for: day2)
        #expect(Aggregation.granularity(for: range) == .day)
        #expect(buckets.count == 2)
        #expect(buckets.map(\.date) == [midnight1, midnight2])
        #expect(buckets.first?.tokens == 11)
        #expect(buckets.last?.tokens == 22)
    }

    @Test func bucketsWithFloorCacheIsFastWithRealVolume() {
        let base = Date(timeIntervalSince1970: 1_783_209_600)
        var events: [TokenEvent] = []
        events.reserveCapacity(413_000)
        for index in 0..<413_000 {
            events.append(TokenEvent(
                date: base.addingTimeInterval(Double(-index * 60)),
                tool: ToolID.allCases[index % ToolID.allCases.count],
                model: "modelo-\(index % 50)",
                input: 10,
                output: 5,
                total: 15
            ))
        }
        let range = base.addingTimeInterval(-413_000 * 60)...base
        let buckets = Aggregation.buckets(events: events, range: range, tools: Set(ToolID.allCases))
        #expect(buckets.reduce(0) { $0 + $1.tokens } == 413_000 * 15)
    }

    @Test func totalsByToolIsSinglePassAndFastWithRealVolume() {
        let base = Date(timeIntervalSince1970: 1_783_209_600)
        var events: [TokenEvent] = []
        events.reserveCapacity(413_000)
        for index in 0..<413_000 {
            events.append(TokenEvent(
                date: base.addingTimeInterval(Double(-index)),
                tool: ToolID.allCases[index % ToolID.allCases.count],
                model: "modelo-\(index % 50)",
                input: 10,
                output: 5,
                total: 15
            ))
        }
        let range = base.addingTimeInterval(-500_000)...base
        let totals = Aggregation.totalsByTool(events: events, range: range)
        #expect(totals.values.reduce(0) { $0 + $1.total } == 413_000 * 15)
        #expect(totals[.codex]?.total ?? 0 > 0)
    }

    @Test func modelBarsExcludeModelsBelowOnePercent() {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        var events = [TokenEvent(date: start, tool: .codex, model: "grande", input: 10_000, output: 0, total: 10_000)]
        for index in 0..<20 {
            events.append(TokenEvent(date: start, tool: .codex, model: "nano-\(index)", input: 10, output: 0, total: 10))
        }
        let rows = Aggregation.modelBars(events: events, range: start...start.addingTimeInterval(60), tools: [.codex])
        #expect(rows.count == 1)
        #expect(rows.first?.name == "grande")
        #expect(!rows.contains { $0.name == "nano-19" })
    }

    @Test func modelBucketsTrackTopModelsOverTime() {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let events = [
            TokenEvent(date: start, tool: .codex, model: "gpt-5", input: 10, output: 1, total: 11),
            TokenEvent(date: start.addingTimeInterval(86400), tool: .codex, model: "gpt-5", input: 20, output: 2, total: 22),
            TokenEvent(date: start, tool: .codex, model: "glm-5.2", input: 5, output: 1, total: 6),
            TokenEvent(date: start, tool: .codex, model: "", input: 100, output: 1, total: 101),
        ]
        let topModels = Set(Aggregation.modelBars(events: events, range: start...start.addingTimeInterval(90000), tools: [.codex], limit: 12).map(\.name))
        let points = Aggregation.modelBuckets(events: events, range: start...start.addingTimeInterval(90000), tools: [.codex], topModels: topModels)
        #expect(points.allSatisfy { $0.model == "gpt-5" || $0.model == "glm-5.2" })
        #expect(points.filter { $0.model == "gpt-5" }.count == 2)
        #expect(points.contains { $0.model == "glm-5.2" && $0.tokens == 6 })
    }

    @Test func modelBarsRespectLimit() {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let events = (0..<8).map { index in
            TokenEvent(date: start, tool: .codex, model: "modelo-\(index)", input: 1_000, output: 0, total: 1_000)
        }
        let range = start...start.addingTimeInterval(60)
        let full = Aggregation.modelBars(events: events, range: range, tools: [.codex])
        #expect(full.count == 8)
        let limited = Aggregation.modelBars(events: events, range: range, tools: [.codex], limit: 5)
        #expect(limited.count == 5)
    }

    @Test func percentFormatsCoverageWithOneDecimal() {
        #expect(TokenFormat.percent(37, of: 48) == "77.1%")
        #expect(TokenFormat.percent(986, of: 1000) == "98.6%")
        #expect(TokenFormat.people(Int.min) == "-9223372036.9B")
        #expect(TokenFormat.percent(1, of: 200) == "0.5%")
        #expect(TokenFormat.percent(0, of: 100) == "0%")
        #expect(TokenFormat.percent(5, of: 0) == "0%")
    }

    @Test func modelGrandTotalSkipsEmptyModels() {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let events = [
            TokenEvent(date: start, tool: .codex, model: "gpt-5", input: 10, output: 1, total: 11),
            TokenEvent(date: start, tool: .codex, model: "", input: 100, output: 1, total: 101),
        ]
        let total = Aggregation.modelGrandTotal(events: events, range: start...start.addingTimeInterval(60), tools: [.codex])
        #expect(total == 11)
    }

    @Test @MainActor func disabledToolsAreExcludedEverywhere() {
        let store = UsageStore(settings: AppSettings())
        let start = store.range.lowerBound.addingTimeInterval(3600)
        store.events = [
            TokenEvent(date: start, tool: .codex, model: "gpt-5", input: 10, output: 1, total: 11),
            TokenEvent(date: start, tool: .claude, model: "sonnet", input: 20, output: 2, total: 22),
        ]
        store.statuses = UsageStore.makeStatuses(from: store.events)
        let range = start...start.addingTimeInterval(3600)
        #expect(store.totals(range: range, tools: [.codex, .claude]).total == 33)
        #expect(store.isToolEnabled(.codex))
        store.setToolEnabled(.codex, enabled: false)
        #expect(!store.isToolEnabled(.codex))
        #expect(store.totals(range: range, tools: [.codex, .claude]).total == 22)
        #expect(store.buckets(range: range, tools: [.codex, .claude]).count == 1)
        store.setToolEnabled(.codex, enabled: true)
        #expect(store.totals(range: range, tools: [.codex, .claude]).total == 33)
    }

    @Test @MainActor func zeroAndNotInstalledToolsAreOffByDefault() {
        let store = UsageStore(settings: AppSettings())
        let inRange = store.range.lowerBound.addingTimeInterval(3600)
        let outside = Date(timeIntervalSince1970: 1_000_000)
        store.events = [
            TokenEvent(date: inRange, tool: .codex, model: "gpt-5", input: 10, output: 1, total: 11),
            TokenEvent(date: outside, tool: .claude, model: "sonnet", input: 20, output: 2, total: 22),
        ]
        store.statuses = UsageStore.makeStatuses(from: store.events)
        #expect(store.isToolEnabled(.codex))
        #expect(!store.isToolEnabled(.claude))
        #expect(!store.isToolEnabled(.pi))
        store.setToolEnabled(.pi, enabled: true)
        #expect(!store.isToolEnabled(.pi) || ToolID.pi.isPresentOnDisk)
        if !ToolID.pi.isPresentOnDisk {
            #expect(!store.settings.enabledTools.contains("pi"))
        }
        store.setToolEnabled(.claude, enabled: true)
        #expect(store.isToolEnabled(.claude))
        #expect(store.settings.enabledTools.contains("claude"))
        store.setToolEnabled(.claude, enabled: false)
        #expect(!store.isToolEnabled(.claude))
        #expect(!store.settings.enabledTools.contains("claude"))
    }

    @Test @MainActor func periodInventoryKeepsDisabledToolAndIgnoresOutsideRange() {
        let store = UsageStore(settings: AppSettings())
        let inRange = store.range.lowerBound.addingTimeInterval(3600)
        store.events = [
            TokenEvent(date: inRange, tool: .codex, input: 10, output: 4, total: 14),
            TokenEvent(date: Date(timeIntervalSince1970: 1), tool: .claude, input: 99, output: 1, total: 100),
        ]
        #expect(store.periodInventoryByTool[.codex]?.total == 14)
        #expect(store.periodInventoryByTool[.claude] == nil || store.periodInventoryByTool[.claude]?.total == 0)
        store.setToolEnabled(.codex, enabled: false)
        #expect(store.periodInventoryByTool[.codex]?.total == 14)
        #expect((store.totalsByTool(range: store.range)[.codex]?.total ?? 0) == 0)
        let ordered = ToolOrder.sorted([.claude, .codex], mode: .usage, custom: []) {
            store.periodInventoryByTool[$0]?.total ?? 0
        }
        #expect(ordered.first == .codex)
    }

    @Test func hoverLabelUsesDayMonthAndHour() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let start = calendar.date(from: DateComponents(year: 2026, month: 9, day: 5, hour: 14))!
        let hourRange = start.addingTimeInterval(-3600)...start.addingTimeInterval(3600)
        #expect(Aggregation.hoverLabel(start, range: hourRange, calendar: calendar) == "05/09 14:00")
        let dayRange = start.addingTimeInterval(-86400 * 120)...start
        #expect(Aggregation.hoverLabel(start, range: dayRange, calendar: calendar) == "05/09")
    }

    @Test @MainActor func customRangeChangeInvalidatesEnablementAndTotals() {
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        let now = Date()
        store.applyPreset(.custom)
        store.customFrom = now.addingTimeInterval(-3600)
        store.customTo = now
        store.events = [
            TokenEvent(date: now.addingTimeInterval(-86400 * 10), tool: .codex, input: 10, output: 0, total: 10),
        ]
        _ = store.activeEvents
        #expect(!store.isToolEnabled(.codex))
        #expect(store.activeEvents == store.events)
        #expect(store.totals(range: store.range, tools: [.codex]).total == 0)
        #expect(store.periodTotals.total == 0)

        store.customFrom = now.addingTimeInterval(-86400 * 20)
        #expect(store.isToolEnabled(.codex))
        #expect(store.activeEvents.count == 1)
        #expect(store.periodTotals.total == 10)

        store.customFrom = now.addingTimeInterval(-3600)
        #expect(!store.isToolEnabled(.codex))
        #expect(store.activeEvents == store.events)
        #expect(store.totals(range: store.range, tools: [.codex]).total == 0)
        #expect(store.periodTotals.total == 0)
    }

    @Test @MainActor func globalRangeIsStableAcrossCalls() {
        let store = UsageStore(settings: AppSettings())
        #expect(store.range == store.range)
    }

    @Test @MainActor func usageOrderPutsBiggerPeriodTotalFirst() {
        let store = UsageStore(settings: AppSettings())
        let date = store.customTo.addingTimeInterval(-60)
        store.events = [
            TokenEvent(date: date, tool: .zcode, model: "glm-5.2", input: 82_000_000, output: 0, total: 82_000_000),
            TokenEvent(date: date, tool: .qwen, model: "qwen3", input: 21_000_000, output: 0, total: 21_000_000),
        ]
        store.statuses = UsageStore.makeStatuses(from: store.events)
        let totals = store.totalsByTool(range: store.range)
        #expect((totals[.zcode]?.total ?? 0) > (totals[.qwen]?.total ?? 0))
        let ordered = ToolOrder.sorted([.qwen, .zcode], mode: .usage, custom: []) { totals[$0]?.total ?? 0 }
        #expect(ordered.first == .zcode)
    }

    @Test @MainActor func freshStoreHasNoUndoAndWeekRange() {
        let store = UsageStore(settings: AppSettings())
        #expect(!store.canUndo)
        #expect(store.preset == .week)
        let days = store.range.upperBound.timeIntervalSince(store.range.lowerBound) / 86400
        #expect(days > 6 && days < 8)
    }

    @Test @MainActor func presetSwitchUpdatesGlobalRangeConsistently() {
        let store = UsageStore(settings: AppSettings())
        store.applyPreset(.month)
        let monthDays = store.range.upperBound.timeIntervalSince(store.range.lowerBound) / 86400
        #expect(monthDays > 27 && monthDays < 32)
        store.applyPreset(.year)
        let yearDays = store.range.upperBound.timeIntervalSince(store.range.lowerBound) / 86400
        #expect(yearDays > 360 && yearDays < 370)
        store.applyPreset(.custom)
        store.customFrom = Date(timeIntervalSince1970: 1_700_000_000)
        store.customTo = Date(timeIntervalSince1970: 1_700_100_000)
        #expect(store.range.lowerBound == Date(timeIntervalSince1970: 1_700_000_000))
    }

    @Test @MainActor func memoizedAggregationsReturnSameValuesAndInvalidateOnEventsChange() {
        let store = UsageStore(settings: AppSettings())
        let start = store.range.lowerBound.addingTimeInterval(3600)
        store.events = [
            TokenEvent(date: start, tool: .codex, model: "gpt-5", input: 10, output: 1, total: 11),
            TokenEvent(date: start, tool: .claude, model: "sonnet", input: 20, output: 2, total: 22),
        ]
        store.statuses = UsageStore.makeStatuses(from: store.events)
        let range = start...start.addingTimeInterval(3600)
        let first = store.totals(range: range, tools: [.codex])
        let second = store.totals(range: range, tools: [.codex])
        #expect(first.total == 11)
        #expect(second.total == 11)
        let bucketsFirst = store.buckets(range: range, tools: [.codex, .claude])
        let bucketsSecond = store.buckets(range: range, tools: [.codex, .claude])
        #expect(bucketsFirst == bucketsSecond)
        #expect(bucketsFirst.count == 2)
        store.events = [TokenEvent(date: start, tool: .codex, model: "gpt-5", input: 99, output: 1, total: 100)]
        store.statuses = UsageStore.makeStatuses(from: store.events)
        let afterChange = store.totals(range: range, tools: [.codex])
        #expect(afterChange.total == 100)
    }

    @Test func brandHeatmapStepsFollowTheme() {
        let tools: Set<ToolID> = [.codex, .pi]
        let dracula = Palette.heatmapSteps(for: tools, mode: .brand, settings: AppSettings(theme: .dracula), scheme: .dark)
        let nord = Palette.heatmapSteps(for: tools, mode: .brand, settings: AppSettings(theme: .nord), scheme: .dark)
        let system = Palette.heatmapSteps(for: tools, mode: .brand, settings: AppSettings(), scheme: .dark)
        #expect(String(describing: dracula) != String(describing: nord))
        #expect(String(describing: dracula) != String(describing: system))
    }

    @Test func zcodeParsesModelCompleteWithTrackedModel() throws {
        var model = ""
        let request: [String: Any] = [
            "type": "model_request",
            "timestamp": "2026-09-01T10:00:00Z",
            "payload": ["modelRef": ["modelId": "glm-5.2", "providerId": "zai"]],
        ]
        #expect(try ZcodeLoader.process(line: request, currentModel: &model) == nil)
        #expect(model == "glm-5.2")
        let complete: [String: Any] = [
            "type": "model_complete",
            "timestamp": "2026-09-01T10:00:05Z",
            "payload": ["usage": ["inputTokens": 100, "outputTokens": 20, "totalTokens": 120, "cacheReadTokens": 5, "cacheWriteTokens": 5]],
        ]
        let event = try ZcodeLoader.process(line: complete, currentModel: &model)
        #expect(event?.tool == .zcode)
        #expect(event?.model == "glm-5.2")
        #expect(event?.input == 100)
        #expect(event?.output == 20)
        #expect(event?.cache == 10)
        #expect(event?.total == 120)
    }

    @Test func settingsHavePanelDefaults() throws {
        let json = Data("""
        {"theme":"system","collections":[],"activeCollectionID":"00000000-0000-0000-0000-000000000001"}
        """.utf8)
        let settings = try JSONDecoder().decode(AppSettings.self, from: json)
        #expect(settings.defaultColorMode == .brand)
        #expect(!settings.defaultBestFit)
        #expect(settings.defaultChartKind == .line)
        #expect(!settings.hideZeroTools)
    }

    @Test func settingsDefaultModelBarLimitIsTwelve() throws {
        let json = Data("""
        {"theme":"system","collections":[],"activeCollectionID":"00000000-0000-0000-0000-000000000001"}
        """.utf8)
        let settings = try JSONDecoder().decode(AppSettings.self, from: json)
        #expect(settings.modelBarLimit == 12)
    }

    @Test func toolOrderFollowsUsageAlphabeticalAndCustom() {
        let tools: [ToolID] = [.claude, .cursor, .codex]
        let usage: (ToolID) -> Int = { tool in
            switch tool {
            case .cursor: 10
            case .claude: 30
            case .codex: 10
            default: 0
            }
        }
        let byUsage = ToolOrder.sorted(tools, mode: .usage, custom: [], usage: usage)
        #expect(byUsage.first == .claude)
        let byName = ToolOrder.sorted(tools, mode: .alphabetical, custom: [], usage: usage)
        #expect(byName == [.claude, .codex, .cursor])
        let custom = ToolOrder.sorted(tools, mode: .custom, custom: ["codex", "cursor", "claude"], usage: usage)
        #expect(custom == [.codex, .cursor, .claude])
    }

    @Test func extractorReadsPromptTokensAndCreatedAt() {
        let object: [String: Any] = [
            "created_at": "2024-01-02T03:04:05Z",
            "usage": ["prompt_tokens": 10, "completion_tokens": 5],
            "model": "x",
        ]
        let event = TokenExtractor.event(tool: .hermes, object: object)
        #expect(event?.input == 10)
        #expect(event?.output == 5)
        #expect(event?.total == 15)
        #expect(event?.model == "x")
    }

    @Test func heatmapGroupsHoursInTwoHourRows() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let start = calendar.date(from: DateComponents(year: 2026, month: 8, day: 21, hour: 10))!
        let events = [
            TokenEvent(date: start, tool: .codex, input: 10, output: 0, total: 10),
            TokenEvent(date: start.addingTimeInterval(3600), tool: .codex, input: 5, output: 0, total: 5),
        ]
        // Intervalo de ~1 mês: grade clássica dia × 2h.
        let range = start.addingTimeInterval(-86400 * 20)...start.addingTimeInterval(86400 * 10)
        let grid = Aggregation.heatmapCells(events: events, range: range, tools: [.codex], calendar: calendar)
        #expect(grid.rows == 12)
        #expect(grid.rowLabels == (0..<12).map { String(format: "%02dh", $0 * 2) })
        let filled = grid.cells.filter { $0.tokens > 0 }
        #expect(filled.count == 1)
        #expect(filled.first?.tokens == 15)
        #expect(filled.first?.rowIndex == 5)
    }

    @Test func heatmapWeekUsesFourHourBandsAndDayColumns() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Sao_Paulo")!
        let end = calendar.date(from: DateComponents(year: 2026, month: 9, day: 6, hour: 19, minute: 7))!
        let start = calendar.date(byAdding: .day, value: -7, to: end)!
        #expect(Aggregation.heatmapContentDays(for: start...end) == 7)
        #expect(Aggregation.heatmapColumnHours(for: start...end) == 4)
        #expect(Aggregation.heatmapRowHours(for: start...end) == 4)
        let plan = Aggregation.heatmapPlan(for: start...end)
        #expect(plan.slotsPerDay == 6) // X: colunas de 4h
        #expect(plan.rowHours == 4) // Y: faixas 00h…20h
        let eventHour = calendar.date(from: DateComponents(year: 2026, month: 9, day: 1, hour: 10))!
        let events = [TokenEvent(date: eventHour, tool: .codex, input: 10, output: 0, total: 10)]
        let grid = Aggregation.heatmapCells(events: events, range: start...end, tools: [.codex], calendar: calendar)
        #expect(grid.columns == 42)
        #expect(grid.rows == 6) // NÃO uma linha
        #expect(grid.rowLabels == (0..<6).map { String(format: "%02dh", $0 * 4) })
        #expect(Aggregation.heatmapColumnCaption(columns: grid.columns, range: start...end) == "7 dias · 4h")
        let cell = HeatmapLayout.cell(availableWidth: 1400, availableHeight: 0, columns: grid.columns, rows: grid.rows)
        #expect(cell.width == HeatmapLayout.maxCell)
        let filled = grid.cells.filter { $0.tokens > 0 }
        #expect(filled.count == 1)
        #expect(filled.first?.rowIndex == 2) // 08h–12h
        #expect(filled.first?.weekIndex == 9)
    }

    @Test func heatmapWeekHeadingsUseDayMonthNotMonthName() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let start = calendar.date(from: DateComponents(year: 2026, month: 8, day: 30, hour: 19))!
        let end = calendar.date(from: DateComponents(year: 2026, month: 9, day: 6, hour: 19))!
        let grid = Aggregation.heatmapCells(events: [], range: start...end, tools: [.codex], calendar: calendar)
        #expect(grid.columns == 42)
        let marks = Aggregation.headingMarks(
            cells: grid.cells,
            columns: grid.columns,
            rows: grid.rows,
            calendar: calendar,
            maxLabels: 8
        )
        #expect(!marks.isEmpty)
        #expect(marks.allSatisfy { !$0.text.lowercased().hasPrefix("ago") })
        #expect(marks.contains { $0.text.contains("/") })
    }

    @Test func heatmapDayUsesHourColumns() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let start = calendar.date(from: DateComponents(year: 2026, month: 9, day: 1, hour: 0))!
        let end = calendar.date(from: DateComponents(year: 2026, month: 9, day: 1, hour: 23, minute: 59))!
        #expect(Aggregation.heatmapColumnHours(for: start...end) == 1)
        #expect(Aggregation.heatmapRowHours(for: start...end) == 24)
        let plan = Aggregation.heatmapPlan(for: start...end)
        #expect(plan.slotsPerDay == 24)
        #expect(plan.rowHours == 24)
        let grid = Aggregation.heatmapCells(events: [], range: start...end, tools: [.codex], calendar: calendar)
        #expect(grid.columns == 24) // dia NÃO é 1 coluna
        #expect(grid.rows == 1)
    }

    @Test func axisStepUsesTwoHoursAndFractionalDays() {
        let now = Date()
        #expect(Aggregation.axisStep(for: now.addingTimeInterval(-86400)...now) == 2 * 3600)
        let fourDays = Aggregation.axisStep(for: now.addingTimeInterval(-86400 * 4)...now)
        #expect([6 * 3600, 8 * 3600, 12 * 3600].contains(fourDays))
        let eightDays = Aggregation.axisStep(for: now.addingTimeInterval(-86400 * 8)...now)
        #expect([8 * 3600, 12 * 3600, 86400].contains(eightDays))
        let threeMonths = Aggregation.axisStep(for: now.addingTimeInterval(-86400 * 90)...now)
        #expect(threeMonths >= 86400)
    }

    @Test func axisLabelUsesDayMonthAndNeverRepeatsBareMidnight() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let start = calendar.date(from: DateComponents(year: 2026, month: 6, day: 8, hour: 0))!
        let range = start...start.addingTimeInterval(86400 * 90)
        let ticks = Aggregation.axisTicks(for: range, calendar: calendar)
        let labels = ticks.map { Aggregation.axisLabel($0, range: range, calendar: calendar) }
        #expect(!labels.isEmpty)
        #expect(!labels.allSatisfy { $0 == "00:00" })
        #expect(labels.contains { $0.contains("/") })
        let day = calendar.date(from: DateComponents(year: 2026, month: 9, day: 12))!
        #expect(Aggregation.axisLabel(day, range: range, calendar: calendar) == "12/09")
    }

    @Test @MainActor func sharedToolsStayInSyncAcrossPanels() {
        let store = UsageStore(settings: AppSettings())
        store.panels = ChartPanel.defaultLayout(available: [.codex, .pi, .zcode])
        store.setToolsOnAllPanels([.codex, .pi])
        #expect(store.panels.allSatisfy { $0.tools == [.codex, .pi] })
        store.addPanel(kind: .line)
        #expect(store.panels.last?.tools == [.codex, .pi])
        #expect(store.sharedTools == [.codex, .pi])
    }

    @Test func bucketsUseOffsetOfTheEventNotOfNow() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        let day1 = calendar.date(from: DateComponents(year: 2026, month: 1, day: 1, hour: 23, minute: 30))!
        let day2 = calendar.date(from: DateComponents(year: 2026, month: 1, day: 2, hour: 0, minute: 30))!
        let events = [
            TokenEvent(date: day1, tool: .codex, input: 10, output: 0, total: 10),
            TokenEvent(date: day2, tool: .codex, input: 20, output: 0, total: 20),
        ]
        let start = calendar.startOfDay(for: day1)
        let range = start...start.addingTimeInterval(86400 * 2)
        let buckets = Aggregation.buckets(events: events, range: range, tools: [.codex], calendar: calendar)
        #expect(buckets.count == 2)
        #expect(buckets.first?.tokens == 10)
        #expect(buckets.last?.tokens == 20)
    }

    @Test @MainActor func injectedSettingsDoNotWriteUserSettingsFile() {
        let url = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/TokenGraph/settings.json")
        let before = try? Data(contentsOf: url)
        let store = UsageStore(settings: AppSettings())
        store.statuses = UsageStore.makeStatuses(from: [
            TokenEvent(date: Date(), tool: .codex, input: 1, output: 0, total: 1),
        ])
        store.setToolEnabled(.codex, enabled: false)
        store.setToolEnabled(.pi, enabled: true)
        let after = try? Data(contentsOf: url)
        #expect(before == after)
    }

    @Test func extraLoaderDoesNotCountParentAndMessageUsageTwice() {
        let date = Date(timeIntervalSince1970: 1_704_166_645)
        let object: [String: Any] = [
            "created_at": "2024-01-02T03:04:05Z",
            "usage": ["prompt_tokens": 10, "completion_tokens": 5],
            "message": [
                "usage": ["prompt_tokens": 10, "completion_tokens": 5],
            ],
        ]
        let events = ExtraJSONLLoader.eventsFromValue(object, tool: .hermes, fallback: date)
        #expect(events.count == 1)
        #expect(events.first?.total == 15)
    }

    @Test func extraLoaderDoesNotRecurseIntoChildArraysWhenParentHasUsage() {
        let date = Date(timeIntervalSince1970: 1_704_166_645)
        let object: [String: Any] = [
            "created_at": "2024-01-02T03:04:05Z",
            "usage": ["prompt_tokens": 10, "completion_tokens": 5],
            "messages": [
                ["created_at": "2024-01-02T03:04:05Z", "usage": ["prompt_tokens": 10, "completion_tokens": 5]],
            ],
        ]
        let events = ExtraJSONLLoader.eventsFromValue(object, tool: .hermes, fallback: date)
        #expect(events.count == 1)
        #expect(events.first?.total == 15)
    }

    @Test func failedLoaderEventsAreKeptFromPreviousCache() {
        let previous = [TokenEvent(date: Date(), tool: .cursor, input: 8, output: 1, total: 9)]
        let loaded = [TokenEvent(date: Date(), tool: .codex, input: 2, output: 0, total: 2)]
        let merged = UsageCache.mergePreservingFailedTools(loaded: loaded, previous: previous, failed: [.cursor])
        #expect(merged.contains { $0.tool == .cursor && $0.total == 9 })
        #expect(merged.contains { $0.tool == .codex && $0.total == 2 })
        let stamps = ["a": FileStamp(path: "a", size: 1, mtime: 1)]
        let incomplete = UsageSnapshot(savedAt: Date(), stamps: stamps, events: merged, failedTools: ["cursor"])
        let complete = UsageSnapshot(savedAt: Date(), stamps: stamps, events: merged, failedTools: [], cursorSavedAt: Date())
        #expect(!UsageCache.canReuse(incomplete, stamps: stamps))
        #expect(UsageCache.canReuse(complete, stamps: stamps))
        #expect(!UsageCache.canReuse(complete, stamps: [:]))
    }

    @Test func granularityKeepsHourAcrossDSTExtraHour() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        let end = calendar.date(from: DateComponents(year: 2026, month: 11, day: 2, hour: 12))!
        let within = end.addingTimeInterval(-(92 * 86400 + 3600))...end
        let over = end.addingTimeInterval(-(92 * 86400 + 3601))...end
        #expect(Aggregation.granularity(for: within) == .hour)
        #expect(Aggregation.granularity(for: over) == .day)
    }

    @Test func hourlyHeatmapFillsHourColumnsForPartialDay() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let start = calendar.date(from: DateComponents(year: 2026, month: 8, day: 21, hour: 10))!
        let events = [TokenEvent(date: start, tool: .codex, input: 10, output: 0, total: 10)]
        let range = start...start.addingTimeInterval(3600 * 5)
        let grid = Aggregation.heatmapCells(events: events, range: range, tools: [.codex], calendar: calendar)
        // Dia curto: 24 colunas de 1h (preenche largura), 1 linha.
        #expect(grid.rows == 1)
        #expect(grid.columns == 24)
        #expect(grid.cells.count == 24)
        #expect(grid.cells.filter { $0.tokens > 0 }.count == 1)
    }

    @Test func axisTicksKeepLeftEdgeWhenRangeStartsMidDay() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let start = calendar.date(from: DateComponents(year: 2026, month: 1, day: 15, hour: 12))!
        let range = start...start.addingTimeInterval(86400 * 120)
        let ticks = Aggregation.axisTicks(for: range, calendar: calendar)
        #expect(ticks.first == start)
    }

    @Test @MainActor func hideZeroToggleKeepsZeroToolsWhenOff() {
        let store = UsageStore(settings: AppSettings())
        let start = store.range.lowerBound.addingTimeInterval(3600)
        store.events = [
            TokenEvent(date: start, tool: .codex, input: 10, output: 0, total: 10),
            TokenEvent(date: Date(timeIntervalSince1970: 1), tool: .claude, input: 0, output: 0, total: 0),
        ]
        store.setToolEnabled(.claude, enabled: true)
        var panel = ChartPanel(title: "Linha", kind: .line, tools: [.codex, .claude], colorMode: .brand, hideZeroTools: false)
        store.panels = [panel]
        let shown = store.plottedTools(in: panel, range: store.range)
        #expect(shown.contains(.claude))
        #expect(shown.contains(.codex))
        panel.hideZeroTools = true
        store.panels = [panel]
        let hidden = store.plottedTools(in: panel, range: store.range)
        #expect(hidden.contains(.codex))
        #expect(!hidden.contains(.claude))
    }

    @Test @MainActor func emptyPanelDoesNotUsePrefixOfAllTools() {
        let installed: Set<ToolID> = [.codex, .claude, .cursor]
        let store = UsageStore(settings: AppSettings(), installedTools: installed)
        store.panels = []
        store.addPanel(kind: .line)
        #expect(store.panels.last?.tools == installed)
        let emptyStore = UsageStore(settings: AppSettings(), installedTools: [])
        emptyStore.panels = []
        emptyStore.addPanel(kind: .line)
        #expect(emptyStore.panels.last?.tools == [])
    }

    @Test func heatmapColumnCaptionUsesDaysWhenHourly() {
        let now = Date()
        #expect(Aggregation.heatmapColumnCaption(columns: 15, range: now.addingTimeInterval(-86400 * 15)...now) == "15 dias · 8h")
        #expect(Aggregation.heatmapColumnCaption(columns: 30, range: now.addingTimeInterval(-86400 * 30)...now) == "30 dias")
        #expect(Aggregation.heatmapColumnCaption(columns: 16, range: now.addingTimeInterval(-86400 * 183)...now) == "16 semanas")
    }

    @Test func heatmapDoesNotDoubleCountRepeatedDSTHour() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        let iso = ISO8601DateFormatter()
        let start = iso.date(from: "2026-11-01T04:00:00Z")!
        let end = iso.date(from: "2026-11-01T08:00:00Z")!
        let first = iso.date(from: "2026-11-01T05:30:00Z")!
        let second = iso.date(from: "2026-11-01T06:30:00Z")!
        let events = [
            TokenEvent(date: first, tool: .codex, input: 10, output: 0, total: 10),
            TokenEvent(date: second, tool: .codex, input: 20, output: 0, total: 20),
        ]
        let grid = Aggregation.heatmapCells(events: events, range: start...end, tools: [.codex], calendar: calendar)
        let buckets = Aggregation.buckets(events: events, range: start...end, tools: [.codex], calendar: calendar)
        #expect(buckets.reduce(0) { $0 + $1.tokens } == 30)
        #expect(Set(buckets.map(\.date)).count >= 1)
        let filled = grid.cells.filter { $0.tokens > 0 }
        #expect(filled.count == 1)
        #expect(filled.first?.tokens == 30)
        #expect(filled.first?.rowIndex == 0)
        #expect(grid.cells.reduce(0) { $0 + max($1.tokens, 0) } == 30)
        #expect(grid.max == 30)
    }

    @Test func heatmapKeepsOddHourAfterDSTSpringForward() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        let start = calendar.date(from: DateComponents(year: 2026, month: 3, day: 29, hour: 0))!
        let odd = calendar.date(from: DateComponents(year: 2026, month: 3, day: 29, hour: 3, minute: 30))!
        let events = [
            TokenEvent(date: odd, tool: .codex, input: 123, output: 0, total: 123),
        ]
        // +1 dia civil (não +86400s: no DST de primavera o dia tem 23h).
        let end = calendar.date(byAdding: .day, value: 1, to: start)!
        let range = start...end
        let grid = Aggregation.heatmapCells(events: events, range: range, tools: [.codex], calendar: calendar)
        #expect(grid.cells.reduce(0) { $0 + max($1.tokens, 0) } == 123)
    }

    @Test @MainActor func enablingToolPutsItBackOnEveryPanel() {
        let store = UsageStore(settings: AppSettings())
        store.panels = ChartPanel.defaultLayout(available: [.codex])
        store.setToolsOnAllPanels([.codex])
        store.events = [TokenEvent(date: Date(timeIntervalSince1970: 1), tool: .claude, input: 1, output: 0, total: 1)]
        store.setToolEnabled(.claude, enabled: true)
        #expect(store.panels.allSatisfy { $0.tools.contains(.claude) })
    }

    @Test func bestFitKeepsRangeWhenThereIsASinglePoint() {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let events = [
            TokenEvent(date: start, tool: .cursor, input: 10, output: 1, total: 11),
        ]
        let range = start...start.addingTimeInterval(86400 * 120)
        let trimmed = Aggregation.trimLeadingEmpty(events: events, range: range, tools: [.cursor])
        #expect(trimmed == range)
    }

    @Test func denseBucketsGoToZeroAcrossEmptySlots() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let hour0 = calendar.date(from: DateComponents(year: 2026, month: 7, day: 1, hour: 10))!
        let hour2 = calendar.date(from: DateComponents(year: 2026, month: 7, day: 1, hour: 12))!
        let hour1 = calendar.date(from: DateComponents(year: 2026, month: 7, day: 1, hour: 11))!
        let range = hour0...hour2.addingTimeInterval(3599)
        let sparse = [
            TimeBucket(date: hour0, tool: .codex, tokens: 100),
            TimeBucket(date: hour2, tool: .codex, tokens: 50),
        ]
        let dense = Aggregation.denseBuckets(from: sparse, range: range, tools: [.codex], calendar: calendar)
        let byDate = Dictionary(uniqueKeysWithValues: dense.map { ($0.date, $0.tokens) })
        #expect(byDate[hour0] == 100)
        #expect(byDate[hour1] == 0)
        #expect(byDate[hour2] == 50)
    }

    @Test func denseCumulativeHoldsValueAcrossEmptySlots() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let hour0 = calendar.date(from: DateComponents(year: 2026, month: 7, day: 1, hour: 10))!
        let hour2 = calendar.date(from: DateComponents(year: 2026, month: 7, day: 1, hour: 12))!
        let hour1 = calendar.date(from: DateComponents(year: 2026, month: 7, day: 1, hour: 11))!
        let range = hour0...hour2.addingTimeInterval(3599)
        let sparse = [
            TimeBucket(date: hour0, tool: .codex, tokens: 100),
            TimeBucket(date: hour2, tool: .codex, tokens: 50),
        ]
        let dense = Aggregation.denseCumulative(from: sparse, range: range, calendar: calendar)
        let byDate = Dictionary(uniqueKeysWithValues: dense.map { ($0.date, $0.tokens) })
        #expect(byDate[hour0] == 100)
        #expect(byDate[hour1] == 100)
        #expect(byDate[hour2] == 150)
    }

    @Test func denseModelPointsGoToZeroAcrossEmptySlots() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let hour0 = calendar.date(from: DateComponents(year: 2026, month: 7, day: 1, hour: 10))!
        let hour2 = calendar.date(from: DateComponents(year: 2026, month: 7, day: 1, hour: 12))!
        let hour1 = calendar.date(from: DateComponents(year: 2026, month: 7, day: 1, hour: 11))!
        let range = hour0...hour2.addingTimeInterval(3599)
        let sparse = [
            ModelPoint(date: hour0, model: "gpt", tokens: 40),
            ModelPoint(date: hour2, model: "gpt", tokens: 10),
        ]
        let dense = Aggregation.denseModelPoints(from: sparse, range: range, models: ["gpt"], calendar: calendar)
        let byDate = Dictionary(uniqueKeysWithValues: dense.map { ($0.date, $0.tokens) })
        #expect(byDate[hour0] == 40)
        #expect(byDate[hour1] == 0)
        #expect(byDate[hour2] == 10)
    }

    @Test func sqliteErrorHasReadableDescription() {
        #expect(SQLiteError.open("opencode.db").errorDescription?.contains("opencode.db") == true)
        #expect(SQLiteError.busy("opencode.db").errorDescription?.contains("em uso") == true)
        #expect(SQLiteError.prepare("no such table").errorDescription?.contains("no such table") == true)
    }

    @Test func heatmapHeadingMarksStaySparseForManyDayColumns() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let start = calendar.date(from: DateComponents(year: 2026, month: 8, day: 6))!
        let end = calendar.date(from: DateComponents(year: 2026, month: 9, day: 6, hour: 23))!
        var cells: [HeatmapCell] = []
        for column in 0..<32 {
            let day = calendar.date(byAdding: .day, value: column, to: start)!
            cells.append(HeatmapCell(date: day, tokens: column == 0 ? 1 : 0, weekIndex: column, rowIndex: 0))
        }
        let marks = Aggregation.headingMarks(cells: cells, columns: 32, rows: 12, calendar: calendar, maxLabels: 8)
        #expect(marks.count <= 9)
        #expect(marks.first?.column == 0)
        #expect(marks.count >= 2)
        // Colunas consecutivas não podem todas receber rótulo.
        let gaps = zip(marks, marks.dropFirst()).map { $1.column - $0.column }
        #expect(gaps.allSatisfy { $0 >= 2 })
        _ = end
    }
}

extension AggregationTests {
    @Test func heatmapPreservesEntireRollingRange() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let start = calendar.date(from: DateComponents(year: 2026, month: 8, day: 30, hour: 12, minute: 15))!
        for days in [1, 7, 30] {
            let end = calendar.date(byAdding: .day, value: days, to: start)!
            let events = [start, start.addingTimeInterval(3600), end].map {
                TokenEvent(date: $0, tool: .codex, model: "boundary", input: 100, output: 0, total: 100)
            }
            let grid = Aggregation.heatmapCells(events: events, range: start...end, tools: [.codex], calendar: calendar)
            #expect(grid.cells.reduce(0) { $0 + max(0, $1.tokens) } == 300)
            #expect(grid.cells.allSatisfy { $0.weekIndex < grid.columns && $0.rowIndex < grid.rows })
            let insights = Aggregation.insights(events: events, range: start...end, tools: [.codex], now: end, calendar: calendar)
            #expect(insights.recentModels.first?.tokens == 300)
        }
    }
}


extension AggregationTests {
    @Test func heatmapCivilColumnDatesStayAlignedAcrossDST() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        let start = calendar.date(from: DateComponents(year: 2026, month: 11, day: 1))!
        let end = calendar.date(byAdding: .day, value: 1, to: start)!
        let event = calendar.date(from: DateComponents(year: 2026, month: 11, day: 1, hour: 3, minute: 30))!
        let grid = Aggregation.heatmapCells(events: [TokenEvent(date: event, tool: .codex, input: 10, output: 0, total: 10)], range: start...end, tools: [.codex], calendar: calendar)
        let filled = grid.cells.first { $0.tokens > 0 }
        #expect(filled?.weekIndex == 3)
        #expect(filled.map { calendar.component(.hour, from: $0.date) } == 3)
    }

    @Test func heatmapMarksHoursOutsidePartialDay() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let start = calendar.date(from: DateComponents(year: 2026, month: 9, day: 1, hour: 10))!
        let grid = Aggregation.heatmapCells(events: [], range: start...start.addingTimeInterval(5 * 3600), tools: [.codex], calendar: calendar)
        #expect(grid.cells.prefix(10).allSatisfy { $0.tokens == -1 })
        #expect(grid.cells[10].tokens == 0)
        #expect(grid.cells[15].tokens == 0)
        #expect(grid.cells.suffix(8).allSatisfy { $0.tokens == -1 })
    }
}


extension AggregationTests {
    @Test func partialMultiDayRangeKeepsFinalColumnAndMultipleRows() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let start = Date(timeIntervalSince1970: 1_780_000_000)
        let end = start.addingTimeInterval(33 * 3600)
        let event = TokenEvent(date: end.addingTimeInterval(-60), tool: .codex, input: 5, output: 0, total: 5)
        let grid = Aggregation.heatmapCells(events: [event], range: start...end, tools: [.codex], calendar: calendar)
        #expect(grid.rows == 6)
        #expect(grid.columns == 33)
        #expect(grid.cells.first { $0.tokens > 0 }?.weekIndex == 32)
        #expect(grid.cells.reduce(0) { $0 + max(0, $1.tokens) } == 5)
    }
}


extension AggregationTests {
    @Test func partialFirstDayHeadingDoesNotCollideWithNextDay() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let start = calendar.date(from: DateComponents(year: 2026, month: 9, day: 1, hour: 22))!
        let grid = Aggregation.heatmapCells(events: [], range: start...start.addingTimeInterval(7 * 86400), tools: [.codex], calendar: calendar)
        let marks = Aggregation.headingMarks(cells: grid.cells, columns: grid.columns, rows: grid.rows, calendar: calendar, maxLabels: Int(Double(grid.columns) * 27 / 40))
        #expect(marks.count > 1)
        #expect(zip(marks, marks.dropFirst()).allSatisfy { $1.column - $0.column >= 2 })
    }
}
