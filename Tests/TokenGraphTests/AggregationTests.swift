import Foundation
import Testing
@testable import TokenGraphCore

struct AggregationTests {
    @Test func stackedOrderMantemAMesmaSerieNaMesmaAlturaEmTodasAsBarras() {
        let day0 = Date(timeIntervalSince1970: 1_700_000_000)
        let day1 = day0.addingTimeInterval(86400)
        struct Item { let date: Date; let tokens: Int; let name: String }
        // Na segunda barra o "z" e o maior: com a ordem por uso do dia ele subiria
        // para a base e a cor mudaria de altura. A ordem da legenda manda.
        let items = [
            Item(date: day1, tokens: 99, name: "z"),
            Item(date: day0, tokens: 1, name: "z"),
            Item(date: day1, tokens: 5, name: "a"),
            Item(date: day0, tokens: 20, name: "a"),
            Item(date: day1, tokens: 7, name: "fora")
        ]
        let ordered = Aggregation.stackedOrder(items, name: \.name, order: ["a", "z"], date: \.date)
        // Serie por posicao fixa na legenda; fora da lista vai para o fim da pilha;
        // dentro da serie, ordem de data.
        #expect(ordered.map(\.name) == ["a", "a", "z", "z", "fora"])
        #expect(ordered.map(\.date) == [day0, day1, day0, day1, day1])
    }

