import Foundation
import Testing

@testable import TokenGraphCore

struct LegacyReadConsistencyTests {
    @Test(arguments: [false, true])
    func arquivoAlteradoAntesDeImportacaoNaoAssociaBytesAoCarimboAnterior(segundaLeituraIlegivel: Bool) throws {
        let fixture = LegacyCacheFailureTests()
        try fixture.fixture { root, archive, backup in
            try UsageArchive.save(fixture.snapshot("atual", date: 30), at: archive)
            let source = root.appendingPathComponent("captura.json")
            try JSONEncoder().encode(fixture.snapshot("original", date: 10)).write(to: source, options: .atomic)
            let candidate = try #require(try UsageCache.legacyCandidates(at: archive, sources: [source]).first)
            let corrected = try JSONEncoder().encode(fixture.snapshot("modificado-com-tamanho-diferente", date: 20))
            try (segundaLeituraIlegivel ? Data("{".utf8) : corrected).write(to: source, options: .atomic)
            #expect(try UsageCache.checkedStamp(for: source) != candidate.stamp)
            #expect(try UsageCache.importLegacyCandidate(candidate, at: archive) == false)
            #expect(try UsageArchive.legacyImports(at: archive)[source.path] == nil)
            #expect(
                try SQLite.query(archive, sql: "SELECT count(*) AS n FROM usage_legacy_snapshots").first?["n"] == "0")
            if segundaLeituraIlegivel { try corrected.write(to: source, options: .atomic) }
            let currentStamp = try UsageCache.checkedStamp(for: source)
            _ = try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [source])
            #expect(try UsageArchive.legacyImports(at: archive)[source.path] == currentStamp)
            #expect(
                Set(try UsageArchive.events(at: archive).compactMap(\.sourceEventID))
                    == ["atual", "modificado-com-tamanho-diferente"])
            #expect(try UsageArchive.hasLegacyFailure(path: source.path, at: archive) == false)
            #expect(try UsageArchive.legacyWarnings(at: archive).isEmpty)
            #expect(
                try SQLite.query(archive, sql: "SELECT count(*) AS n FROM usage_legacy_snapshots").first?["n"] == "1")
            #expect(try UsageArchive.legacyContent(at: archive, source: source, stamp: currentStamp) == corrected)
        }
    }

    @Test func blobVazioRecebeFalhaPorStampEReparoSeguinteContinua() throws {
        let fixture = LegacyCacheFailureTests()
        try fixture.fixture { root, archive, backup in
            try UsageArchive.save(fixture.snapshot("atual", date: 30), at: archive)
            let empty = root.appendingPathComponent("a-vazio.json")
            let stamp = FileStamp(path: empty.path, size: 0, mtime: 1)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            let stampJSON = try UsageArchive.jsonString(stamp, encoder: encoder)
            try ArchiveMigrationTests().sql(
                archive,
                """
                INSERT INTO usage_legacy_snapshots(path,stamp,content)
                VALUES('\(empty.path)','\(stampJSON)',X'');
                """)
            let valid = root.appendingPathComponent("z-valido.json")
            let content = try encoder.encode(fixture.snapshot("historico-valido", date: 10))
            try UsageArchive.recordLegacyFailure(
                path: valid.path, detail: "historico preservado", at: archive,
                stamp: FileStamp(path: valid.path, size: Int64(content.count), mtime: 2), content: content)
            for _ in 0..<2 {
                _ = try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [])
                #expect(
                    Set(try UsageArchive.events(at: archive).compactMap(\.sourceEventID))
                        == ["atual", "historico-valido"])
                #expect(try UsageArchive.legacyAnonymousScopeRepairs(at: archive).isEmpty)
                let failed = try SQLite.query(
                    archive,
                    sql: """
                        SELECT hex(content) AS content,anonymous_scope_error AS error
                        FROM usage_legacy_snapshots WHERE anonymous_scope_version=-1
                        """)
                #expect(failed.count == 1)
                #expect(failed.first?["content"] == "")
                #expect(failed.first?["error"]?.contains(empty.lastPathComponent) == true)
                #expect(failed.first?["error"]?.contains("[stamp:") == true)
                #expect(
                    try SQLite.query(
                        archive,
                        sql: "SELECT count(*) AS n FROM usage_legacy_snapshots WHERE anonymous_scope_version=1")
                        .first?["n"] == "1")
            }
        }
    }

    @Test func arquivoVazioPreservaBlobEReparoNaoBloqueiaFonteValida() throws {
        let fixture = LegacyCacheFailureTests()
        try fixture.fixture { root, archive, backup in
            try UsageArchive.save(fixture.snapshot("atual", date: 30), at: archive)
            let empty = root.appendingPathComponent("a-vazio.json")
            let valid = root.appendingPathComponent("z-valido.json")
            try Data().write(to: empty)
            try JSONEncoder().encode(fixture.snapshot("historico-valido", date: 10)).write(to: valid)
            let stamp = try UsageCache.checkedStamp(for: empty)
            _ = try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [empty, valid])
            #expect(try UsageArchive.legacyImports(at: archive)[empty.path] == nil)
            #expect(try UsageArchive.hasLegacyFailure(path: empty.path, at: archive))
            #expect(try UsageArchive.legacyContent(at: archive, source: empty, stamp: stamp) == Data())
            #expect(
                try SQLite.query(
                    archive,
                    sql: """
                        SELECT typeof(content) AS type,length(content) AS bytes FROM usage_legacy_snapshots
                        WHERE path='\(empty.path)'
                        """).first == ["type": "blob", "bytes": "0"])
            try FileManager.default.removeItem(at: empty)
            for _ in 0..<2 {
                _ = try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [valid])
                #expect(
                    Set(try UsageArchive.events(at: archive).compactMap(\.sourceEventID))
                        == ["atual", "historico-valido"])
                #expect(try UsageArchive.legacyAnonymousScopeRepairs(at: archive).isEmpty)
                let failed = try SQLite.query(
                    archive,
                    sql: """
                        SELECT anonymous_scope_version AS version,anonymous_scope_error AS error
                        FROM usage_legacy_snapshots WHERE path='\(empty.path)'
                        """)
                #expect(failed.count == 1)
                #expect(failed.first?["version"] == "-1")
                #expect(failed.first?["error"]?.contains("[stamp:") == true)
                #expect(try UsageArchive.legacyContent(at: archive, source: empty, stamp: stamp) == Data())
            }
        }
    }
}
