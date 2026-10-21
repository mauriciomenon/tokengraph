import Foundation
import SQLite3
import Testing
@testable import TokenGraphCore

struct SkillSourceIntegrityTests {
    private func fixture(_ body: (URL) throws -> Void) throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("tg-skill-source-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer {
            do { try FileManager.default.removeItem(at: root) } catch {
                Issue.record("Falha ao limpar fixture de skills: \(error)")
            }
        }
        try body(root)
    }

    @Test func carimboDistingueArquivoAlteradoAbaixoDoMaximoEMesmoTamanho() throws {
        try fixture { root in
            let first = root.appendingPathComponent("a.db")
            let second = root.appendingPathComponent("b.db")
            try Data("aa".utf8).write(to: first)
            try Data("bb".utf8).write(to: second)
            try FileManager.default.setAttributes(
                [.modificationDate: Date(timeIntervalSince1970: 1)], ofItemAtPath: first.path)
            try FileManager.default.setAttributes(
                [.modificationDate: Date(timeIntervalSince1970: 10)], ofItemAtPath: second.path)
            let before = try SkillUsageLoader.stamp(for: [first, second])
            try FileManager.default.setAttributes(
                [.modificationDate: Date(timeIntervalSince1970: 2)], ofItemAtPath: first.path)
            #expect(try SkillUsageLoader.stamp(for: [first, second]) != before)
            let alias = root.appendingPathComponent("alias.db")
            try Data("aa".utf8).write(to: alias)
            try FileManager.default.setAttributes(
                [.modificationDate: Date(timeIntervalSince1970: 1)], ofItemAtPath: alias.path)
            #expect(try SkillUsageLoader.stamp(for: [alias, second]) != before)
            let stable = try SkillUsageLoader.stamp(for: [first, second])
            try Data("cc".utf8).write(to: first)
            try FileManager.default.setAttributes(
                [.modificationDate: Date(timeIntervalSince1970: 2)], ofItemAtPath: first.path)
            #expect(try SkillUsageLoader.stamp(for: [first, second]) != stable)
        }
    }

    @Test func falhaDeModeloPreservaEventosECarimboEPodeRecuperar() throws {
        try fixture { root in
            let database = root.appendingPathComponent("history.db")
            var connection: OpaquePointer?
            #expect(sqlite3_open(database.path, &connection) == SQLITE_OK)
            defer { sqlite3_close(connection) }
            #expect(
                sqlite3_exec(
                    connection,
                    "CREATE TABLE history(created_at REAL, skill_name TEXT, thread_id TEXT); "
                        + "INSERT INTO history VALUES(1700000000,'review','t1')", nil, nil, nil) == SQLITE_OK)
            let old = SkillEvent(
                skill: "review", model: "modelo-antigo",
                date: Date(timeIntervalSince1970: 1_700_000_000), tool: "fixture")
            let cacheURL = root.appendingPathComponent("skills.json")
            let cache = SkillUsageLoader.SkillCache(
                regra: SkillUsageLoader.currentRule, stamps: [:], stamp: nil, events: [old])
            let bytes = try JSONEncoder().encode(cache)
            try bytes.write(to: cacheURL)
            var source = SkillUsageLoader.DatabaseSource(
                id: "fixture", tool: "fixture", databases: [database],
                query: "SELECT created_at, skill_name, thread_id FROM history",
                modelLookup: { throw LoaderError.message("modelo temporariamente indisponivel") })
            #expect(try SkillUsageLoader.load(cacheURL: cacheURL, sources: [source]) == [old])
            #expect(try Data(contentsOf: cacheURL) == bytes)
            source.modelLookup = { ["t1": "modelo-novo"] }
            let recovered = try SkillUsageLoader.load(cacheURL: cacheURL, sources: [source])
            #expect(recovered.count == 1)
            #expect(recovered.first?.model == "modelo-novo")
            source.databases = [root.appendingPathComponent("removido.db")]
            #expect(try SkillUsageLoader.load(cacheURL: cacheURL, sources: [source]) == recovered)
        }
    }

    @Test func leituraDeModelosNaoOcultaBancoCorrompido() throws {
        try fixture { root in
            let database = root.appendingPathComponent("state.db")
            try Data("banco invalido".utf8).write(to: database)
            #expect(throws: SQLiteError.self) { try SkillUsageLoader.threadModels(in: database) }
        }
    }

    @Test func cacheIlegivelNaoERegravadoComoVazio() throws {
        try fixture { root in
            let cache = root.appendingPathComponent("skills.json")
            let original = Data("cache incompleto".utf8)
            try original.write(to: cache)
            #expect(throws: (any Error).self) {
                try SkillUsageLoader.load(cacheURL: cache, sources: [])
            }
            #expect(try Data(contentsOf: cache) == original)
        }
    }

    @Test func metadadoAusenteNaoApagaModeloHistoricoDaMesmaInvocacao() {
        let old = SkillEvent(
            skill: "review", model: "modelo-conhecido",
            date: Date(timeIntervalSince1970: 1_700_000_000), tool: "fixture")
        let incomplete = SkillEvent(skill: old.skill, model: "", date: old.date, tool: old.tool)
        #expect(SkillUsageLoader.merged(previous: [old], incoming: [incomplete], tool: old.tool) == [old])
    }
}