    @Test(arguments: [0, 1, 2]) func aggregationFiltersKeepInclusiveBounds(count: Int) {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let end = start.addingTimeInterval(3600)
        let range = start...end
        let included = Array([
            TokenEvent(date: start, tool: .codex, model: "openai/gpt", input: 3, output: 2, total: 9),
            TokenEvent(date: end, tool: .codex, model: "gpt", input: 7, output: 4, total: 15)
        ].prefix(count))
        let excluded = [
            TokenEvent(
                date: start.addingTimeInterval(-1), tool: .codex, model: "other", input: 100, output: 100, total: 200),
            TokenEvent(
                date: end.addingTimeInterval(1), tool: .codex, model: "other", input: 100, output: 100, total: 200),
            TokenEvent(date: start, tool: .claude, model: "other", input: 100, output: 100, total: 200)
        ]
        let events = excluded + included.reversed()
        let expected = [0, 9, 24][count]
        let totals = Aggregation.totals(events: events, range: range, tools: [.codex])
        #expect(totals.input == [0, 3, 10][count])
        #expect(totals.output == [0, 2, 6][count])
        #expect(totals.total == expected)
        #expect(totals.eventCount == count)
        #expect(Aggregation.totals(events: events, range: range, tools: []).total == 0)
        #expect(Aggregation.filtered(events, range: range, tools: [.codex]) == Array(included.reversed()))
        #expect(
            Aggregation.buckets(events: events, range: range, tools: [.codex]).reduce(0) { $0 + $1.tokens } == expected)
        #expect(Aggregation.modelGrandTotal(events: events, range: range, tools: [.codex]) == expected)
        #expect(
            Aggregation.modelBars(events: events, range: range, tools: [.codex]).reduce(0) { $0 + $1.tokens }
                == expected)
        #expect(
            Aggregation.modelBuckets(events: events, range: range, tools: [.codex], topModels: ["gpt"]).reduce(0) {
                $0 + $1.tokens
            } == expected)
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
            TokenEvent(date: first, tool: .codex, input: 0, output: 0, total: 0)
        ].prefix(count))
        let events = included + [
            TokenEvent(date: start, tool: .claude, input: 1, output: 0, total: 1),
            TokenEvent(date: start.addingTimeInterval(-1), tool: .codex, input: 1, output: 0, total: 1)
        ]
        #expect(
            Aggregation.trimLeadingEmpty(events: events, range: range, tools: [.codex])
                == (count == 2 ? first...range.upperBound : range))
        #expect(Aggregation.trimLeadingEmpty(events: events, range: range, tools: []) == range)
        if let event = included.first {
            #expect(
                Aggregation.trimLeadingEmpty(events: [event, event], range: range, tools: [.codex]) == event
                    .date...range.upperBound)
            let boundary = TokenEvent(date: start, tool: .codex, input: 0, output: 0, total: 0)
            #expect(Aggregation.trimLeadingEmpty(events: [event, boundary], range: range, tools: [.codex]) == range)
        }
    }

    @Test func customRangeKeepsDateAndTime() {
        let from = Date(timeIntervalSince1970: 1_700_000_000)
        let end = Date(timeIntervalSince1970: 1_700_086_400)
        let range = Aggregation.range(preset: .custom, from: from, to: end)
        #expect(range.lowerBound == from)
        #expect(range.upperBound == end)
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
            TokenEvent(date: start.addingTimeInterval(3600), tool: .claude, input: 20, output: 5, total: 25)
        ]
        let range = start...start.addingTimeInterval(7200)
        let buckets = Aggregation.buckets(events: events, range: range, tools: [.cursor, .claude])
        let cumulative = Aggregation.cumulative(from: buckets)
        #expect(cumulative.last?.tokens == 40)
    }

    @Test func last365DaysPresetCovers365Days() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let range = Aggregation.range(preset: .last365d, from: now, to: now, now: now)
        #expect(range.upperBound == now)
        let days = range.upperBound.timeIntervalSince(range.lowerBound) / 86400
        #expect(days > 360 && days < 370)
    }

    @Test func bestFitTrimsLeadingEmptyWhenThereAreTwoPoints() {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let events = [
            TokenEvent(date: start.addingTimeInterval(86400 * 120), tool: .cursor, input: 10, output: 1, total: 11),
            TokenEvent(date: start.addingTimeInterval(86400 * 150), tool: .cursor, input: 10, output: 1, total: 11)
        ]
        let range = start...start.addingTimeInterval(86400 * 180)
        let trimmed = Aggregation.trimLeadingEmpty(events: events, range: range, tools: [.cursor])
        #expect(trimmed.lowerBound > range.lowerBound)
        #expect(trimmed.upperBound == range.upperBound)
    }

    @Test func bucketsRespectLocalDayBoundaries() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Sao_Paulo") ?? .current
        let day1 = calendar.date(from: DateComponents(year: 2026, month: 9, day: 4, hour: 23, minute: 30))!
        let day2 = calendar.date(from: DateComponents(year: 2026, month: 9, day: 5, hour: 0, minute: 30))!
        let events = [
            TokenEvent(date: day1, tool: .codex, input: 10, output: 1, total: 11),
            TokenEvent(date: day2, tool: .codex, input: 20, output: 2, total: 22)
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

    @Test func hoverLabelUsesDayMonthAndHour() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let start = calendar.date(from: DateComponents(year: 2026, month: 9, day: 5, hour: 14))!
        let hourRange = start.addingTimeInterval(-3600)...start.addingTimeInterval(3600)
        #expect(Aggregation.hoverLabel(start, range: hourRange, calendar: calendar) == "05/09 14:00")
        let dayRange = start.addingTimeInterval(-86400 * 120)...start
        #expect(Aggregation.hoverLabel(start, range: dayRange, calendar: calendar) == "05/09")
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

    @Test func bestFitKeepsRangeWhenThereIsASinglePoint() {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let events = [
            TokenEvent(date: start, tool: .cursor, input: 10, output: 1, total: 11)
        ]
        let range = start...start.addingTimeInterval(86400 * 120)
        let trimmed = Aggregation.trimLeadingEmpty(events: events, range: range, tools: [.cursor])
        #expect(trimmed == range)
    }
    @Test @MainActor func inventoryCountsPeriodEventsIncludingDisabledToolsAndZeroTokens() {
        let store = UsageStore(settings: AppSettings(), installedTools: [.codex, .claude])
        let start = store.range.lowerBound
        store.events = [
            TokenEvent(date: start, tool: .codex, input: 10, output: 0, total: 10),
            TokenEvent(date: store.range.upperBound, tool: .codex, input: 0, output: 0, total: 0),
            TokenEvent(date: start.addingTimeInterval(-1), tool: .codex, input: 99, output: 0, total: 99),
            TokenEvent(date: start, tool: .claude, input: 20, output: 0, total: 20)
        ]
        store.setToolEnabled(.codex, enabled: false)
        #expect(store.periodInventoryByTool[.codex]?.eventCount == 2)
        #expect(store.periodInventoryByTool[.codex]?.total == 10)
        #expect(store.periodTotals.eventCount == 1)
        #expect(store.inventoryByTool(range: start...start)[.codex]?.eventCount == 1)
        store.events.append(TokenEvent(date: start, tool: .codex, input: 0, output: 0, total: 0))
        #expect(store.periodInventoryByTool[.codex]?.eventCount == 3)
    }

}

/// Vao de separacao entre os segmentos empilhados: o BarMark nao tem contorno,
/// entao a fronteira interna e descontada do desenho.
