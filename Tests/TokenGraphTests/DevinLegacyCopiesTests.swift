import Foundation
import Testing
@testable import TokenGraphCore

/// Cache anterior ao snapshot 16 conta o Devin por copias de no. Num historico
/// sem respostas Devin proprias (banco recriado do zero), essas linhas ficam
/// preservadas fora dos totais em vez de somar de novo.
struct DevinLegacyCopiesTests {
    @Test func copiasDeNoDoCacheAntigoFicamForaDosTotaisEmBancoNovo() throws {
        let fixture = ArchiveMigrationTests()
        try fixture.fixture { root, archive, backup in
            let copia = TokenEvent(date: Date(timeIntervalSince1970: 1_785_000_000), tool: .devin, model: "swe",
                                   input: 100, output: 5, total: 105)
            let outro = TokenEvent(date: Date(timeIntervalSince1970: 1_785_000_000), tool: .claude, model: "c",
                                   input: 10, output: 1, total: 11)
            var antigo = fixture.snapshot([copia, outro], saved: 10)
            antigo.version = 12
            // O app gravava o mesmo cache em dois lugares: os dois sao importados.
            let fonte = root.appendingPathComponent("usage-cache.plist")
            let copiaPortatil = root.appendingPathComponent("portatil-usage-cache.plist")
            try UsageCache.save(antigo, destinations: [fonte, copiaPortatil])
            _ = try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [fonte, copiaPortatil])
            let ativos = try UsageArchive.events(at: archive)
            #expect(!ativos.contains { $0.tool == .devin })
            #expect(ativos.contains { $0.tool == .claude })
            let guardadas = try SQLite.query(archive, sql: """
                SELECT superseded_by FROM usage_events WHERE tool='devin'
                """)
            #expect(guardadas.count == 1)
            #expect(guardadas.first?["superseded_by"]?.hasPrefix("unverified-legacy-overlap:") == true)
        }
    }
}
