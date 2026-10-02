import Foundation
import Testing
@testable import TokenGraphCore

struct CacheRobustnessTests {
    private final class Flag: @unchecked Sendable {
        var forced = false
    }

    @Test @MainActor func modoInjetadoNaoEscreveNemLeCacheReal() async {
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        #expect(!store.persistsUserData)

        let cache = AppPaths.cacheFile
        // O cache de skills mora fora do AppPaths; o guarda agora cobre os dois.
        let skills = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".tokengraph/skill-usage-cache.json")
        let before = try? FileManager.default.attributesOfItem(atPath: cache.path)[.modificationDate] as? Date
        let skillsBefore = try? FileManager.default.attributesOfItem(atPath: skills.path)[.modificationDate] as? Date
        store.refreshIO.stamps = { _ in .empty }
        store.refreshIO.size = { 0 }
        store.refreshIO.load = { tool, _, _, _, _ in
            UsageLoadResult(events: [], status: ToolStatus(tool: tool, available: false, eventCount: 0))
        }
        await store.refreshFromDisk(force: true)
        let after = try? FileManager.default.attributesOfItem(atPath: cache.path)[.modificationDate] as? Date
        let skillsAfter = try? FileManager.default.attributesOfItem(atPath: skills.path)[.modificationDate] as? Date
        #expect(before == after, "Teste escreveu no cache real do usuario")
        #expect(skillsBefore == skillsAfter, "Teste escreveu no cache de skills do usuario")
    }

    @Test @MainActor func cacheComStatusRepetidoEhSanitizadoERelido() async {
        let repeated = Array(
            repeating: ToolStatus(tool: .omp, available: true, eventCount: 0),
            count: ToolID.allCases.count
        )
        let snapshot = UsageSnapshot(savedAt: Date(), stamps: [:], events: [], statuses: repeated)
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        let flag = Flag()
        store.refreshIO.loadCache = { snapshot }
        store.refreshIO.stamps = { _ in .empty }
        store.refreshIO.size = { 0 }
        store.refreshIO.save = { _ in }
        store.refreshIO.load = { tool, _, _, force, _ in
            if force { flag.forced = true }
            return UsageLoadResult(events: [], status: ToolStatus(tool: tool, available: false, eventCount: 0))
        }
        await store.bootstrap()
        let tools = store.statuses.map(\.tool)
        #expect(tools.count == Set(tools).count, "Status repetido chegou ate a interface")
        #expect(flag.forced, "Cache corrompido precisa de releitura completa")
    }

    @Test func listaDeStatusMantemUmPorFerramenta() {
        let list = [
            ToolStatus(tool: .omp, available: true, eventCount: 1),
            ToolStatus(tool: .claude, available: true, eventCount: 2),
            ToolStatus(tool: .omp, available: false, eventCount: 9)
        ]
        let unique = list.uniqueByTool()
        #expect(unique.map(\.tool) == [.omp, .claude])
        #expect(unique.first?.eventCount == 1)
    }

    @Test func heatmapDiarioConservaDoisBucketsNoMesmoDiaCivil() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York") ?? .gmt
        let base = calendar.startOfDay(for: Date(timeIntervalSince1970: 1_780_000_000))
        let end = calendar.date(byAdding: .day, value: 180, to: base) ?? base
        // Dois buckets no mesmo dia civil, no meio do periodo (sem borda parcial).
        let middle = calendar.date(byAdding: .day, value: 90, to: base) ?? base
        let noon = calendar.date(byAdding: .hour, value: 12, to: middle) ?? middle
        let events = [noon, noon.addingTimeInterval(3600)].map {
            TokenEvent(date: $0, tool: .claude, input: 10, output: 5, total: 15)
        }
        let result = Aggregation.heatmapCells(
            events: events, range: base...end, tools: [.claude], calendar: calendar, maxColumns: 12
        )
        // Celulas de preenchimento (fora do periodo) vem com -1 e nao contam.
        let total = result.cells.reduce(0) { $0 + max(0, $1.tokens) }
        #expect(total == 30)
        #expect(result.cells.filter { $0.tokens > 0 }.count == 1)
    }

    @Test func withSnapshotReportaFalhaOriginalEFallback() {
        let missing = FileManager.default.temporaryDirectory
            .appendingPathComponent("tokengraph-inexistente-\(UUID().uuidString)/x.db")
        do {
            _ = try SQLite.withSnapshot(of: missing) { _ in
                throw LoaderError.message("fonte corrompida")
            }
            Issue.record("withSnapshot deveria falhar")
        } catch {
            let message = error.localizedDescription
            #expect(message.contains("fonte corrompida"))
            #expect(message.contains("snapshot"))
        }
    }
}
