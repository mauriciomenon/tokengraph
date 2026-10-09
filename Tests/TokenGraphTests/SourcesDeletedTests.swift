import Foundation
import Testing
@testable import TokenGraphCore

/// O usuario vai apagar as fontes originais: recarregar sem os arquivos nao
/// pode tirar nada do banco nem das telas.
struct SourcesDeletedTests {
    @Test func fontesApagadasNaoTiramEventosDoBancoNemDasTelas() throws {
        let fixture = ArchiveMigrationTests()
        try fixture.fixture { _, archive, _ in
            let events = (0..<5).map { index in
                TokenEvent(
                    date: Date(timeIntervalSince1970: 1_700_000_000 + Double(index) * 60), tool: .codex,
                    model: "modelo", input: 10, output: 1, total: 11, sourceEventID: "c\(index)")
            }
            try UsageArchive.save(fixture.snapshot(events, saved: 10), at: archive)
            let cache = try #require(try UsageArchive.load(at: archive))

            // Fontes apagadas: o carregador nao encontra nada (sem erro).
            var io = UsageRefreshIO()
            io.size = { 0 }
            io.save = { try UsageArchive.save($0, at: archive) }
            io.load = { tool, _, _, _, _ in
                UsageLoadResult(events: [], status: ToolStatus(tool: tool, available: false, eventCount: 0))
            }
            let outcome = UsageRefresh.run(
                previous: cache, stamps: [:], force: true, refreshRemote: false,
                now: Date(timeIntervalSince1970: 20), io: io)
            #expect(outcome.persisted)

            // Banco: as 5 linhas continuam, ativas para contagem (superseded_by nulo).
            let stored = try UsageArchive.events(at: archive)
            #expect(stored.count == 5)
            #expect(stored.reduce(0) { $0 + $1.total } == 55)
            // Telas: o historico exibido e o mesmo.
            let display = try UsageArchive.events(at: archive, metadata: .display)
            #expect(display.map(\.sourceEventID) == events.map(\.sourceEventID))
        }
    }
}
