import Foundation
import SQLite3
import Testing

@testable import TokenGraphCore

extension ArchiveMigrationTests {
    @Test func cacheV7ModeloAntigoEAliasRolloutProvadoUsamIdentidadeAtual() throws {
        try fixture { root, archive, backup in
            let name = "rollout-2026-10-05T00-00-00-11111111-1111-1111-1111-111111111111.jsonl"
            var current = event("atual")
            current.metadata = UsageMetadata()
            current.metadata?.sourcePath = "/novo/\(name)"
            try UsageArchive.save(snapshot([current], saved: 20), at: archive)
            var old = current
            old.sourceEventID = nil
            old.model = "modelo-antigo"
            old.metadata = nil
            var legacy = snapshot([old], saved: 10)
            legacy.version = 7
            legacy.fileRanges = ["/antigo/\(name)": 0..<1]
            let file = root.appendingPathComponent("legacy.json")
            try JSONEncoder().encode(legacy).write(to: file)
            _ = try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [file])
            #expect(try UsageArchive.events(at: archive) == [current])
            #expect(
                try SQLite.query(
                    archive, sql: "SELECT model FROM usage_events WHERE legacy_import IS NOT NULL"
                ).first?["model"] == "modelo-antigo")
        }
    }

    @Test func modeloAntigoNaoColapsaSegundaChamadaAnonimaLegitima() throws {
        try fixture { root, archive, backup in
            var current = event("atual")
            current.metadata = UsageMetadata()
            current.metadata?.sourcePath = "/mesmo/rollout.jsonl"
            try UsageArchive.save(snapshot([current], saved: 20), at: archive)
            var old = current
            old.sourceEventID = nil
            old.model = "modelo-antigo"
            old.metadata = nil
            var legacy = snapshot([old, old], saved: 10)
            legacy.version = 7
            legacy.fileRanges = ["/mesmo/rollout.jsonl": 0..<2]
            let file = root.appendingPathComponent("legacy.plist")
            try UsageCache.save(legacy, destinations: [file])
            _ = try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [file])
            let events = try UsageArchive.events(at: archive)
            #expect(events.count == 2)
            #expect(events.reduce(0) { $0 + $1.total } == 20)
        }
    }

    @Test func nomesGenericosDeArquivosDiferentesNaoSaoAliases() throws {
        try fixture { root, archive, backup in
            var current = event("atual")
            current.metadata = UsageMetadata()
            current.metadata?.sourcePath = "/novo/log.jsonl"
            try UsageArchive.save(snapshot([current], saved: 20), at: archive)
            var old = current
            old.sourceEventID = nil
            old.model = "modelo-antigo"
            old.metadata = nil
            var legacy = snapshot([old], saved: 10)
            legacy.version = 7
            legacy.fileRanges = ["/antigo/log.jsonl": 0..<1]
            let file = root.appendingPathComponent("legacy.plist")
            try UsageCache.save(legacy, destinations: [file])
            _ = try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [file])
            #expect(try UsageArchive.events(at: archive).count == 2)
        }
    }

    @Test func cacheV7SemSQLiteAnteriorImportaSemExigirModeloCanonico() throws {
        try fixture { root, archive, backup in
            var old = snapshot([event()], saved: 1)
            old.version = 7
            old.fileRanges = ["/source/rollout.jsonl": 0..<1]
            let file = root.appendingPathComponent("legacy.json")
            try JSONEncoder().encode(old).write(to: file)
            #expect(
                try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [file])?.events
                    .count == 1)
        }
    }

    @Test func corrupcaoPreservaTambemSidecars() throws {
        try fixture { _, archive, backup in
            try UsageArchive.save(snapshot([event("backup")], saved: 1), at: backup)
            let original = Data("original corrompido".utf8)
            try original.write(to: archive)
            let wal = URL(fileURLWithPath: archive.path + "-wal")
            let walBytes = Data("wal original".utf8)
            try walBytes.write(to: wal)
            _ = try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [])
            let copies = try FileManager.default.contentsOfDirectory(
                at: archive.deletingLastPathComponent(), includingPropertiesForKeys: nil
            )
            .filter { $0.lastPathComponent.hasPrefix("usage.sqlite3-wal.corrupt-") }
            #expect(copies.count == 1)
            #expect(try Data(contentsOf: #require(copies.first)) == walBytes)
        }
    }

    @Test func vetoresIguaisPorRolloutPreservamRegistrosAntigosSemSomarDuasVezes() throws {
        try fixture { root, archive, backup in
            let name = "rollout-2026-10-05T00-00-00-11111111-1111-1111-1111-111111111111.jsonl"
            var current = event("atual")
            current.metadata = UsageMetadata()
            current.metadata?.sourcePath = "/novo/\(name)"
            try UsageArchive.save(snapshot([current], saved: 20), at: archive)
            var oldA = event(total: 4)
            var oldB = event(total: 6)
            oldA.date = oldA.date.addingTimeInterval(-10)
            oldB.date = oldB.date.addingTimeInterval(-5)
            oldA.model = "modelo-antigo"
            oldB.model = "modelo-antigo"
            var legacy = snapshot([oldA, oldB], saved: 10)
            legacy.version = 7
            legacy.fileRanges = ["/antigo/\(name)": 0..<2]
            let file = root.appendingPathComponent("legacy.json")
            try JSONEncoder().encode(legacy).write(to: file)
            _ = try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [file])
            #expect(try UsageArchive.events(at: archive) == [current])
            let archived = try SQLite.query(
                archive,
                sql:
                    """
                    SELECT model,total_tokens,superseded_by FROM usage_events WHERE legacy_import \
                    IS NOT NULL ORDER BY total_tokens
                    """
            )
            #expect(archived.map { $0["total_tokens"] } == ["4", "6"])
            #expect(
                archived.allSatisfy {
                    $0["model"] == "modelo-antigo"
                        && ($0["superseded_by"]?.hasPrefix("legacy-covered-rollout:") == true)
                })
            #expect(try UsageArchive.legacyWarnings(at: archive).isEmpty)
            #expect(
                try SQLite.query(archive, sql: "SELECT length(snapshot) AS size FROM usage_legacy_imports")
                    .first?["size"] != "0")
        }
    }

    @Test func escopoSemCoberturaPreservaLinhasForaDosTotaisEAdvertenciaPersistente() throws {
        try fixture { root, archive, backup in
            let name = "rollout-2026-10-05T00-00-00-11111111-1111-1111-1111-111111111111.jsonl"
            var current = event("atual")
            current.input = 0
            current.total = 134_715
            current.metadata = UsageMetadata()
            current.metadata?.sourcePath = "/novo/\(name)"
            try UsageArchive.save(snapshot([current], saved: 20), at: archive)
            let values = [31_211, 31_211, 57_087, 57_087, 82_963, 82_963, 108_839, 108_839, 134_715, 134_715]
            let old = values.enumerated().map { index, total in
                TokenEvent(
                    date: current.date.addingTimeInterval(Double(index - 20)), tool: .codex,
                    model: "modelo-antigo", input: 0, output: 0, total: total)
            }
            var legacy = snapshot(old, saved: 10)
            legacy.version = 7
            legacy.fileRanges = ["/antigo/\(name)": 0..<old.count]
            let file = root.appendingPathComponent("legacy.json")
            try JSONEncoder().encode(legacy).write(to: file)
            _ = try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [file])
            #expect(try UsageArchive.events(at: archive) == [current])
            #expect(
                try SQLite.query(
                    archive,
                    sql:
                        "SELECT COUNT(*) AS n FROM usage_events WHERE superseded_by LIKE 'unverified-legacy-rollout:%'"
                ).first?["n"] == "10")
            let warnings = try UsageArchive.legacyWarnings(at: archive)
            #expect(warnings.count == 1)
            _ = try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [file])
            #expect(try UsageArchive.legacyWarnings(at: archive) == warnings)
        }
    }

}
