import Foundation
import Testing

@testable import TokenGraphCore

struct LegacyScopedAnonymousTests {
    private func cache(
        _ root: URL, name: String, sessions: [String], saved: Double
    ) throws -> URL {
        let events = sessions.map { session in
            var event = TokenEvent(
                date: Date(timeIntervalSince1970: 1_700_000_000), tool: .hermes,
                model: "modelo", input: 10, output: 0, total: 10)
            event.metadata = UsageMetadata()
            event.metadata?.sessionID = session
            event.metadata?.sourcePath = "/fixture/\(name).jsonl"
            return event
        }
        let file = root.appendingPathComponent(name + ".json")
        let snapshot = UsageSnapshot(
            savedAt: Date(timeIntervalSince1970: saved), stamps: [:], events: events)
        try JSONEncoder().encode(snapshot).write(to: file)
        return file
    }

    @Test func sessoesDiferentesComMesmoUsoSobrevivemAUniaoDeCaches() throws {
        try ArchiveMigrationTests().fixture { root, archive, backup in
            let sources = try [
                cache(root, name: "novo", sessions: ["A"], saved: 20),
                cache(root, name: "antigo", sessions: ["B"], saved: 10)
            ]
            for _ in 0..<2 {
                _ = try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: sources)
                let events = try UsageArchive.events(at: archive)
                #expect(events.count == 2)
                #expect(events.reduce(0) { $0 + $1.total } == 20)
                #expect(Set(events.compactMap { $0.metadata?.sessionID }) == ["A", "B"])
                #expect(try UsageArchive.legacyImports(at: archive).count == 2)
            }
        }
    }

    @Test func mesmaSessaoEmCaminhosDiferentesPreservaMultiplicidadeSemSomarCopias() throws {
        try ArchiveMigrationTests().fixture { root, archive, backup in
            let sources = try [
                cache(root, name: "captura-nova", sessions: ["A", "A"], saved: 20),
                cache(root, name: "captura-antiga", sessions: ["A"], saved: 10)
            ]
            for _ in 0..<2 {
                _ = try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: sources)
                let events = try UsageArchive.events(at: archive)
                #expect(events.count == 2)
                #expect(events.reduce(0) { $0 + $1.total } == 20)
                #expect(events.allSatisfy { $0.metadata?.sessionID == "A" })
            }
        }
    }

    @Test func ledgerAnteriorRecuperaSessaoPerdidaDosBlobsSemArquivosOriginais() throws {
        let fixture = ArchiveMigrationTests()
        try fixture.fixture { root, archive, backup in
            let sources = try [
                cache(root, name: "novo", sessions: ["A"], saved: 20),
                cache(root, name: "antigo", sessions: ["B"], saved: 10)
            ]
            _ = try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: sources)
            let first = try #require(
                try UsageArchive.events(at: archive).first { $0.metadata?.sessionID == "A" })
            let fingerprint = try UsageIdentity.fingerprint(first)
            try fixture.sql(
                archive,
                """
                DELETE FROM usage_events WHERE json_extract(metadata_json,'$.sessionID')='B';
                UPDATE usage_events SET event_key='hermes:hash:\(fingerprint):0'
                WHERE json_extract(metadata_json,'$.sessionID')='A';
                UPDATE usage_legacy_snapshots SET anonymous_scope_version=0;
                """)
            for source in sources { try FileManager.default.removeItem(at: source) }
            for _ in 0..<2 {
                _ = try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: sources)
                let events = try UsageArchive.events(at: archive)
                #expect(events.count == 2)
                #expect(events.reduce(0) { $0 + $1.total } == 20)
                #expect(Set(events.compactMap { $0.metadata?.sessionID }) == ["A", "B"])
                #expect(try UsageArchive.legacyImports(at: archive).count == 2)
                #expect(
                    try SQLite.query(archive, sql: "SELECT count(*) AS n FROM usage_legacy_snapshots")
                        .first?["n"] == "2")
            }
        }
    }

    @Test func identidadeDeOutraSessaoNaoEAtribuidaAoLegadoAnonimo() throws {
        try ArchiveMigrationTests().fixture { root, archive, backup in
            let source = try cache(root, name: "captura", sessions: ["B"], saved: 10)
            let old = try JSONDecoder().decode(UsageSnapshot.self, from: Data(contentsOf: source))
            var current = try #require(old.events.first)
            current.sourceEventID = "resposta-A"
            current.metadata?.sessionID = "A"
            try UsageArchive.save(
                UsageSnapshot(savedAt: Date(timeIntervalSince1970: 20), stamps: [:], events: [current]),
                at: archive)
            _ = try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [source])
            let events = try UsageArchive.events(at: archive)
            #expect(events.count == 2)
            #expect(events.reduce(0) { $0 + $1.total } == 20)
            #expect(events.first { $0.metadata?.sessionID == "B" }?.sourceEventID == nil)
            #expect(events.first { $0.sourceEventID == "resposta-A" }?.metadata?.sessionID == "A")
        }
    }

    @Test func reparoIncluiStampAntigoSemAlterarLedgerAtual() throws {
        let fixture = ArchiveMigrationTests()
        try fixture.fixture { root, archive, backup in
            let source = try cache(root, name: "captura", sessions: ["A"], saved: 10)
            _ = try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [source])
            _ = try cache(root, name: "captura", sessions: ["B"], saved: 20)
            _ = try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [source])
            try fixture.sql(
                archive,
                """
                DELETE FROM usage_events WHERE json_extract(metadata_json,'$.sessionID')='A';
                UPDATE usage_legacy_snapshots SET anonymous_scope_version=0;
                UPDATE usage_legacy_imports SET warning='advertencia atual';
                INSERT INTO usage_legacy_failures VALUES('\(source.path)','falha atual');
                """)
            let ledger = try SQLite.query(
                archive, sql: "SELECT path,stamp,warning,hex(snapshot) AS snapshot FROM usage_legacy_imports")
            let descriptor = try UsageArchive.load(at: archive)?.savedAt
            try FileManager.default.removeItem(at: source)
            for _ in 0..<2 {
                _ = try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [])
                let events = try UsageArchive.events(at: archive)
                #expect(events.count == 2)
                #expect(Set(events.compactMap { $0.metadata?.sessionID }) == ["A", "B"])
                #expect(
                    try SQLite.query(
                        archive,
                        sql: "SELECT path,stamp,warning,hex(snapshot) AS snapshot FROM usage_legacy_imports") == ledger)
                #expect(try UsageArchive.load(at: archive)?.savedAt == descriptor)
                #expect(try UsageArchive.hasLegacyFailure(path: source.path, at: archive))
                #expect(
                    try SQLite.query(
                        archive,
                        sql: "SELECT count(*) AS n FROM usage_legacy_snapshots WHERE anonymous_scope_version=1")
                        .first?["n"] == "2")
            }
        }
    }

    @Test func interrupcaoDoReparoNaoConfirmaMarcaNemEventoParcial() throws {
        let fixture = ArchiveMigrationTests()
        try fixture.fixture { root, archive, backup in
            let source = try cache(root, name: "captura", sessions: ["B"], saved: 10)
            let content = try Data(contentsOf: source)
            let snapshot = try JSONDecoder().decode(UsageSnapshot.self, from: content)
            let stamp = try UsageCache.checkedStamp(for: source)
            _ = try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [source])
            try fixture.sql(
                archive,
                """
                DELETE FROM usage_events;
                UPDATE usage_legacy_snapshots SET anonymous_scope_version=0;
                """)
            #expect(throws: LoaderError.self) {
                try UsageArchive.save(
                    snapshot, at: archive, beforeCommit: { throw LoaderError.message("interrompido") },
                    legacyImport: (source.path, stamp), legacyContent: content, legacyReplay: true)
            }
            #expect(try UsageArchive.events(at: archive).isEmpty)
            #expect(
                try SQLite.query(
                    archive, sql: "SELECT count(*) AS n FROM usage_legacy_snapshots WHERE anonymous_scope_version=0")
                    .first?["n"] == "1")
            try FileManager.default.removeItem(at: source)
            _ = try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [])
            #expect(try UsageArchive.events(at: archive).count == 1)
            #expect(
                try SQLite.query(
                    archive, sql: "SELECT count(*) AS n FROM usage_legacy_snapshots WHERE anonymous_scope_version=1")
                    .first?["n"] == "1")
        }
    }

    @Test func candidatoSemEscopoNaoEPlanejadoParaDuasSessoesContraditorias() throws {
        try ArchiveMigrationTests().fixture { root, archive, backup in
            let source = try cache(root, name: "captura", sessions: ["A", "B"], saved: 10)
            let snapshot = try JSONDecoder().decode(UsageSnapshot.self, from: Data(contentsOf: source))
            var unscoped = try #require(snapshot.events.first)
            unscoped.metadata = nil
            try UsageArchive.save(
                UsageSnapshot(savedAt: Date(timeIntervalSince1970: 20), stamps: [:], events: [unscoped]),
                at: archive)
            for _ in 0..<2 {
                _ = try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [source])
                let events = try UsageArchive.events(at: archive)
                #expect(events.count == 2)
                #expect(events.reduce(0) { $0 + $1.total } == 20)
                #expect(Set(events.compactMap { $0.metadata?.sessionID }) == ["A", "B"])
            }
        }
    }

}

