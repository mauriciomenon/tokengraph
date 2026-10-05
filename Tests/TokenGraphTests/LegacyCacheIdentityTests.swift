import Foundation
import Testing

@testable import TokenGraphCore

extension LegacyCacheFailureTests {
    @Test(arguments: [false, true])
    func fonteSemanticamenteInvalidaNaoBloqueiaHistorico(_ duplicate: Bool) throws {
        try fixture { root, archive, backup in
            try UsageArchive.save(snapshot("atual", date: 20), at: archive)
            var old = snapshot("legado", date: 10)
            old.version = 12
            if duplicate {
                var other = old.events[0]
                other.input += 1
                other.total += 1
                old.events.append(other)
            } else {
                old.events[0].input = -1
            }
            let source = root.appendingPathComponent("ruim.plist")
            let bytes = try PropertyListEncoder().encode(old)
            try bytes.write(to: source)
            #expect(
                try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [source]) != nil)
            #expect(try UsageArchive.events(at: archive).count == 1)
            #expect(try UsageArchive.legacyImports(at: archive).isEmpty)
            #expect(try UsageArchive.legacyWarnings(at: archive).count == 1)
            #expect(
                try SQLite.query(archive, sql: "SELECT length(content) AS n FROM usage_legacy_snapshots")
                    .first?["n"] == String(bytes.count))
        }
    }

    @Test(arguments: [false, true])
    func importacaoEmLoteESequencialMantemMesmaCobertura(_ sequential: Bool) throws {
        try fixture { root, archive, backup in
            try UsageArchive.save(snapshot("atual", date: 20, total: 99), at: archive)
            let first = root.appendingPathComponent("a.plist")
            let second = root.appendingPathComponent("b.plist")
            var old = snapshot(nil, date: 10)
            old.version = 12
            try UsageCache.save(old, destinations: [first])
            old.version = 11
            old.events[0].date = Date(timeIntervalSince1970: 11)
            try UsageCache.save(old, destinations: [second])
            if sequential {
                _ = try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [first])
            }
            _ = try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [first, second])
            #expect(try UsageArchive.events(at: archive).count == 2)
            #expect(try UsageArchive.legacyWarnings(at: archive).count == 1)
        }
    }

    @Test func produtoresConhecidosDiferentesNaoSaoQuarentenadosPorDataDistinta() throws {
        try fixture { root, archive, backup in
            var current = snapshot("atual", date: 20)
            current.events[0].metadata = UsageMetadata()
            current.events[0].metadata?.sourcePath = "/produtor-a/fonte.jsonl"
            try UsageArchive.save(current, at: archive)
            var old = current
            old.version = 12
            old.events[0].date = Date(timeIntervalSince1970: 10)
            old.events[0].sourceEventID = nil
            old.events[0].metadata?.sourcePath = "/produtor-b/fonte.jsonl"
            let source = root.appendingPathComponent("velho.plist")
            try UsageCache.save(old, destinations: [source])
            _ = try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [source])
            #expect(try UsageArchive.events(at: archive).reduce(0) { $0 + $1.total } == 20)
            #expect(try UsageArchive.legacyWarnings(at: archive).isEmpty)
        }
    }

    @Test(arguments: [0, 1, 2])
    func migracaoDePreferenciasPublicaCopiaCompletaEPreservaArquivoIncompleto(_ state: Int) throws {
        try fixture { root, _, _ in
            let hasPartial = state != 0
            let old = root.appendingPathComponent("antigo")
            let new = root.appendingPathComponent("novo")
            try FileManager.default.createDirectory(at: old, withIntermediateDirectories: true)
            try FileManager.default.createDirectory(at: new, withIntermediateDirectories: true)
            let original = try JSONEncoder().encode(AppSettings())
            try original.write(to: old.appendingPathComponent("settings.json"))
            if hasPartial { try Data("{".utf8).write(to: new.appendingPathComponent("settings.json")) }
            if state == 2 {
                try Data("{".utf8).write(to: new.appendingPathComponent("settings.json.previous"))
            }
            AppPaths.migrate(from: old, to: new)
            #expect(try Data(contentsOf: new.appendingPathComponent("settings.json")) == original)
            #expect(try Data(contentsOf: old.appendingPathComponent("settings.json")) == original)
            let files = try FileManager.default.contentsOfDirectory(at: new, includingPropertiesForKeys: nil)
            #expect(!files.contains { $0.lastPathComponent.hasPrefix(".migration-") })
            #expect(
                files.filter { $0.lastPathComponent.hasPrefix("settings.corrupt-") }.count
                    == (hasPartial ? 1 : 0))
            if hasPartial {
                let preserved = try #require(
                    files.first { $0.lastPathComponent.hasPrefix("settings.corrupt-") })
                #expect(try Data(contentsOf: preserved) == Data("{".utf8))
            }
            if state == 2 {
                #expect(
                    try Data(contentsOf: new.appendingPathComponent("settings.json.previous"))
                        == Data("{".utf8))
            }
        }
    }

    @Test func openCodexGravadoSemNormalizacaoNaoDuplicaNaMigracaoLegada() throws {
        try fixture { root, archive, backup in
            var current = snapshot(nil, date: 20, total: 20)
            current.events[0].tool = .opencodex
            current.events[0].input = 15
            current.events[0].output = 10
            current.events[0].cache = 5
            try UsageArchive.save(current, at: archive)
            var old = current
            old.version = 12
            let source = root.appendingPathComponent("legacy.plist")
            try UsageCache.save(old, destinations: [source])
            _ = try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [source])
            #expect(try UsageArchive.events(at: archive).reduce(0) { $0 + $1.total } == 20)
            #expect(try UsageArchive.legacyWarnings(at: archive).count == 1)
            #expect(
                try SQLite.query(archive, sql: "SELECT count(*) AS n FROM usage_events").first?["n"] == "2")
        }
    }

    @Test(arguments: [false, true])
    func identidadesDeclaradasDistintasNaoSaoQuarentenadasPorVetorIgual(_ samePath: Bool) throws {
        try fixture { root, archive, backup in
            var current = snapshot("atual", date: 20)
            if samePath {
                current.events[0].metadata = UsageMetadata()
                current.events[0].metadata?.sourcePath = "/mesmo/produtor.jsonl"
            }
            try UsageArchive.save(current, at: archive)
            var old = current
            old.version = 12
            old.events[0].sourceEventID = "legado"
            old.events[0].date = Date(timeIntervalSince1970: 10)
            let source = root.appendingPathComponent("legacy.plist")
            try UsageCache.save(old, destinations: [source])
            _ = try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [source])
            #expect(try UsageArchive.events(at: archive).count == 2)
            #expect(try UsageArchive.events(at: archive).reduce(0) { $0 + $1.total } == 20)
            #expect(try UsageArchive.legacyWarnings(at: archive).isEmpty)
        }
    }

    @Test func tentativasDeLerMesmasPreferenciasInvalidasNaoDuplicamForense() throws {
        try fixture { root, _, _ in
            let file = root.appendingPathComponent("settings.json")
            try Data("{".utf8).write(to: file)
            for _ in 0..<3 {
                #expect(throws: DecodingError.self) { try SettingsStore.loadChecked(from: file) }
            }
            let files = try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
            let preserved = files.filter { $0.lastPathComponent.hasPrefix("settings.corrupt-") }
            #expect(preserved.count == 1)
            #expect(try Data(contentsOf: file) == Data("{".utf8))
            #expect(try Data(contentsOf: #require(preserved.first)) == Data("{".utf8))
            try Data("[".utf8).write(to: file)
            #expect(throws: DecodingError.self) { try SettingsStore.loadChecked(from: file) }
            let after = try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
            #expect(after.filter { $0.lastPathComponent.hasPrefix("settings.corrupt-") }.count == 2)
        }
    }
}
