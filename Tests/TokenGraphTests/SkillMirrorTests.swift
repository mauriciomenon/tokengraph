import Foundation
import Testing
@testable import TokenGraphCore

/// O cache de skills tem copia no historico SQLite: entra no backup do banco e
/// volta quando o JSON some ou corrompe.
struct SkillMirrorTests {
    private func fixture(_ body: (URL) throws -> Void) throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try body(root)
    }

    private let evento = SkillEvent(skill: "review", model: "gpt-6-sol",
                                    date: Date(timeIntervalSince1970: 1_790_000_000), tool: "codex")

    private func gravarCache(_ url: URL) throws {
        let cache = SkillUsageLoader.SkillCache(
            regra: SkillUsageLoader.currentRule, stamps: [:], stamp: nil, events: [evento])
        try JSONEncoder().encode(cache).write(to: url)
    }

    @Test func primeiraCargaCopiaEJsonPerdidoVoltaDoBanco() throws {
        try fixture { root in
            let banco = root.appendingPathComponent("usage.sqlite3")
            try UsageArchive.save(UsageSnapshot(savedAt: Date(), stamps: [:], events: []), at: banco)
            let json = root.appendingPathComponent("skills.json")
            try gravarCache(json)

            #expect(try !UsageArchive.hasSkillMirror(at: banco))
            #expect(try SkillUsageLoader.load(cacheURL: json, sources: [], mirror: banco) == [evento])
            #expect(try UsageArchive.skillMirror(at: banco) != nil)
            #expect(try UsageArchive.hasSkillMirror(at: banco))

            try FileManager.default.removeItem(at: json)
            #expect(try SkillUsageLoader.load(cacheURL: json, sources: [], mirror: banco) == [evento])

            try Data("corrompido".utf8).write(to: json)
            #expect(try SkillUsageLoader.load(cacheURL: json, sources: [], mirror: banco) == [evento])
        }
    }

    @Test func semHistoricoNaoCriaBancoSoParaSkills() throws {
        try fixture { root in
            let banco = root.appendingPathComponent("usage.sqlite3")
            let json = root.appendingPathComponent("skills.json")
            try gravarCache(json)
            #expect(try SkillUsageLoader.load(cacheURL: json, sources: [], mirror: banco) == [evento])
            #expect(!FileManager.default.fileExists(atPath: banco.path))
        }
    }

    @Test func backupDoHistoricoLevaAsSkills() throws {
        try fixture { root in
            let banco = root.appendingPathComponent("usage.sqlite3")
            let copia = root.appendingPathComponent("backup.sqlite3")
            try UsageArchive.save(UsageSnapshot(savedAt: Date(), stamps: [:], events: []), at: banco)
            try UsageArchive.saveSkillMirror(Data("{\"x\":1}".utf8), at: banco)
            try UsageArchive.backup(from: banco, to: copia)
            #expect(try UsageArchive.skillMirror(at: copia) == Data("{\"x\":1}".utf8))
        }
    }
}
