import Foundation
import SQLite3
import Darwin
import Testing
@testable import TokenGraphCore

struct ArchiveMigrationTests {
    private func fixture(_ body: (URL, URL, URL) throws -> Void) throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("tg-migration-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer {
            do { try FileManager.default.removeItem(at: root) } catch { Issue.record(error) }
        }
        try body(root, root.appendingPathComponent("usage.sqlite3"), root.appendingPathComponent("backup.sqlite3"))
    }

    private func event(_ id: String? = nil, total: Int = 10) -> TokenEvent {
        TokenEvent(date: Date(timeIntervalSince1970: 1_700_000_000), tool: .codex, model: "modelo",
                   input: total, output: 0, total: total, sourceEventID: id)
    }

    private func snapshot(_ events: [TokenEvent], saved: Double) -> UsageSnapshot {
        UsageSnapshot(savedAt: Date(timeIntervalSince1970: saved), stamps: [:], events: events)
    }

    private func sql(_ url: URL, _ commands: String) throws {
        var pointer: OpaquePointer?
        #expect(sqlite3_open(url.path, &pointer) == SQLITE_OK)
        let db = try #require(pointer)
        defer { sqlite3_close(db) }
        #expect(sqlite3_exec(db, commands, nil, nil, nil) == SQLITE_OK)
    }

    @Test func oitoCachesSaoUnidosMesmoQuandoArquivoSQLiteJaExiste() throws {
        try fixture { root, archive, backup in
            try UsageArchive.save(snapshot([event("ativo")], saved: 20), at: archive)
            var sources: [URL] = []
            for index in 0..<8 {
                let url = root.appendingPathComponent("legacy-\(index).\(index.isMultiple(of: 2) ? "plist" : "json")")
                var old = snapshot([event("legado-\(index)"), event("comum")], saved: Double(index))
                old.version = 4 + index
                if url.pathExtension == "plist" { try UsageCache.save(old, destinations: [url]) }
                else { try JSONEncoder().encode(old).write(to: url) }
                sources.append(url)
            }
            let loaded = try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: sources)
            #expect(loaded?.events.map(\.sourceEventID) == ["ativo"])
            #expect(try UsageArchive.events(at: archive).count == 10)
            #expect(try UsageArchive.legacyImports(at: archive).count == 8)
            try sql(archive, "CREATE TRIGGER reject_reimport BEFORE UPDATE ON import_state BEGIN SELECT RAISE(ABORT,'reimportacao indevida'); END")
            #expect(try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: sources)?.events.count == 1)
        }
    }

    @Test func cacheAlteradoEReimportadoSemApagarHistorico() throws {
        try fixture { root, archive, backup in
            let source = root.appendingPathComponent("legacy.plist")
            try UsageCache.save(snapshot([event("antigo")], saved: 1), destinations: [source])
            _ = try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [source])
            try UsageCache.save(snapshot([event("novo")], saved: 2), destinations: [source])
            #expect(try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [source])?.events.first?.sourceEventID == "novo")
            #expect(Set(try UsageArchive.events(at: archive).compactMap(\.sourceEventID)) == ["antigo", "novo"])
        }
    }

    @Test func cacheAntigoEnriqueceSomenteMetadataDesconhecida() throws {
        try fixture { _, archive, _ in
            var recent = event("igual")
            recent.metadata = UsageMetadata()
            recent.metadata?.cost = "0.20"
            recent.metadata?.rawUsageJSON = "{\"known\":2}"
            try UsageArchive.save(snapshot([recent], saved: 20), at: archive)
            var older = recent
            older.metadata?.cost = "0.10"
            older.metadata?.reasoningTokens = 5
            older.metadata?.sessionID = "sessao-antiga"
            older.metadata?.rawUsageJSON = "{\"known\":1,\"unknown\":4}"
            try UsageArchive.save(snapshot([older], saved: 10), at: archive)
            let stored = try #require(try UsageArchive.events(at: archive).first)
            #expect(stored.input == recent.input)
            #expect(stored.metadata?.cost == "0.20")
            #expect(stored.metadata?.reasoningTokens == 5)
            #expect(stored.metadata?.sessionID == "sessao-antiga")
            let raw = try JSONSerialization.jsonObject(with: Data(#require(stored.metadata?.rawUsageJSON).utf8)) as? [String: Int]
            #expect(raw == ["known": 2, "unknown": 4])
            #expect(try UsageArchive.load(at: archive)?.savedAt == Date(timeIntervalSince1970: 20))
        }
    }

    @Test func identidadeDuplicadaIgualUneMetadataSemDuplicarConsumo() throws {
        try fixture { _, archive, _ in
            var rich = event("mesmo")
            rich.metadata = UsageMetadata()
            rich.metadata?.reasoningTokens = 7
            try UsageArchive.save(snapshot([event("mesmo"), rich], saved: 1), at: archive)
            let stored = try UsageArchive.events(at: archive)
            #expect(stored.count == 1)
            #expect(stored.first?.total == 10)
            #expect(stored.first?.metadata?.reasoningTokens == 7)
            #expect(try UsageArchive.load(at: archive)?.events.count == 1)
        }
    }

    @Test func identidadeDivergenteRejeitaLoteEAnonimosIguaisContinuamDistintos() throws {
        try fixture { _, archive, _ in
            let anonymous = event()
            try UsageArchive.save(snapshot([anonymous, anonymous, anonymous], saved: 1), at: archive)
            #expect(try UsageArchive.events(at: archive).count == 3)
            #expect(throws: UsageArchive.Failure.self) {
                try UsageArchive.save(snapshot([event("id"), event("id", total: 20)], saved: 2), at: archive)
            }
            #expect(try UsageArchive.events(at: archive).count == 3)
        }
    }

    @Test func ledgerEEventosSaoConfirmadosNaMesmaTransacao() throws {
        try fixture { root, archive, _ in
            let source = root.appendingPathComponent("legacy.plist")
            try UsageCache.save(snapshot([event("id")], saved: 1), destinations: [source])
            let stamp = try UsageCache.checkedStamp(for: source)
            #expect(throws: LoaderError.self) {
                try UsageArchive.save(snapshot([event("id")], saved: 1), at: archive,
                    beforeCommit: { throw LoaderError.message("interrompido") }, legacyImport: (source.path, stamp))
            }
            #expect(try UsageArchive.legacyImports(at: archive).isEmpty)
            #expect(try UsageArchive.events(at: archive).isEmpty)
        }
    }

    @Test func arquivoAusenteRecuperaBackupComHistoricoEDescritor() throws {
        try fixture { _, archive, backup in
            let saved = snapshot([event("backup")], saved: 1)
            try UsageArchive.save(saved, at: backup)
            #expect(try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [])?.events == saved.events)
            #expect(try UsageArchive.events(at: archive) == saved.events)
        }
    }

    @Test func arquivoCorrompidoRecuperaBackupEPreservaBytesOriginais() throws {
        try fixture { root, archive, backup in
            try UsageArchive.save(snapshot([event("backup")], saved: 1), at: backup)
            let corrupt = Data("historico corrompido".utf8)
            try corrupt.write(to: archive)
            #expect(try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [])?.events.count == 1)
            let preserved = try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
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
            let preserved = try #require(try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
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
            defer { flock(descriptor, LOCK_UN); close(descriptor) }
            #expect(flock(descriptor, LOCK_SH) == 0)
            #expect(throws: UsageArchive.Failure.self) { try UsageArchive.recover(from: backup, to: archive) }
            #expect(try Data(contentsOf: archive) == original)
        }
    }

    @Test func gravacaoNormalPermiteLeitorWALDuranteTransacao() throws {
        try fixture { _, archive, _ in
            let old = snapshot([event("antigo")], saved: 1)
            try UsageArchive.save(old, at: archive)
            try UsageArchive.save(snapshot([event("novo")], saved: 2), at: archive, beforeCommit: {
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
            #expect(try UsageArchive.events(at: archive).first { $0.sourceEventID == "a" }?.provider == "provedor")
            rich.sourceEventID = "b"
            try UsageArchive.save(snapshot([rich], saved: 10), at: archive)
            #expect(try UsageArchive.events(at: archive).first { $0.sourceEventID == "b" }?.provider == "provedor")
        }
    }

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
            #expect(try SQLite.query(archive, sql: "SELECT model FROM usage_events WHERE legacy_import IS NOT NULL").first?["model"] == "modelo-antigo")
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
            #expect(try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [file])?.events.count == 1)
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
            let copies = try FileManager.default.contentsOfDirectory(at: archive.deletingLastPathComponent(), includingPropertiesForKeys: nil)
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
            let archived = try SQLite.query(archive, sql: "SELECT model,total_tokens,superseded_by FROM usage_events WHERE legacy_import IS NOT NULL ORDER BY total_tokens")
            #expect(archived.map { $0["total_tokens"] } == ["4", "6"])
            #expect(archived.allSatisfy { $0["model"] == "modelo-antigo" && ($0["superseded_by"]?.hasPrefix("legacy-covered-rollout:") == true) })
            #expect(try UsageArchive.legacyWarnings(at: archive).isEmpty)
            #expect(try SQLite.query(archive, sql: "SELECT length(snapshot) AS size FROM usage_legacy_imports").first?["size"] != "0")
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
                TokenEvent(date: current.date.addingTimeInterval(Double(index - 20)), tool: .codex,
                           model: "modelo-antigo", input: 0, output: 0, total: total)
            }
            var legacy = snapshot(old, saved: 10)
            legacy.version = 7
            legacy.fileRanges = ["/antigo/\(name)": 0..<old.count]
            let file = root.appendingPathComponent("legacy.json")
            try JSONEncoder().encode(legacy).write(to: file)
            _ = try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [file])
            #expect(try UsageArchive.events(at: archive) == [current])
            #expect(try SQLite.query(archive, sql: "SELECT COUNT(*) AS n FROM usage_events WHERE superseded_by LIKE 'unverified-legacy-rollout:%'").first?["n"] == "10")
            let warnings = try UsageArchive.legacyWarnings(at: archive)
            #expect(warnings.count == 1)
            _ = try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [file])
            #expect(try UsageArchive.legacyWarnings(at: archive) == warnings)
        }
    }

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
            try sql(archive, """
                DROP INDEX usage_legacy_scope;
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
            #expect(Set(try UsageArchive.events(at: archive).compactMap(\.sourceEventID)) == ["anterior", "novo"])
            let columns = try SQLite.query(archive, sql: "PRAGMA table_info(usage_legacy_imports)")
            #expect(Set(columns.compactMap { $0["name"] }).isSuperset(of: ["warning", "snapshot"]))
        }
    }

    @Test func statusOuDescritorFuturoNaoRestauraBackupAntigo() throws {
        for change in [
            "json_set(CAST(snapshot AS TEXT),'$.version',99)",
            "json_set(CAST(snapshot AS TEXT),'$.statuses',json('[{\"tool\":\"ferramenta-futura\",\"available\":true,\"eventCount\":1}]'))"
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
                try UsageArchive.recover(from: backup, to: archive, afterRemovingAuxiliary: {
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
                try UsageArchive.recover(from: backup, to: archive, afterRemovingAuxiliary: {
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
                try UsageArchive.recover(from: backup, to: archive, afterRemovingAuxiliary: {
                    throw LoaderError.message("interrompido")
                })
            }
            let stage = try #require(try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
                .first { $0.lastPathComponent.hasPrefix("usage.sqlite3.recovery-") && $0.pathExtension == "sqlite3" })
            try sql(stage, "UPDATE usage_events SET total_tokens=20")
            #expect(throws: UsageArchive.Failure.self) { try UsageArchive.resumeRecovery(at: archive) }
            #expect(try Data(contentsOf: archive) == Data("historico corrompido".utf8))
            #expect(UsageArchive.recoveryPending(at: archive))
        }
    }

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
            #expect(try SQLite.query(archive, sql: "SELECT COUNT(*) AS n FROM usage_events WHERE superseded_by LIKE 'legacy-covered-rollout:%'").first?["n"] == "1")
        }
    }

    @Test func dataFuturaDoCacheNaoSubstituiDescritorAtual() throws {
        try fixture { root, archive, backup in
            try UsageArchive.save(snapshot([event("atual")], saved: 20), at: archive)
            let file = root.appendingPathComponent("legacy.json")
            try JSONEncoder().encode(snapshot([event("legado")], saved: 30)).write(to: file)
            #expect(try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [file])?.events.first?.sourceEventID == "atual")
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
            #expect(try SQLite.query(archive, sql: "SELECT json_extract(CAST(event AS TEXT),'$.total') AS total FROM usage_legacy_conflicts").first?["total"] == "10")
            #expect(try SQLite.query(archive, sql: "SELECT hex(content) AS bytes FROM usage_legacy_snapshots").first?["bytes"] == data.map { String(format: "%02X", $0) }.joined())
            #expect(try UsageArchive.legacyWarnings(at: archive).count == 1)
        }
    }

    @Test func inicializacaoInterrompidaEmArquivoVazioRecuperaBackup() throws {
        try fixture { _, archive, backup in
            try Data().write(to: archive)
            try UsageArchive.save(snapshot([event("backup")], saved: 20), at: backup)
            #expect(try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [])?.events.first?.sourceEventID == "backup")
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
            #expect(try SQLite.query(archive, sql: "SELECT COUNT(*) AS n FROM usage_legacy_snapshots").first?["n"] == "2")
        }
    }

    @Test func recuperacaoPendenteNaoDescartaWalNovo() throws {
        try fixture { _, archive, backup in
            try Data("historico corrompido".utf8).write(to: archive)
            try UsageArchive.save(snapshot([event("backup")], saved: 10), at: backup)
            #expect(throws: LoaderError.self) {
                try UsageArchive.recover(from: backup, to: archive, afterRemovingAuxiliary: {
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
                try UsageArchive.recover(from: backup, to: archive, afterRemovingAuxiliary: {
                    throw LoaderError.message("interrompido")
                })
            }
            let stage = try #require(try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
                .first { $0.lastPathComponent.hasPrefix("usage.sqlite3.recovery-") && $0.pathExtension == "sqlite3" })
            try Data(contentsOf: stage).write(to: archive, options: .atomic)
            #expect(try UsageArchive.resumeRecovery(at: archive))
            #expect(try UsageArchive.load(at: archive)?.events == saved.events)
        }
    }

    @Test func backupInterrompidoPodeSerRetomadoSemPreservarCopiasValidasDiarias() throws {
        try fixture { root, archive, backup in
            try UsageArchive.save(snapshot([event("atual")], saved: 20), at: archive)
            try UsageArchive.save(snapshot([event("anterior")], saved: 10), at: backup)
            #expect(throws: LoaderError.self) {
                try UsageArchive.backup(from: archive, to: backup, afterRemovingAuxiliary: {
                    throw LoaderError.message("interrompido")
                })
            }
            #expect(UsageArchive.recoveryPending(at: backup))
            #expect(try UsageArchive.resumeRecovery(at: backup))
            #expect(try UsageArchive.events(at: backup).first?.sourceEventID == "atual")
            #expect(try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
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
            _ = try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [oldFile, modernFile])
            #expect(try UsageArchive.events(at: archive) == [current])
            #expect(try UsageArchive.events(at: archive, excludingLegacy: true) == [current])
            #expect(try SQLite.query(archive, sql: "SELECT COUNT(*) AS n FROM usage_events WHERE legacy_import IS NOT NULL").first?["n"] == "2")
        }
    }

    @Test func hashIncrementalMantemResultadoComMultiplosBlocosEArquivoVazio() throws {
        try fixture { root, _, _ in
            let file = root.appendingPathComponent("hash.bin")
            for size in [0, 1_048_607] {
                var data = Data(repeating: 0x7F, count: size)
                if !data.isEmpty { data[0] = 1; data[data.count - 1] = 2 }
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
            try sql(archive, "UPDATE usage_events SET metadata_json='{invalid}'")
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
                #expect(try SQLite.query(archive, sql: "SELECT COUNT(*) AS n FROM usage_events WHERE legacy_import IS NOT NULL").first?["n"] == "1")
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
            try UsageArchive.recordLegacyFailure(path: file.path, detail: "Cache nao importado", at: archive,
                                                 stamp: stamp, content: data)
            #expect(try UsageArchive.hasLegacyFailure(path: file.path, at: archive))
            #expect(try UsageArchive.legacyImports(at: archive)[file.path] == nil)
            #expect(try SQLite.query(archive, sql: "SELECT hex(content) AS bytes FROM usage_legacy_snapshots").first?["bytes"] == data.map { String(format: "%02X", $0) }.joined())
            #expect(try UsageArchive.events(at: archive).count == 1)
        }
    }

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
            #expect(try SQLite.query(archive, sql: "SELECT COUNT(*) AS n FROM usage_events WHERE superseded_by LIKE 'legacy-covered-event:%'").first?["n"] == "2")
            #expect(try SQLite.query(archive, sql: "SELECT COUNT(*) AS n FROM usage_events WHERE legacy_import IS NOT NULL").first?["n"] == "2")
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
            #expect(try SQLite.query(archive, sql: "SELECT COUNT(*) AS n FROM usage_events WHERE legacy_import IS NOT NULL").first?["n"] == "1")
        }
    }
}
