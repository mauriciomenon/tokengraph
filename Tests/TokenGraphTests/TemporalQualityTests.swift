import Foundation
import Testing
@testable import TokenGraphCore

struct TemporalQualityTests {
    private let date = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func historicoSemProvaMantemAvisoMesmoSemLeitorRecente() throws {
        let event = TokenEvent(date: date, tool: .devin, input: 7, output: 0, total: 7)
        let status = try #require(UsageStore.makeStatuses(from: [event]).first { $0.tool == .devin })
        #expect(status.warning == nil)
        #expect(status.eventCount == 1)
        #expect(status.total == 7)
        let cached = try #require(UsageStore.makeDisplayStatuses(from: [event], source: [])
            .first { $0.tool == .devin })
        #expect(cached.warning?.contains("horario individual") == true)
        let source = ToolStatus(tool: .devin, available: true, eventCount: 0,
                                warning: "Falha de leitura", detail: "Fonte indisponivel")
        let display = try #require(UsageStore.makeDisplayStatuses(from: [event], source: [source])
            .first { $0.tool == .devin })
        #expect(display.warning?.contains("horario individual") == true)
        #expect(display.warning?.contains("Falha de leitura") == true)
        #expect(display.detail == source.detail)
    }

    @Test func precisaoDaFonteNaoConfundeAgregadoComChamada() throws {
        for precision in [nil, "storage", "session", "day", "container", "segment", "prompt", "future", "event"] {
            let event = measured(precision: precision)
            let status = try #require(UsageStore.makeDisplayStatuses(from: [event], source: [])
                .first { $0.tool == .devin })
            #expect((status.warning != nil) == (precision != "event"))
            #expect(status.total == 7)
        }
        let empty = UsageStore.makeDisplayStatuses(from: [], source: [])
        #expect(empty.allSatisfy { $0.warning == nil })
    }

    @Test @MainActor func avisoSeguePeriodoFerramentasModelosUndoEEventos() {
        let store = UsageStore(settings: AppSettings(), installedTools: [.devin, .codex, .opencodex])
        let range = date.addingTimeInterval(-60)...date
        store.events = [measured(precision: "storage"), measured(precision: "event")]
        #expect(store.temporalWarning(range: range, tools: [.devin])?.contains("1 registro") == true)
        #expect(store.temporalCoverageCache.count == 1)
        #expect(store.temporalWarning(range: range, tools: [.devin]) != nil)
        #expect(store.temporalCoverageCache.count == 1)
        #expect(store.temporalWarning(range: range, tools: [.codex]) == nil)
        #expect(store.temporalWarning(range: date.addingTimeInterval(1)...date.addingTimeInterval(60),
                                      tools: [.devin]) == nil)
        store.setToolEnabled(.devin, enabled: false)
        #expect(store.temporalWarning(range: range, tools: [.devin]) == nil)
        store.undo()
        #expect(store.temporalWarning(range: range, tools: [.devin]) != nil)
        store.setModelEnabled("synthetic", enabled: false)
        #expect(store.temporalWarning(range: range, tools: [.devin], modelsOnly: true) == nil)
        #expect(store.temporalWarning(range: range, tools: [.devin]) != nil)
        store.undo()
        #expect(store.temporalWarning(range: range, tools: [.devin], modelsOnly: true) != nil)
        var gateway = measured(precision: nil)
        gateway.tool = .opencodex
        store.events = [gateway]
        #expect(store.temporalWarning(range: range, tools: [.opencodex]) == nil)
        store.setToolEnabled(.opencodex, enabled: true)
        #expect(store.temporalWarning(range: range, tools: [.opencodex]) != nil)
        store.events = [measured(precision: "event")]
        #expect(store.temporalWarning(range: range, tools: [.devin]) == nil)
    }

    @Test(arguments: [false, true]) @MainActor
    func cacheComStatusAntigoNaoMarcaFalhaNemPerdeAviso(historyFails: Bool) async throws {
        let fixtures = RefreshTests()
        var cached = fixtures.snapshot()
        cached.events = [measured(precision: "storage")]
        cached.fileRanges = [:]
        cached.statuses = [ToolStatus(tool: .devin, available: true, eventCount: 1, total: 7)]
        let previous = cached
        var storage = fixtures.refreshIO()
        storage.loadCache = { previous }
        if historyFails { storage.history = { _ in throw LoaderError.message("Historico indisponivel") } }
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        store.refreshIO = storage
        await store.bootstrap()
        #expect(store.events == previous.events)
        #expect(store.statuses.first { $0.tool == .devin }?.warning?.contains("horario individual") == true)
        #expect(store.diskSnapshot?.failedTools.isEmpty == true)
        #expect(store.diskSnapshot?.statuses?.first { $0.tool == .devin }?.warning == nil)
        #expect((store.lastError != nil) == historyFails)
        await store.refreshFromDisk(force: false)
        #expect(store.statuses.first { $0.tool == .devin }?.warning?.contains("horario individual") == true)
        #expect(store.diskSnapshot?.failedTools.isEmpty == true)
    }

    @Test func espelhoReabertoConservaPrecisaoEConsumo() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let archive = root.appendingPathComponent("usage.sqlite")
        let original = [measured(precision: nil), measured(precision: "storage"), measured(precision: "event")]
        try UsageArchive.save(UsageSnapshot(savedAt: date, stamps: [:], events: original), at: archive)
        let restored = try UsageArchive.events(at: archive)
        #expect(restored == original.sorted { ($0.sourceEventID ?? "") < ($1.sourceEventID ?? "") })
        let status = try #require(UsageStore.makeDisplayStatuses(from: restored, source: [])
            .first { $0.tool == .devin })
        #expect(status.warning?.contains("2 registro") == true)
        #expect(status.total == 21)
    }

    @Test func qualidadeTemporalNaoImpedeImportacaoDeNovoConsumo() {
        let event = measured(precision: "session")
        var storage = RefreshTests().refreshIO()
        storage.load = { tool, _, _, _, _ in
            UsageLoadResult(events: tool == .devin ? [event] : [],
                            status: ToolStatus(tool: tool, available: tool == .devin,
                                               eventCount: tool == .devin ? 1 : 0))
        }
        let result = UsageRefresh.run(previous: nil, stamps: [:], force: true,
                                      refreshRemote: false, now: date, io: storage)
        #expect(result.snapshot.events == [event])
        #expect(result.snapshot.failedTools.isEmpty)
        #expect(result.snapshot.statuses?.first { $0.tool == .devin }?.warning == nil)
        #expect(UsageStore.makeDisplayStatuses(from: result.snapshot.events, source: result.snapshot.statuses ?? [])
            .first { $0.tool == .devin }?.warning != nil)
    }

    private func measured(precision: String?) -> TokenEvent {
        var event = TokenEvent(date: date, tool: .devin, model: "synthetic", input: 7, output: 0, total: 7)
        event.sourceEventID = precision
        if let precision {
            var metadata = UsageMetadata()
            metadata.timePrecision = precision
            event.metadata = metadata
        }
        return event
    }
}
