import Foundation
import SQLite3
import Testing

@testable import TokenGraphCore

extension ArchiveMigrationTests {
    @Test func legadoImportadoAntesDoLeitorAtualNaoDuplicaSessao() throws {
        try fixture { root, archive, backup in
            let name = "rollout-2026-10-05T00-00-00-11111111-1111-1111-1111-111111111111.jsonl"
            var old = snapshot([event()], saved: 10)
            old.version = 7
            old.fileRanges = ["/antigo/\(name)": 0..<1]
            let file = root.appendingPathComponent("legacy.json")
            try JSONEncoder().encode(old).write(to: file)
            _ = try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [file])
            var current = event("atual")
            current.model = "modelo-atual"
            current.metadata = UsageMetadata()
            current.metadata?.sourcePath = "/novo/\(name)"
            try UsageArchive.save(snapshot([current], saved: 20), at: archive)
            #expect(try UsageArchive.events(at: archive) == [current])
            #expect(
                try SQLite.query(
                    archive,
                    sql:
                        "SELECT COUNT(*) AS n FROM usage_events WHERE superseded_by LIKE 'legacy-covered-rollout:%'"
                ).first?["n"] == "1")
        }
    }

    @Test func dataFuturaDoCacheNaoSubstituiDescritorAtual() throws {
        try fixture { root, archive, backup in
            try UsageArchive.save(snapshot([event("atual")], saved: 20), at: archive)
            let file = root.appendingPathComponent("legacy.json")
            try JSONEncoder().encode(snapshot([event("legado")], saved: 30)).write(to: file)
            #expect(
                try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [file])?.events
                    .first?.sourceEventID == "atual")
            try UsageArchive.save(snapshot([event("atualizado")], saved: 25), at: archive)
            #expect(try UsageArchive.load(at: archive)?.events.first?.sourceEventID == "atualizado")
        }
    }

    @Test func identidadeLegadaDivergenteConservaRegistroEBytesOriginais() throws {
        try fixture { root, archive, backup in
            try UsageArchive.save(snapshot([event("igual", total: 20)], saved: 20), at: archive)
            let file = root.appendingPathComponent("legacy.json")
            let data = try JSONEncoder().encode(snapshot([event("igual", total: 10)], saved: 10))
            try data.write(to: file)
            _ = try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [file])
            #expect(try UsageArchive.events(at: archive).map(\.total) == [20])
            #expect(
                try SQLite.query(
                    archive,
                    sql:
                        "SELECT json_extract(CAST(event AS TEXT),'$.total') AS total FROM usage_legacy_conflicts"
                ).first?["total"] == "10")
            #expect(
                try SQLite.query(archive, sql: "SELECT hex(content) AS bytes FROM usage_legacy_snapshots")
                    .first?["bytes"] == data.map { String(format: "%02X", $0) }.joined())
            #expect(try UsageArchive.legacyWarnings(at: archive).count == 1)
        }
    }

    @Test func inicializacaoInterrompidaEmArquivoVazioRecuperaBackup() throws {
        try fixture { _, archive, backup in
            try Data().write(to: archive)
            try UsageArchive.save(snapshot([event("backup")], saved: 20), at: backup)
            #expect(
                try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [])?.events.first?
                    .sourceEventID == "backup")
        }
    }

    @Test func advertenciaContinuaQuandoNovoCacheNaoContemLinhasAntigas() throws {
        try fixture { root, archive, backup in
            let name = "rollout-2026-10-05T00-00-00-11111111-1111-1111-1111-111111111111.jsonl"
            var current = event("atual", total: 20)
            current.metadata = UsageMetadata()
            current.metadata?.sourcePath = "/novo/\(name)"
            try UsageArchive.save(snapshot([current], saved: 20), at: archive)
            var old = snapshot([event()], saved: 10)
            old.version = 7
            old.fileRanges = ["/antigo/\(name)": 0..<1]
            let file = root.appendingPathComponent("legacy.json")
            try JSONEncoder().encode(old).write(to: file)
            _ = try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [file])
            let warnings = try UsageArchive.legacyWarnings(at: archive)
            #expect(warnings.count == 1)
            old.events = []
            old.fileRanges = [:]
            try JSONEncoder().encode(old).write(to: file)
            _ = try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [file])
            #expect(try UsageArchive.legacyWarnings(at: archive) == warnings)
            #expect(
                try SQLite.query(archive, sql: "SELECT COUNT(*) AS n FROM usage_legacy_snapshots").first?["n"]
                    == "2")
        }
    }

    @Test func recuperacaoPendenteNaoDescartaWalNovo() throws {
        try fixture { _, archive, backup in
            try Data("historico corrompido".utf8).write(to: archive)
            try UsageArchive.save(snapshot([event("backup")], saved: 10), at: backup)
            #expect(throws: LoaderError.self) {
                try UsageArchive.recover(
                    from: backup, to: archive,
                    afterRemovingAuxiliary: {
                        throw LoaderError.message("interrompido")
                    })
            }
            let wal = URL(fileURLWithPath: archive.path + "-wal")
            let newFrames = Data("frames novos nao confirmados".utf8)
            try newFrames.write(to: wal)
            #expect(throws: UsageArchive.Failure.self) { try UsageArchive.resumeRecovery(at: archive) }
            #expect(try Data(contentsOf: wal) == newFrames)
            #expect(UsageArchive.recoveryPending(at: archive))
        }
    }

    @Test func recuperacaoPendenteReconhecePublicacaoJaConcluida() throws {
        try fixture { root, archive, backup in
            try Data("historico corrompido".utf8).write(to: archive)
            let saved = snapshot([event("backup")], saved: 10)
            try UsageArchive.save(saved, at: backup)
            #expect(throws: LoaderError.self) {
                try UsageArchive.recover(
                    from: backup, to: archive,
                    afterRemovingAuxiliary: {
                        throw LoaderError.message("interrompido")
                    })
            }
            let stage = try #require(
                try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
                    .first {
                        $0.lastPathComponent.hasPrefix("usage.sqlite3.recovery-")
                            && $0.pathExtension == "sqlite3"
                    })
            try Data(contentsOf: stage).write(to: archive, options: .atomic)
            #expect(try UsageArchive.resumeRecovery(at: archive))
            #expect(try UsageArchive.load(at: archive)?.events == saved.events)
        }
    }

}
