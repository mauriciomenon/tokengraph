import Foundation
import Testing
@testable import TokenGraphCore

struct AggregationTests {
    @Test func customRangeKeepsDateAndTime() {
        let from = Date(timeIntervalSince1970: 1_700_000_000)
        let to = Date(timeIntervalSince1970: 1_700_086_400)
        let range = Aggregation.range(preset: .custom, from: from, to: to)
        #expect(range.lowerBound == from)
        #expect(range.upperBound == to)
    }

    @Test func hourGranularityForShortWindows() {
        let now = Date()
        let range = now.addingTimeInterval(-3600 * 12)...now
        #expect(Aggregation.granularity(for: range) == .hour)
    }

    @Test func granularityAdaptsToRangeLength() {
        let now = Date()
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
        ]
        let range = d0...d5
        let info = Aggregation.insights(events: events, range: range, tools: [.codex], now: d5, calendar: calendar)
        #expect(info.mostUsed?.name == "gpt-5.6-sol")
        #expect(info.longestStreak == 3)
        #expect(info.currentStreak == 1)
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

    @Test func heatmapCapsCellSoShortRangesDoNotBecomeMegaSquares() {
        let month = HeatmapLayout.cell(availableWidth: 1400, availableHeight: 0, columns: 5, rows: 7)
        #expect(month.width == HeatmapLayout.maxCell)
        #expect(month.width == month.height)
        let threeMonths = HeatmapLayout.cell(availableWidth: 1400, availableHeight: 0, columns: 14, rows: 7)
        #expect(threeMonths.width == HeatmapLayout.maxCell)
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
        #expect(settings.disabledTools.isEmpty)
        #expect(settings.enabledTools.isEmpty)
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
        let day1 = calendar.date(from: DateComponents(year: 2026, month: 9, day: 4, hour: 23, minute: 30)) ?? Date()
        let day2 = calendar.date(from: DateComponents(year: 2026, month: 9, day: 5, hour: 0, minute: 30)) ?? Date()
        let events = [
            TokenEvent(date: day1, tool: .codex, input: 10, output: 1, total: 11),
            TokenEvent(date: day2, tool: .codex, input: 20, output: 2, total: 22),
        ]
        let start = calendar.startOfDay(for: day1)
        let range = start...start.addingTimeInterval(86400 * 2)
        let buckets = Aggregation.buckets(events: events, range: range, tools: [.codex], calendar: calendar)
        #expect(buckets.count == 2)
        #expect(buckets.first?.tokens == 11)
        #expect(buckets.last?.tokens == 22)
    }

    @Test func bucketsWithFloorCacheIsFastWithRealVolume() {
        let base = Date()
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
        let start = Date()
        let buckets = Aggregation.buckets(events: events, range: range, tools: Set(ToolID.allCases))
        let elapsed = Date().timeIntervalSince(start)
        #expect(!buckets.isEmpty)
        #expect(elapsed < 0.4)
    }

    @Test func totalsByToolIsSinglePassAndFastWithRealVolume() {
        let base = Date()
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
        let start = Date()
        let totals = Aggregation.totalsByTool(events: events, range: range)
        let elapsed = Date().timeIntervalSince(start)
        #expect(totals[.codex]?.total ?? 0 > 0)
        #expect(elapsed < 0.5)
    }

    @Test func modelBarsKeepAtLeastFiveWhenAvailable() {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        var events = [TokenEvent(date: start, tool: .codex, model: "grande", input: 10_000, output: 0, total: 10_000)]
        for index in 0..<20 {
            events.append(TokenEvent(date: start, tool: .codex, model: "nano-\(index)", input: 10, output: 0, total: 10))
        }
        let rows = Aggregation.modelBars(events: events, range: start...start.addingTimeInterval(60), tools: [.codex])
        #expect(rows.count == 5)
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

    @Test func percentFormatsZeroOrOneDecimal() {
        #expect(TokenFormat.percent(37, of: 48) == "77%")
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
        let start = Date(timeIntervalSince1970: 1_700_000_000)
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
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        store.events = [
            TokenEvent(date: start, tool: .codex, model: "gpt-5", input: 10, output: 1, total: 11),
        ]
        store.statuses = UsageStore.makeStatuses(from: store.events)
        #expect(store.isToolEnabled(.codex))
        #expect(!store.isToolEnabled(.pi))
        store.setToolEnabled(.pi, enabled: true)
        #expect(store.isToolEnabled(.pi))
        #expect(store.settings.enabledTools.contains("pi"))
        store.setToolEnabled(.pi, enabled: false)
        #expect(!store.isToolEnabled(.pi))
        #expect(!store.settings.enabledTools.contains("pi"))
        #expect(!store.settings.disabledTools.contains("pi"))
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

    @Test @MainActor func freshStoreHasNoUndoAndYearRange() {
        let store = UsageStore(settings: AppSettings())
        #expect(!store.canUndo)
        #expect(store.preset == .year)
        let days = store.range.upperBound.timeIntervalSince(store.range.lowerBound) / 86400
        #expect(days > 360 && days < 370)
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
        let start = Date(timeIntervalSince1970: 1_700_000_000)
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

    @Test func zcodeParsesModelCompleteWithTrackedModel() {
        var model = ""
        let request: [String: Any] = [
            "type": "model_request",
            "timestamp": "2026-09-01T10:00:00Z",
            "payload": ["modelRef": ["modelId": "glm-5.2", "providerId": "zai"]],
        ]
        #expect(ZcodeLoader.process(line: request, currentModel: &model) == nil)
        #expect(model == "glm-5.2")
        let complete: [String: Any] = [
            "type": "model_complete",
            "timestamp": "2026-09-01T10:00:05Z",
            "payload": ["usage": ["inputTokens": 100, "outputTokens": 20, "totalTokens": 120, "cacheReadTokens": 5, "cacheWriteTokens": 5]],
        ]
        let event = ZcodeLoader.process(line: complete, currentModel: &model)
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
        let range = start...start.addingTimeInterval(3600 * 5)
        let grid = Aggregation.heatmapCells(events: events, range: range, tools: [.codex], calendar: calendar)
        #expect(grid.rows == 12)
        #expect(grid.rowLabels == (0..<12).map { String(format: "%02dh", $0 * 2) })
        let filled = grid.cells.filter { $0.tokens > 0 }
        #expect(filled.count == 1)
        #expect(filled.first?.tokens == 15)
        #expect(filled.first?.rowIndex == 5)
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

    @Test func bestFitKeepsRangeWhenThereIsASinglePoint() {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let events = [
            TokenEvent(date: start, tool: .cursor, input: 10, output: 1, total: 11),
        ]
        let range = start...start.addingTimeInterval(86400 * 120)
        let trimmed = Aggregation.trimLeadingEmpty(events: events, range: range, tools: [.cursor])
        #expect(trimmed == range)
    }
}
