import Foundation
import Testing
@testable import TokenGraphCore

extension AggregationTests {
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

    @Test func bucketsUseOffsetOfTheEventNotOfNow() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        let day1 = calendar.date(from: DateComponents(year: 2026, month: 1, day: 1, hour: 23, minute: 30))!
        let day2 = calendar.date(from: DateComponents(year: 2026, month: 1, day: 2, hour: 0, minute: 30))!
        let events = [
            TokenEvent(date: day1, tool: .codex, input: 10, output: 0, total: 10),
            TokenEvent(date: day2, tool: .codex, input: 20, output: 0, total: 20)
        ]
        let start = calendar.startOfDay(for: day1)
        let range = start...start.addingTimeInterval(86400 * 2)
        let buckets = Aggregation.buckets(events: events, range: range, tools: [.codex], calendar: calendar)
        #expect(buckets.count == 2)
        #expect(buckets.first?.tokens == 10)
        #expect(buckets.last?.tokens == 20)
    }

    @Test func axisTicksKeepLeftEdgeWhenRangeStartsMidDay() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let start = calendar.date(from: DateComponents(year: 2026, month: 1, day: 15, hour: 12))!
        let range = start...start.addingTimeInterval(86400 * 120)
        let ticks = Aggregation.axisTicks(for: range, calendar: calendar)
        #expect(ticks.first == start)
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
            TimeBucket(date: hour2, tool: .codex, tokens: 50)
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
            TimeBucket(date: hour2, tool: .codex, tokens: 50)
        ]
        let dense = Aggregation.denseCumulative(from: sparse, range: range, calendar: calendar)
        let byDate = Dictionary(uniqueKeysWithValues: dense.map { ($0.date, $0.tokens) })
        #expect(byDate[hour0] == 100)
        #expect(byDate[hour1] == 100)
        #expect(byDate[hour2] == 150)
    }
}
