import Foundation
import SQLite3
import Testing

@testable import TokenGraphCore

extension ArchiveMigrationTests {
    @Test func arquivoCorrompidoRecuperaBackupEPreservaBytesOriginais() throws {
        try fixture { root, archive, backup in
            try UsageArchive.save(snapshot([event("backup")], saved: 1), at: backup)
            let corrupt = Data("historico corrompido".utf8)
            try corrupt.write(to: archive)
            #expect(
                try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [])?.events.count
                    == 1)
            let preserved = try FileManager.default.contentsOfDirectory(
                at: root, includingPropertiesForKeys: nil
            )
            .filter { $0.lastPathComponent.hasPrefix("usage.sqlite3.corrupt-") }
            #expect(preserved.count == 1)
            #expect(try Data(contentsOf: #require(preserved.first)) == corrupt)
        }
    }

    @Test func backupInvalidoNaoSubstituiArquivoCorrompido() throws {
        try fixture { _, archive, backup in
            let corrupt = Data("historico original corrompido".utf8)
            try corrupt.write(to: archive)
            try Data("backup invalido".utf8).write(to: backup)
            #expect(throws: (any Error).self) {
                try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [])
            }
            #expect(try Data(contentsOf: archive) == corrupt)
        }
    }

    @Test func versaoFuturaNaoEInterpretadaComoCorrupcao() throws {
        try fixture { _, archive, backup in
            try UsageArchive.save(snapshot([event("futuro")], saved: 2), at: archive)
            try UsageArchive.save(snapshot([event("backup")], saved: 1), at: backup)
            try sql(archive, "PRAGMA user_version=99")
            let original = try Data(contentsOf: archive)
            #expect(throws: UsageArchive.Failure.self) {
                try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [])
            }
            #expect(try Data(contentsOf: archive) == original)
        }
    }

    @Test func backupCorrompidoEPreservadoEArquivoValidoNaoERevertido() throws {
        try fixture { root, archive, backup in
            try UsageArchive.save(snapshot([event("ativo")], saved: 2), at: archive)
            let invalid = Data("backup estranho".utf8)
            try invalid.write(to: backup)
            try UsageArchive.backup(from: archive, to: backup)
            #expect(try UsageArchive.events(at: backup).first?.sourceEventID == "ativo")
            let preserved = try #require(
                try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
                    .first { $0.lastPathComponent.hasPrefix("backup.sqlite3.corrupt-") })
            #expect(try Data(contentsOf: preserved) == invalid)
            try FileManager.default.removeItem(at: backup)
            try UsageArchive.save(snapshot([event("antigo")], saved: 1), at: backup)
            #expect(throws: UsageArchive.Failure.self) { try UsageArchive.recover(from: backup, to: archive) }
            #expect(try UsageArchive.events(at: archive).first?.sourceEventID == "ativo")
        }
    }

    @Test func restauracaoNaoSubstituiArquivoComSessaoAberta() throws {
        try fixture { _, archive, backup in
            try UsageArchive.save(snapshot([event("backup")], saved: 1), at: backup)
            let original = Data("original corrompido".utf8)
            try original.write(to: archive)
            let descriptor = open(archive.path + ".lock", O_CREAT | O_RDWR, mode_t(0o600))
            #expect(descriptor >= 0)
            defer {
                flock(descriptor, LOCK_UN)
                close(descriptor)
            }
            #expect(flock(descriptor, LOCK_SH) == 0)
            #expect(throws: UsageArchive.Failure.self) { try UsageArchive.recover(from: backup, to: archive) }
            #expect(try Data(contentsOf: archive) == original)
        }
    }

    @Test func gravacaoNormalPermiteLeitorWALDuranteTransacao() throws {
        try fixture { _, archive, _ in
            let old = snapshot([event("antigo")], saved: 1)
            try UsageArchive.save(old, at: archive)
            try UsageArchive.save(
                snapshot([event("novo")], saved: 2), at: archive,
                beforeCommit: {
                    let loaded = try UsageArchive.load(at: archive)
                    #expect(loaded?.events == old.events)
                })
        }
    }

    @Test func provedorConhecidoNaoViraNuloECacheAntigoPreencheAusente() throws {
        try fixture { _, archive, _ in
            var rich = event("a")
            rich.provider = "provedor"
            try UsageArchive.save(snapshot([rich, event("b")], saved: 20), at: archive)
            try UsageArchive.save(snapshot([event("a"), event("b")], saved: 21), at: archive)
            #expect(
                try UsageArchive.events(at: archive).first { $0.sourceEventID == "a" }?.provider == "provedor"
            )
            rich.sourceEventID = "b"
            try UsageArchive.save(snapshot([rich], saved: 10), at: archive)
            #expect(
                try UsageArchive.events(at: archive).first { $0.sourceEventID == "b" }?.provider == "provedor"
            )
        }
    }

}
