import Foundation
import SQLite3
import Testing

@testable import TokenGraphCore

extension ArchiveMigrationTests {
    @Test func ferramentaFuturaNaoProvocaRestauracaoDestrutiva() throws {
        try fixture { _, archive, backup in
            try UsageArchive.save(snapshot([event("futuro")], saved: 20), at: archive)
            try UsageArchive.save(snapshot([event("backup")], saved: 10), at: backup)
            try sql(archive, "UPDATE usage_events SET tool='ferramenta-futura'")
            let original = try Data(contentsOf: archive)
            #expect(throws: UsageArchive.Failure.self) {
                try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [])
            }
            #expect(try Data(contentsOf: archive) == original)
        }
    }

    @Test func legadoSemFonteAtualNaoProvaCoberturaContraSiMesmo() throws {
        try fixture { root, archive, backup in
            let name = "rollout-2026-10-05T00-00-00-11111111-1111-1111-1111-111111111111.jsonl"
            var old = snapshot([event()], saved: 10)
            old.version = 7
            old.fileRanges = ["/legado/\(name)": 0..<1]
            let file = root.appendingPathComponent("legacy.json")
            try JSONEncoder().encode(old).write(to: file)
            _ = try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [file])
            let newerStamp = Date().addingTimeInterval(10)
            try FileManager.default.setAttributes([.modificationDate: newerStamp], ofItemAtPath: file.path)
            _ = try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [file])
            #expect(try UsageArchive.events(at: archive).reduce(0) { $0 + $1.total } == 10)
            #expect(try UsageArchive.events(at: archive, excludingLegacy: true).isEmpty)
        }
    }

    @Test func schemaAnteriorContinuaLegivelEAtualizaSemPerderHistorico() throws {
        try fixture { _, archive, backup in
            try UsageArchive.save(snapshot([event("anterior")], saved: 10), at: archive)
            try sql(
                archive,
                """
                DROP INDEX usage_legacy_scope;
                DROP INDEX usage_live_legacy_fingerprint;
                ALTER TABLE usage_events DROP COLUMN legacy_import;
                ALTER TABLE usage_events DROP COLUMN legacy_scope;
                ALTER TABLE import_state DROP COLUMN legacy_source;
                ALTER TABLE usage_legacy_imports DROP COLUMN warning;
                ALTER TABLE usage_legacy_imports DROP COLUMN snapshot;
                PRAGMA user_version=1;
                """)
            #expect(try UsageArchive.load(at: archive)?.events.first?.sourceEventID == "anterior")
            try UsageArchive.backup(from: archive, to: backup)
            #expect(try UsageArchive.load(at: backup)?.events.first?.sourceEventID == "anterior")
            try UsageArchive.save(snapshot([event("novo")], saved: 20), at: archive)
            #expect(try SQLite.query(archive, sql: "PRAGMA user_version").first?["user_version"] == "2")
            #expect(
                Set(try UsageArchive.events(at: archive).compactMap(\.sourceEventID)) == ["anterior", "novo"])
            let columns = try SQLite.query(archive, sql: "PRAGMA table_info(usage_legacy_imports)")
            #expect(Set(columns.compactMap { $0["name"] }).isSuperset(of: ["warning", "snapshot"]))
        }
    }

    @Test func statusOuDescritorFuturoNaoRestauraBackupAntigo() throws {
        for change in [
            "json_set(CAST(snapshot AS TEXT),'$.version',99)",
            """
            json_set(CAST(snapshot AS \
            TEXT),'$.statuses',json('[{\"tool\":\"ferramenta-futura\",\"available\":true,\"eventCount\":1}]'))
            """
        ] {
            try fixture { _, archive, backup in
                try UsageArchive.save(snapshot([event("atual")], saved: 20), at: archive)
                try UsageArchive.save(snapshot([event("backup")], saved: 10), at: backup)
                try sql(archive, "UPDATE import_state SET snapshot=\(change)")
                let original = try Data(contentsOf: archive)
                #expect(throws: (any Error).self) {
                    try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [])
                }
                #expect(try Data(contentsOf: archive) == original)
            }
        }
    }

    @Test func recuperacaoInterrompidaRetomaAntesDaLeituraOuGravacao() throws {
        try fixture { _, archive, backup in
            let original = Data("historico corrompido".utf8)
            try original.write(to: archive)
            try Data("WAL antigo".utf8).write(to: URL(fileURLWithPath: archive.path + "-wal"))
            let saved = snapshot([event("primeiro"), event("segundo")], saved: 20)
            try UsageArchive.save(saved, at: backup)
            #expect(throws: LoaderError.self) {
                try UsageArchive.recover(
                    from: backup, to: archive,
                    afterRemovingAuxiliary: {
                        throw LoaderError.message("interrupcao apos remover auxiliares")
                    })
            }
            #expect(UsageArchive.recoveryPending(at: archive))
            #expect(try Data(contentsOf: archive) == original)
            #expect(throws: UsageArchive.Failure.self) { try UsageArchive.load(at: archive) }
            #expect(throws: UsageArchive.Failure.self) { try UsageArchive.save(saved, at: archive) }
            #expect(try UsageArchive.resumeRecovery(at: archive))
            #expect(try UsageArchive.load(at: archive)?.events == saved.events)
            #expect(!UsageArchive.recoveryPending(at: archive))
        }
    }

    @Test func recuperacaoPendenteNaoSobrescreveArquivoAlterado() throws {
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
            try FileManager.default.removeItem(at: archive)
            try FileManager.default.copyItem(at: backup, to: archive)
            try sql(archive, "PRAGMA user_version=99")
            let future = try Data(contentsOf: archive)
            #expect(throws: UsageArchive.Failure.self) { try UsageArchive.resumeRecovery(at: archive) }
            #expect(try Data(contentsOf: archive) == future)
            #expect(UsageArchive.recoveryPending(at: archive))
        }
    }

    @Test func recuperacaoPendenteRecusaEstagioAlterado() throws {
        try fixture { root, archive, backup in
            try Data("historico corrompido".utf8).write(to: archive)
            try UsageArchive.save(snapshot([event("backup")], saved: 10), at: backup)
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
            try sql(stage, "UPDATE usage_events SET total_tokens=20")
            #expect(throws: UsageArchive.Failure.self) { try UsageArchive.resumeRecovery(at: archive) }
            #expect(try Data(contentsOf: archive) == Data("historico corrompido".utf8))
            #expect(UsageArchive.recoveryPending(at: archive))
        }
    }

}
