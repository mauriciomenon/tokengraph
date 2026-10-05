import Foundation
import SQLite3
import Testing

@testable import TokenGraphCore

extension ArchiveMigrationTests {
    @Test func leitorAtualCobreLegadoPrimeiroSemConsumirOutraOcorrenciaNaReleitura() throws {
        try fixture { root, archive, backup in
            var old = event()
            old.tool = .zcode
            old.metadata = UsageMetadata()
            old.metadata?.sourcePath = "/produtor/transcript.jsonl"
            let file = root.appendingPathComponent("legado.json")
            try JSONEncoder().encode(snapshot([old, old], saved: 10)).write(to: file)
            _ = try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [file])
            var current = old
            current.sourceEventID = "atual-a"
            for date in [20.0, 21.0] {
                try UsageArchive.save(snapshot([current], saved: date), at: archive)
                #expect(try UsageArchive.events(at: archive).count == 2)
            }
            current.sourceEventID = "atual-b"
            try UsageArchive.save(snapshot([current], saved: 22), at: archive)
            #expect(try UsageArchive.events(at: archive).count == 2)
            #expect(
                try SQLite.query(
                    archive,
                    sql:
                        "SELECT COUNT(*) AS n FROM usage_events WHERE superseded_by LIKE 'legacy-covered-event:%'"
                ).first?["n"] == "2")
            #expect(
                try SQLite.query(
                    archive, sql: "SELECT COUNT(*) AS n FROM usage_events WHERE legacy_import IS NOT NULL"
                ).first?["n"] == "2")
            #expect(try UsageArchive.legacyWarnings(at: archive).isEmpty)
        }
    }

    @Test func leitorAtualSemEscopoConservaLegadoPrimeiroComAdvertencia() throws {
        try fixture { root, archive, backup in
            var old = event()
            old.tool = .zcode
            let file = root.appendingPathComponent("legado.json")
            try JSONEncoder().encode(snapshot([old], saved: 10)).write(to: file)
            _ = try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [file])
            var current = old
            current.sourceEventID = "atual"
            try UsageArchive.save(snapshot([current], saved: 20), at: archive)
            #expect(try UsageArchive.events(at: archive).count == 1)
            #expect(try UsageArchive.legacyWarnings(at: archive).isEmpty == false)
            #expect(
                try SQLite.query(
                    archive, sql: "SELECT COUNT(*) AS n FROM usage_events WHERE legacy_import IS NOT NULL"
                ).first?["n"] == "1")
        }
    }
}
