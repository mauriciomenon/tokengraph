import Foundation
import SQLite3
import Testing
@testable import TokenGraphCore

/// Os gatilhos de rastreio de mudancas embutem a lista de colunas exibidas. Banco criado com outra
/// lista nao pode deixar as telas cegas para a coluna nova.
struct ChangeTrackingTriggerTests {
    private let fixture = ArchiveMigrationTests()

    private func triggerSQL(_ url: URL) throws -> String? {
        try UsageArchive.withDatabase(url, writing: false) { database, _ in
            let statement = try UsageArchive.prepare(
                database, "SELECT sql FROM sqlite_master WHERE name='usage_events_track_update'")
            defer { sqlite3_finalize(statement) }
            return sqlite3_step(statement) == SQLITE_ROW ? UsageArchive.text(statement, 0) : nil
        }
    }

    @Test func gatilhoComListaAntigaDeColunasERecriado() throws {
        try fixture.fixture { _, archive, _ in
            let event = TokenEvent(date: Date(timeIntervalSince1970: 1_700_000_000), tool: .codex, model: "m",
                                   input: 1, output: 0, total: 1, sourceEventID: "a")
            try UsageArchive.save(fixture.snapshot([event], saved: 10), at: archive)
            let current = try #require(try triggerSQL(archive))
            #expect(current.contains("AFTER UPDATE OF \(UsageArchive.displayedColumns.joined(separator: ","))"))

            // Banco de uma versao com menos colunas exibidas.
            try fixture.sql(archive, """
                DROP TRIGGER usage_events_track_update;
                CREATE TRIGGER usage_events_track_update AFTER UPDATE OF model ON usage_events
                BEGIN UPDATE usage_events SET change_seq=change_seq WHERE rowid=NEW.rowid; END;
                """)
            #expect(try triggerSQL(archive)?.contains("AFTER UPDATE OF model ON") == true)
            try UsageArchive.save(fixture.snapshot([event], saved: 20), at: archive)
            let rebuilt = try #require(try triggerSQL(archive))
            #expect(rebuilt.contains("AFTER UPDATE OF \(UsageArchive.displayedColumns.joined(separator: ","))"))
        }
    }
}
