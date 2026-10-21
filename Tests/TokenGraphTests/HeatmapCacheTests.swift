import Foundation
import Testing
@testable import TokenGraphCore

struct HeatmapCacheTests {
    private let start = Date(timeIntervalSince1970: 1_768_003_200)

    /// Multi-dia: coluna = dia, entao a largura (cap de colunas) nao muda a grade e a celula vem do
    /// cache; mudar o Intervalo (altura da faixa das linhas) refaz.
    @Test @MainActor func equivalentHourlyPlansReuseCellsUntilColumnHoursChange() {
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        let range = start...start.addingTimeInterval(7 * 86400)
        #expect(Calendar.current.timeZone.secondsFromGMT(for: range.lowerBound)
            == Calendar.current.timeZone.secondsFromGMT(for: range.upperBound))
        store.events = [TokenEvent(date: start.addingTimeInterval(12 * 3600), tool: .codex,
                                   input: 20, output: 10, total: 30)]
        let first = store.heatmapCells(range: range, tools: [.codex], maxColumns: 42)
        #expect((7...8).contains(first.columns)) // 7 dias de conteudo; 8 se o inicio nao cai na meia-noite
        #expect(first.rows == 6)
        #expect(first.cells.count == first.columns * first.rows)
        #expect(first.cells.reduce(0) { $0 + max(0, $1.tokens) } == 30)
        for cap in [43, 83, 84] {
            let cached = store.heatmapCells(range: range, tools: [.codex], maxColumns: cap)
            first.cells.withUnsafeBufferPointer { original in
                cached.cells.withUnsafeBufferPointer { reused in
                    #expect(original.baseAddress == reused.baseAddress)
                }
            }
            #expect(cached.columns == first.columns)
            #expect(cached.rows == first.rows)
            #expect(cached.rowLabels == first.rowLabels)
            #expect(cached.max == first.max)
        }
        let finer = store.heatmapCells(range: range, tools: [.codex], maxColumns: 84, intervalo: .hours1)
        first.cells.withUnsafeBufferPointer { original in
            finer.cells.withUnsafeBufferPointer { rebuilt in
                #expect(original.baseAddress != rebuilt.baseAddress)
            }
        }
        #expect(finer.columns == first.columns)
        #expect(finer.rows == 24)
        #expect(finer.cells.count == finer.columns * finer.rows)
        #expect(finer.cells.reduce(0) { $0 + max(0, $1.tokens) } == 30)
    }

    @Test @MainActor func dailyPlanReusesCellsAcrossColumnCaps() {
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        let range = start...start.addingTimeInterval(120 * 86400)
        store.events = [TokenEvent(date: start.addingTimeInterval(12 * 3600), tool: .codex,
                                   input: 20, output: 10, total: 30)]
        let first = store.heatmapCells(range: range, tools: [.codex], maxColumns: 42)
        #expect(first.rows == 7)
        #expect(!first.cells.isEmpty)
        #expect(first.cells.reduce(0) { $0 + max(0, $1.tokens) } == 30)
        for cap in [1, 43, 83, 84, 200] {
            let cached = store.heatmapCells(range: range, tools: [.codex], maxColumns: cap)
            first.cells.withUnsafeBufferPointer { original in
                cached.cells.withUnsafeBufferPointer { reused in
                    #expect(original.baseAddress == reused.baseAddress)
                }
            }
            #expect(cached.columns == first.columns)
            #expect(cached.rows == first.rows)
            #expect(cached.rowLabels == first.rowLabels)
            #expect(cached.max == first.max)
        }
    }

    @Test @MainActor func eventsAndDisabledToolsInvalidateCachedCells() {
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        let range = start...start.addingTimeInterval(7 * 86400)
        let date = start.addingTimeInterval(12 * 3600)
        store.events = [TokenEvent(date: date, tool: .codex, input: 10, output: 0, total: 10)]
        let first = store.heatmapCells(range: range, tools: [.codex, .claude], maxColumns: 42)
        store.events.append(TokenEvent(date: date, tool: .claude, input: 20, output: 0, total: 20))
        let updated = store.heatmapCells(range: range, tools: [.codex, .claude], maxColumns: 42)
        first.cells.withUnsafeBufferPointer { original in
            updated.cells.withUnsafeBufferPointer { rebuilt in
                #expect(original.baseAddress != rebuilt.baseAddress)
            }
        }
        #expect(first.cells.reduce(0) { $0 + max(0, $1.tokens) } == 10)
        #expect(updated.cells.reduce(0) { $0 + max(0, $1.tokens) } == 30)
        store.settings.disabledTools = ["codex"]
        let filtered = store.heatmapCells(range: range, tools: [.codex, .claude], maxColumns: 42)
        updated.cells.withUnsafeBufferPointer { previous in
            filtered.cells.withUnsafeBufferPointer { rebuilt in
                #expect(previous.baseAddress != rebuilt.baseAddress)
            }
        }
        #expect(filtered.cells.reduce(0) { $0 + max(0, $1.tokens) } == 20)
        #expect(updated.cells.reduce(0) { $0 + max(0, $1.tokens) } == 30)
        #expect(filtered.rows == first.rows)
        #expect(filtered.columns == first.columns)
        store.settings.disabledTools = []
        let restored = store.heatmapCells(range: range, tools: [.codex, .claude], maxColumns: 42)
        #expect(restored.cells.reduce(0) { $0 + max(0, $1.tokens) } == 30)
    }
}
