import Foundation
import Testing
@testable import TokenGraphCore

/// A precisao temporal fica nos metadados (SQLite) e nao gera aviso na interface.
struct TemporalQualityTests {
    private let date = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func statusDeExibicaoConservaAvisoDaFonteSemAvisoTemporal() throws {
        let event = measured(precision: "storage")
        let semFonte = try #require(UsageStore.makeDisplayStatuses(from: [event], source: [])
            .first { $0.tool == .devin })
        #expect(semFonte.warning == nil)
        #expect(semFonte.eventCount == 1)
        #expect(semFonte.total == 7)

        let source = ToolStatus(tool: .devin, available: true, eventCount: 0,
                                warning: "Falha de leitura", detail: "Fonte indisponivel")
        let display = try #require(UsageStore.makeDisplayStatuses(from: [event], source: [source])
            .first { $0.tool == .devin })
        #expect(display.warning == "Falha de leitura")
        #expect(display.detail == "Fonte indisponivel")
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
        #expect(restored.map(\.metadata?.timePrecision).sorted { ($0 ?? "") < ($1 ?? "") } == [nil, "event", "storage"])
    }

    @Test func precisaoAgregadaNaoImpedeImportacao() {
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
