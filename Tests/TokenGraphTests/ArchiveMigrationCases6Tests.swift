import Foundation
import SQLite3
import Testing

@testable import TokenGraphCore

extension ArchiveMigrationTests {
    @Test func backupInterrompidoPodeSerRetomadoSemPreservarCopiasValidasDiarias() throws {
        try fixture { root, archive, backup in
            try UsageArchive.save(snapshot([event("atual")], saved: 20), at: archive)
            try UsageArchive.save(snapshot([event("anterior")], saved: 10), at: backup)
            #expect(throws: LoaderError.self) {
                try UsageArchive.backup(
                    from: archive, to: backup,
                    afterRemovingAuxiliary: {
                        throw LoaderError.message("interrompido")
                    })
            }
            #expect(UsageArchive.recoveryPending(at: backup))
            #expect(try UsageArchive.resumeRecovery(at: backup))
            #expect(try UsageArchive.events(at: backup).first?.sourceEventID == "atual")
            #expect(
                try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
                    .allSatisfy { !$0.lastPathComponent.hasPrefix("backup.sqlite3.corrupt-") })
        }
    }

    @Test func backupFuturoNaoESubstituidoPorCopiaAtual() throws {
        try fixture { _, archive, backup in
            try UsageArchive.save(snapshot([event("atual")], saved: 20), at: archive)
            try UsageArchive.save(snapshot([event("futuro")], saved: 30), at: backup)
            try sql(backup, "PRAGMA user_version=99")
            let future = try Data(contentsOf: backup)
            #expect(throws: UsageArchive.Failure.self) { try UsageArchive.backup(from: archive, to: backup) }
            #expect(try Data(contentsOf: backup) == future)
            #expect(!UsageArchive.recoveryPending(at: backup))
        }
    }

    @Test func cacheModernoJaImportadoServeDeReferenciaSemRetirarLegadoContraSiMesmo() throws {
        try fixture { root, archive, backup in
            let name = "rollout-2026-10-05T00-00-00-11111111-1111-1111-1111-111111111111.jsonl"
            var current = event("atual")
            current.model = "modelo-atual"
            current.metadata = UsageMetadata()
            current.metadata?.sourcePath = "/novo/\(name)"
            var modern = snapshot([current], saved: 20)
            modern.version = 12
            let modernFile = root.appendingPathComponent("modern.json")
            try JSONEncoder().encode(modern).write(to: modernFile)
            var old = snapshot([event()], saved: 10)
            old.version = 7
            old.fileRanges = ["/antigo/\(name)": 0..<1]
            let oldFile = root.appendingPathComponent("legacy.json")
            try JSONEncoder().encode(old).write(to: oldFile)
            _ = try UsageCache.loadChecked(
                archiveURL: archive, backupURL: backup, sources: [oldFile, modernFile])
            #expect(try UsageArchive.events(at: archive) == [current])
            #expect(try UsageArchive.events(at: archive, excludingLegacy: true) == [current])
            #expect(
                try SQLite.query(
                    archive, sql: "SELECT COUNT(*) AS n FROM usage_events WHERE legacy_import IS NOT NULL"
                ).first?["n"] == "2")
        }
    }

    @Test func hashIncrementalMantemResultadoComMultiplosBlocosEArquivoVazio() throws {
        try fixture { root, _, _ in
            let file = root.appendingPathComponent("hash.bin")
            for size in [0, 1_048_607] {
                var data = Data(repeating: 0x7F, count: size)
                if !data.isEmpty {
                    data[0] = 1
                    data[data.count - 1] = 2
                }
                try data.write(to: file)
                let handle = try FileHandle(forReadingFrom: file)
                defer {
                    do { try handle.close() } catch { Issue.record(error) }
                }
                #expect(try UsageArchive.recoveryDigest(handle: handle) == UsageArchive.recoveryDigest(data))
            }
        }
    }

    @Test func validacaoSemReterEventosContinuaRecusandoMetadataCorrompida() throws {
        try fixture { _, archive, _ in
            try UsageArchive.save(snapshot([event("id")], saved: 20), at: archive)
            try sql(archive, "UPDATE usage_events SET metadata_json='{\"reasoningTokens\":\"invalido\"}'")
            #expect(throws: DecodingError.self) { try UsageArchive.validate(at: archive) }
        }
    }

    @Test func recargasAtuaisNaoApagamLegadoDeOutroProdutorComMesmoPayload() throws {
        try fixture { root, archive, backup in
            var current = event("atual")
            current.tool = .zcode
            current.metadata = UsageMetadata()
            current.metadata?.sourcePath = "/produtor-atual/transcript.jsonl"
            try UsageArchive.save(snapshot([current], saved: 20), at: archive)
            var old = current
            old.sourceEventID = nil
            old.metadata?.sourcePath = "/outro-produtor/transcript.jsonl"
            let file = root.appendingPathComponent("legado.json")
            try JSONEncoder().encode(snapshot([old], saved: 10)).write(to: file)
            _ = try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [file])
            #expect(try UsageArchive.events(at: archive).count == 2)
            for date in [21.0, 22.0] {
                try UsageArchive.save(snapshot([current], saved: date), at: archive)
                #expect(try UsageArchive.events(at: archive).count == 2)
                #expect(
                    try SQLite.query(
                        archive, sql: "SELECT COUNT(*) AS n FROM usage_events WHERE legacy_import IS NOT NULL"
                    ).first?["n"] == "1")
            }
        }
    }

    @Test func falhaLegadaConservaConteudoSemCarimbarImportacao() throws {
        try fixture { root, archive, _ in
            try UsageArchive.save(snapshot([event("atual")], saved: 20), at: archive)
            let file = root.appendingPathComponent("invalido.json")
            let data = Data("{invalid}".utf8)
            try data.write(to: file)
            let stamp = try UsageCache.checkedStamp(for: file)
            try UsageArchive.recordLegacyFailure(
                path: file.path, detail: "Cache nao importado", at: archive,
                stamp: stamp, content: data)
            #expect(try UsageArchive.hasLegacyFailure(path: file.path, at: archive))
            #expect(try UsageArchive.legacyImports(at: archive)[file.path] == nil)
            #expect(
                try SQLite.query(archive, sql: "SELECT hex(content) AS bytes FROM usage_legacy_snapshots")
                    .first?["bytes"] == data.map { String(format: "%02X", $0) }.joined())
            #expect(try UsageArchive.events(at: archive).count == 1)
        }
    }

}
