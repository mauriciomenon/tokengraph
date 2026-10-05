import Foundation
import SQLite3
import Testing

@testable import TokenGraphCore

extension ArchiveMigrationTests {
    @Test func regravacaoPreservaCamposNulosDoUsoBrutoIdentico() throws {
        try fixture { _, archive, _ in
            var original = event("uso-nulo")
            original.metadata = UsageMetadata()
            original.metadata?.rawUsageJSON = "{\"unknown\":null,\"nested\":{\"cache\":null},\"input\":10}"
            try UsageArchive.save(snapshot([original], saved: 1), at: archive)
            for generation in 2...4 {
                var enriched = original
                enriched.metadata?.cost = String(generation)
                enriched.metadata = try UsageMetadataCapture.preservingMetadata(
                    original.metadata, current: enriched.metadata)
                try UsageArchive.save(snapshot([enriched], saved: Double(generation)), at: archive)
                let stored = try #require(try UsageArchive.events(at: archive).first)
                #expect(stored.metadata?.rawUsageJSON == original.metadata?.rawUsageJSON)
                #expect(stored.metadata?.cost == String(generation))
            }
        }
    }

    @Test func oitoCachesSaoUnidosMesmoQuandoArquivoSQLiteJaExiste() throws {
        try fixture { root, archive, backup in
            try UsageArchive.save(snapshot([event("ativo")], saved: 20), at: archive)
            var sources: [URL] = []
            for index in 0..<8 {
                let url = root.appendingPathComponent(
                    "legacy-\(index).\(index.isMultiple(of: 2) ? "plist" : "json")")
                var old = snapshot([event("legado-\(index)"), event("comum")], saved: Double(index))
                old.version = 4 + index
                if url.pathExtension == "plist" {
                    try UsageCache.save(old, destinations: [url])
                } else {
                    try JSONEncoder().encode(old).write(to: url)
                }
                sources.append(url)
            }
            let loaded = try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: sources)
            #expect(loaded?.events.map(\.sourceEventID) == ["ativo"])
            #expect(try UsageArchive.events(at: archive).count == 10)
            #expect(try UsageArchive.legacyImports(at: archive).count == 8)
            try sql(
                archive,
                """
                CREATE TRIGGER reject_reimport BEFORE UPDATE ON import_state BEGIN SELECT \
                RAISE(ABORT,'reimportacao indevida'); END
                """
            )
            #expect(
                try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: sources)?.events
                    .count == 1)
        }
    }

    @Test func cacheAlteradoEReimportadoSemApagarHistorico() throws {
        try fixture { root, archive, backup in
            let source = root.appendingPathComponent("legacy.plist")
            try UsageCache.save(snapshot([event("antigo")], saved: 1), destinations: [source])
            _ = try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [source])
            try UsageCache.save(snapshot([event("novo")], saved: 2), destinations: [source])
            #expect(
                try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [source])?.events
                    .first?.sourceEventID == "novo")
            #expect(
                Set(try UsageArchive.events(at: archive).compactMap(\.sourceEventID)) == ["antigo", "novo"])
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
            let raw =
                try JSONSerialization.jsonObject(with: Data(#require(stored.metadata?.rawUsageJSON).utf8))
                as? [String: Int]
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
                try UsageArchive.save(
                    snapshot([event("id")], saved: 1), at: archive,
                    beforeCommit: { throw LoaderError.message("interrompido") },
                    legacyImport: (source.path, stamp))
            }
            #expect(try UsageArchive.legacyImports(at: archive).isEmpty)
            #expect(try UsageArchive.events(at: archive).isEmpty)
        }
    }

    @Test func arquivoAusenteRecuperaBackupComHistoricoEDescritor() throws {
        try fixture { _, archive, backup in
            let saved = snapshot([event("backup")], saved: 1)
            try UsageArchive.save(saved, at: backup)
            #expect(
                try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [])?.events
                    == saved.events)
            #expect(try UsageArchive.events(at: archive) == saved.events)
        }
    }

}
