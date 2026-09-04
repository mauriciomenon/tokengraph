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

    @Test func heatmapCellsDoNotGrowWithSpareWidth() {
        let wide = HeatmapLayout.cellSize(availableWidth: 1800, columns: 53)
        #expect(wide == HeatmapLayout.idealCell)
        let tight = HeatmapLayout.cellSize(availableWidth: 400, columns: 53)
        #expect(tight < HeatmapLayout.idealCell)
        #expect(tight >= HeatmapLayout.minCell)
    }
}
