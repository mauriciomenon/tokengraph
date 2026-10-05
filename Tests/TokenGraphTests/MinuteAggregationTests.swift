import Foundation
import Testing
@testable import TokenGraphCore

struct MinuteAggregationTests {
    @Test(arguments: [ToolID.devin, .codex, .cursor, .minimax])
    @MainActor func navegacaoPorMinutoMantemFerramentasEModelosCoerentes(tool: ToolID) throws {
        let start = try #require(JSONValue.date("2026-10-05T12:30:00Z"))
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        #expect(!store.persistsUserData)
        store.preset = .custom
        store.events = [
            TokenEvent(date: start.addingTimeInterval(-1), tool: tool, model: "fora",
                       input: 9999, output: 0, total: 9999),
            TokenEvent(date: start.addingTimeInterval(5), tool: tool, model: "primeiro",
                       input: 80, output: 20, total: 100),
            TokenEvent(date: start.addingTimeInterval(65), tool: tool, model: "segundo",
                       input: 800, output: 100, total: 900)
        ]
        for minute in [0, 1, 0] {
            store.customFrom = start.addingTimeInterval(Double(minute * 60))
            store.customTo = store.customFrom.addingTimeInterval(59.999)
            let range = store.range
            let expected = minute == 0
                ? TokenTotals(input: 80, output: 20, total: 100, eventCount: 1)
                : TokenTotals(input: 800, output: 100, total: 900, eventCount: 1)
            let model = minute == 0 ? "primeiro" : "segundo"
            // A segunda leitura exercita os resultados memoizados do mesmo periodo.
            for _ in 0..<2 {
                #expect(store.totals(range: range, tools: [tool]) == expected)
                #expect(store.inventoryByTool(range: range) == [tool: expected])
                #expect(store.modelBars(range: range, tools: [tool], limit: 12)
                        == [ModelStat(name: model, tokens: expected.total)])
                let buckets = store.buckets(range: range, tools: [tool])
                #expect(buckets.reduce(0) { $0 + $1.tokens } == expected.total)
                #expect(buckets.allSatisfy { range.contains($0.date) && $0.tool == tool })
                let points = store.denseModelBuckets(range: range, tools: [tool], limit: 12)
                #expect(points.reduce(0) { $0 + $1.tokens } == expected.total)
                #expect(points.allSatisfy { range.contains($0.date) && $0.model == model })
            }
        }
    }
}
