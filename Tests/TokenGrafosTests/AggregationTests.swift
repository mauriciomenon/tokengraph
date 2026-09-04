import Foundation
import Testing
@testable import TokenGrafosCore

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
        for panel in ChartPanel.defaultLayout(available: [.cursor, .claude, .codex]) {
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

    @Test func heatmapFillsAvailableWidth() {
        let wide = HeatmapLayout.cell(availableWidth: 1800, availableHeight: 320, columns: 53, rows: 7)
        #expect(wide.width > 20)
        #expect(wide.height > 20)
        let tight = HeatmapLayout.cell(availableWidth: 400, availableHeight: 320, columns: 53, rows: 7)
        #expect(tight.width < wide.width)
        #expect(tight.width >= HeatmapLayout.minCell)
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