extension LegacyScopedAnonymousTests {
    @Test(arguments: [false, true])
    func blobAntigoInvalidoNaoSobrescreveFalhaAtualNemReiniciaReparo(erroNoEvento: Bool) throws {
        let fixture = ArchiveMigrationTests()
        try fixture.fixture { root, archive, backup in
            let source = try cache(root, name: "captura", sessions: ["A"], saved: 20)
            _ = try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [source])
            var stamp = try UsageCache.checkedStamp(for: source)
            stamp.mtime -= 10
            let content: Data
            if erroNoEvento {
                var snapshot = try JSONDecoder().decode(UsageSnapshot.self, from: Data(contentsOf: source))
                snapshot.savedAt = Date(timeIntervalSince1970: 10)
                snapshot.events[0].input = -1
                content = try JSONEncoder().encode(snapshot)
            } else {
                content = Data("cabecalho invalido preservado".utf8)
            }
            try UsageArchive.recordLegacyFailure(
                path: source.path, detail: "falha antiga", at: archive, stamp: stamp, content: content)
            try fixture.sql(
                archive,
                """
                UPDATE usage_legacy_imports SET warning='advertencia atual';
                UPDATE usage_legacy_failures SET detail='falha atual';
                """)
            let ledger = try SQLite.query(
                archive, sql: "SELECT path,stamp,warning,hex(snapshot) AS snapshot FROM usage_legacy_imports")
            let failure = try SQLite.query(archive, sql: "SELECT path,detail FROM usage_legacy_failures")
            let blobs = try SQLite.query(
                archive, sql: "SELECT path,stamp,hex(content) AS content FROM usage_legacy_snapshots")
            try FileManager.default.removeItem(at: source)
            for _ in 0..<2 {
                _ = try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [])
                #expect(
                    try SQLite.query(
                        archive,
                        sql: "SELECT path,stamp,warning,hex(snapshot) AS snapshot FROM usage_legacy_imports") == ledger)
                #expect(try SQLite.query(archive, sql: "SELECT path,detail FROM usage_legacy_failures") == failure)
                #expect(
                    try SQLite.query(
                        archive, sql: "SELECT path,stamp,hex(content) AS content FROM usage_legacy_snapshots")
                        == blobs)
                #expect(try UsageArchive.legacyAnonymousScopeRepairs(at: archive).isEmpty)
                #expect(try UsageArchive.events(at: archive).count == 1)
                #expect(
                    try SQLite.query(
                        archive,
                        sql: "SELECT count(*) AS n FROM usage_legacy_snapshots WHERE anonymous_scope_version=-1")
                        .first?["n"] == "1")
                #expect(try UsageArchive.legacyWarnings(at: archive).contains { $0.contains("[stamp:") })
            }
        }
    }

    @Test func falhaSQLiteDuranteReparoMantemBlobPendenteSemFalhaTerminal() throws {
        let fixture = ArchiveMigrationTests()
        try fixture.fixture { root, archive, backup in
            let source = try cache(root, name: "captura", sessions: ["A"], saved: 20)
            _ = try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [source])
            _ = try cache(root, name: "captura", sessions: ["B"], saved: 10)
            let stamp = try UsageCache.checkedStamp(for: source)
            try UsageArchive.recordLegacyFailure(
                path: source.path, detail: "falha anterior", at: archive,
                stamp: stamp, content: Data(contentsOf: source))
            try FileManager.default.removeItem(at: source)
            try fixture.sql(
                archive,
                """
                CREATE TRIGGER bloqueia_reparo BEFORE INSERT ON usage_events
                WHEN json_extract(NEW.metadata_json,'$.sessionID')='B'
                BEGIN SELECT RAISE(ABORT,'gravacao temporariamente bloqueada'); END;
                """)
            #expect(throws: UsageArchive.Failure.self) {
                try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [])
            }
            #expect(try UsageArchive.legacyAnonymousScopeRepairs(at: archive).count == 1)
            #expect(
                try SQLite.query(
                    archive, sql: "SELECT count(*) AS n FROM usage_legacy_snapshots WHERE anonymous_scope_version=-1")
                    .first?["n"] == "0")
            try fixture.sql(archive, "DROP TRIGGER bloqueia_reparo")
            _ = try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [])
            #expect(try UsageArchive.events(at: archive).count == 2)
            #expect(try UsageArchive.legacyAnonymousScopeRepairs(at: archive).isEmpty)
        }
    }

    private func persistirNodesAposentados(at archive: URL) throws -> TokenEvent {
        let anonymous = TokenEvent(
            date: Date(timeIntervalSince1970: 1_700_000_000), tool: .devin,
            model: "modelo", input: 10, output: 0, total: 10)
        var node = anonymous
        node.sourceEventID = "s:node:1"
        node.metadata = UsageMetadata()
        node.metadata?.sessionID = "s"
        var otherNode = node
        otherNode.sourceEventID = "s:node:2"
        try UsageArchive.save(
            UsageSnapshot(
                savedAt: Date(timeIntervalSince1970: 10), stamps: [:], events: [anonymous, node, otherNode]),
            at: archive)
        var canonical = anonymous
        canonical.date += 60
        canonical.sourceEventID = "s:message:canonical"
        canonical.metadata = UsageMetadata()
        canonical.metadata?.sessionID = "s"
        try UsageArchive.save(
            UsageSnapshot(savedAt: Date(timeIntervalSince1970: 20), stamps: [:], events: [canonical]),
            at: archive)
        try ArchiveMigrationTests().sql(
            archive,
            """
            UPDATE usage_events SET superseded_by='devin:id:s:message:canonical'
            WHERE source_event_id IN ('s:node:1','s:node:2');
            """)
        return anonymous
    }

    @Test(arguments: [false, true], [false, true])
    func importacaoDeNodesAposentadosPreservaAnonimoAtivoEConfrontaEscopo(
        escopoContraditorio: Bool, replay: Bool
    ) throws {
        try ArchiveMigrationTests().fixture { root, archive, backup in
            var copied = try persistirNodesAposentados(at: archive)
            if escopoContraditorio {
                copied.metadata = UsageMetadata()
                copied.metadata?.sessionID = "outra-sessao"
            }
            let old = UsageSnapshot(
                savedAt: Date(timeIntervalSince1970: 10), stamps: [:], events: [copied, copied, copied])
            let source = root.appendingPathComponent("captura-antiga.json")
            let content = try JSONEncoder().encode(old)
            try content.write(to: source)
            let stamp = try UsageCache.checkedStamp(for: source)
            if replay {
                try UsageArchive.recordLegacyFailure(
                    path: source.path, detail: "captura preservada", at: archive, stamp: stamp, content: content)
                try FileManager.default.removeItem(at: source)
            }
            for _ in 0..<2 {
                _ = try UsageCache.loadChecked(
                    archiveURL: archive, backupURL: backup, sources: replay ? [] : [source])
                let events = try UsageArchive.events(at: archive)
                #expect(events.count == (escopoContraditorio ? 4 : 2))
                #expect(events.reduce(0) { $0 + $1.total } == (escopoContraditorio ? 40 : 20))
                #expect(events.filter { $0.sourceEventID == nil }.count == (escopoContraditorio ? 3 : 1))
                #expect(
                    try SQLite.query(archive, sql: "SELECT count(*) AS n FROM usage_events").first?["n"] == "6")
                #expect(
                    try SQLite.query(
                        archive,
                        sql: """
                            SELECT count(*) AS n FROM usage_events
                            WHERE superseded_by IS NOT NULL AND legacy_import IS NULL
                            """)
                        .first?["n"] == "2")
            }
        }
    }
}
