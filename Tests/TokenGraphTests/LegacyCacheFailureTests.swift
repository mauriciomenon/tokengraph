import Foundation
import Testing

@testable import TokenGraphCore

struct LegacyCacheFailureTests {
    func fixture(_ body: (URL, URL, URL) throws -> Void) throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(
            "tg-legacy-errors-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer {
            do { try FileManager.default.removeItem(at: root) } catch { Issue.record(error) }
        }
        try body(
            root, root.appendingPathComponent("usage.sqlite3"), root.appendingPathComponent("backup.sqlite3"))
    }

    func snapshot(_ id: String?, date: Double = 1, total: Int = 10) -> UsageSnapshot {
        UsageSnapshot(
            savedAt: Date(timeIntervalSince1970: date), stamps: [:],
            events: [
                TokenEvent(
                    date: Date(timeIntervalSince1970: date), tool: .zcode, model: "modelo",
                    input: total, output: 0, total: total, sourceEventID: id)
            ])
    }

    @Test(arguments: ["{", "{\"version\":3,\"savedAt\":0}", "{\"version\":99,\"savedAt\":0}"])
    func fonteIlegivelNaoBloqueiaHistoricoValidoENaoRecebeCarimboDeImportacao(_ text: String) throws {
        try fixture { root, archive, backup in
            try UsageArchive.save(snapshot("atual", date: 20), at: archive)
            let good = root.appendingPathComponent("bom.json")
            let bad = root.appendingPathComponent("ruim.json")
            try JSONEncoder().encode(snapshot("legado", date: 10)).write(to: good)
            try Data(text.utf8).write(to: bad)
            #expect(
                try UsageCache.loadChecked(
                    archiveURL: archive, backupURL: backup,
                    sources: [bad, good])?.events.first?.sourceEventID == "atual")
            #expect(try UsageArchive.events(at: archive).count == 2)
            #expect(try UsageArchive.legacyImports(at: archive)[bad.path] == nil)
            #expect(try UsageArchive.legacyWarnings(at: archive).contains { $0.contains("nao importado") })
            #expect(try Data(contentsOf: bad) == Data(text.utf8))
            try JSONEncoder().encode(snapshot("reparado", date: 12)).write(to: bad)
            _ = try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [bad, good])
            #expect(try UsageArchive.events(at: archive).count == 3)
            #expect(try UsageArchive.legacyImports(at: archive)[bad.path] != nil)
            #expect(try UsageArchive.hasLegacyFailure(path: bad.path, at: archive) == false)
            let warnings = try UsageArchive.legacyWarnings(at: archive)
            #expect(warnings.count == 1)
            #expect(warnings.allSatisfy { $0.contains(bad.lastPathComponent) && $0.contains("[stamp:") })
            let preserved = try SQLite.query(
                archive,
                sql: "SELECT hex(content) AS content FROM usage_legacy_snapshots WHERE anonymous_scope_version=-1")
            #expect(preserved.count == 1)
            #expect(preserved.first?["content"] == Data(text.utf8).map { String(format: "%02X", $0) }.joined())
        }
    }

    @Test func sobreposicaoSemIdentidadePreservaLinhaForaDaSomaESemInventarCorrespondencia() throws {
        try fixture { root, archive, backup in
            try UsageArchive.save(snapshot("atual", date: 20), at: archive)
            let old = root.appendingPathComponent("legado.json")
            var legacy = snapshot(nil, date: 10)
            legacy.version = 7
            legacy.events.append(contentsOf: snapshot(nil, date: 11, total: 13).events)
            try JSONEncoder().encode(legacy).write(to: old)
            _ = try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [old])
            let visible = try UsageArchive.events(at: archive)
            #expect(visible.count == 2)
            #expect(visible.reduce(0) { $0 + $1.total } == 23)
            #expect(
                try SQLite.query(archive, sql: "SELECT COUNT(*) AS n FROM usage_events").first?["n"] == "3")
            let preserved = try SQLite.query(
                archive,
                sql:
                    """
                    SELECT source_event_id,total_tokens FROM usage_events WHERE superseded_by LIKE \
                    'unverified-legacy-overlap:%'
                    """
            )
            #expect(preserved.first?["source_event_id"] == nil)
            #expect(preserved.first?["total_tokens"] == "10")
            #expect(try UsageArchive.legacyWarnings(at: archive).isEmpty == false)
        }
    }

    @Test func dataModeloEFerramentaNaoPermitemExcluirUsoDistintoSemVetorEquivalente() throws {
        try fixture { root, archive, backup in
            try UsageArchive.save(snapshot("atual", date: 20), at: archive)
            var legacy = snapshot(nil, date: 10, total: 11)
            legacy.version = 7
            let old = root.appendingPathComponent("legado.json")
            try JSONEncoder().encode(legacy).write(to: old)
            _ = try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [old])
            #expect(try UsageArchive.events(at: archive).reduce(0) { $0 + $1.total } == 21)
            #expect(try UsageArchive.legacyWarnings(at: archive).isEmpty)
        }
    }

    @Test(arguments: [false, true])
    func cacheV12AnonimoEncontraIdentidadesNaMesmaFonteSemPerderMultiplicidade(_ hasPath: Bool) throws {
        try fixture { root, archive, backup in
            let producer = root.appendingPathComponent("fonte.jsonl").path
            var current = snapshot("id-a", date: 20)
            current.events[0].metadata = UsageMetadata()
            current.events[0].metadata?.sourcePath = hasPath ? producer : nil
            var second = current.events[0]
            second.sourceEventID = "id-b"
            current.events.append(second)
            try UsageArchive.save(current, at: archive)
            var old = current
            old.version = 12
            old.savedAt = Date(timeIntervalSince1970: 10)
            old.events = Array(repeating: current.events[0], count: 3)
            for index in old.events.indices {
                old.events[index].sourceEventID = nil
                old.events[index].metadata = nil
            }
            old.fileRanges = hasPath ? [producer: 0..<3] : nil
            let source = root.appendingPathComponent("legacy.plist")
            try UsageCache.save(old, destinations: [source])
            _ = try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [source])
            let visible = try UsageArchive.events(at: archive)
            #expect(visible.count == 3)
            #expect(visible.reduce(0) { $0 + $1.total } == 30)
            #expect(try UsageArchive.load(at: archive)?.events.count == 2)
            #expect(try SQLite.query(archive, sql: "SELECT content FROM usage_legacy_snapshots").count == 1)
        }
    }

    @Test func cacheV12AnonimoJaRepresentadoNaoDuplicaAoReimportarCopia() throws {
        try fixture { root, archive, backup in
            var current = snapshot("identificado", date: 20)
            current.events[0].metadata = UsageMetadata()
            current.events[0].metadata?.sourcePath = root.appendingPathComponent("fonte.jsonl").path
            try UsageArchive.save(current, at: archive)
            var old = current
            old.version = 12
            old.savedAt = Date(timeIntervalSince1970: 10)
            old.events[0].sourceEventID = nil
            let first = root.appendingPathComponent("legacy-a.plist")
            let second = root.appendingPathComponent("legacy-b.plist")
            try UsageCache.save(old, destinations: [first, second])
            _ = try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [first, second])
            #expect(try UsageArchive.events(at: archive).count == 1)
            #expect(try UsageArchive.events(at: archive).first?.sourceEventID == "identificado")
            #expect(try UsageArchive.legacyImports(at: archive).count == 2)
        }
    }

    @Test func identidadeJaDeclaradaNoLegadoNaoPodeSerReutilizadaParaOutroAnonimo() throws {
        try fixture { root, archive, backup in
            let current = snapshot("id", date: 20)
            try UsageArchive.save(current, at: archive)
            var old = current
            old.version = 12
            old.savedAt = Date(timeIntervalSince1970: 10)
            var anonymous = old.events[0]
            anonymous.sourceEventID = nil
            old.events.append(anonymous)
            let source = root.appendingPathComponent("legacy.plist")
            try UsageCache.save(old, destinations: [source])
            _ = try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [source])
            let visible = try UsageArchive.events(at: archive)
            #expect(visible.count == 2)
            #expect(visible.reduce(0) { $0 + $1.total } == 20)
        }
    }

    @Test func caminhosDeProdutoresDiferentesNaoSaoFundidosPorContadoresIguais() throws {
        try fixture { root, archive, backup in
            var current = snapshot("id", date: 20)
            current.events[0].metadata = UsageMetadata()
            current.events[0].metadata?.sourcePath = root.appendingPathComponent("fonte-a.jsonl").path
            try UsageArchive.save(current, at: archive)
            var old = current
            old.version = 12
            old.savedAt = Date(timeIntervalSince1970: 10)
            old.events[0].sourceEventID = nil
            old.events[0].metadata?.sourcePath = root.appendingPathComponent("fonte-b.jsonl").path
            let source = root.appendingPathComponent("legacy.plist")
            try UsageCache.save(old, destinations: [source])
            _ = try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [source])
            #expect(try UsageArchive.events(at: archive).count == 2)
        }
    }

}
