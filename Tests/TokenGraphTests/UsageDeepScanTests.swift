import Foundation
import Testing
@testable import TokenGraphCore

struct UsageDeepScanTests {
    @Test func varreduraEncontraAssinaturasConhecidasEDesconhecidas() throws {
        let base = FileManager.default.temporaryDirectory
            .appendingPathComponent("tokengraph-deepscan-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: base) }
        let home = base.appendingPathComponent("home", isDirectory: true).resolvingSymlinksInPath()
        @discardableResult
        func dir(_ path: String) throws -> URL {
            let url = home.appendingPathComponent(path, isDirectory: true)
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
            return url
        }
        func file(_ path: String) throws {
            let url = home.appendingPathComponent(path)
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data("{}".utf8).write(to: url)
        }
        // Conhecidas: banco do mimo no XDG, ledger do dsh na home, registro do
        // qwen; desconhecida: spend-ledger em App Support.
        try dir(".local/share/mimocode")
        try file(".local/share/mimocode/mimocode.db")
        try dir(".dsh/dsh-usage")
        try file(".qwen/usage_record.jsonl")
        try file("Library/Application Support/Coisa/spend-ledger-owner.sqlite")
        // Profundidade maior que o limite da home nao e alcançada.
        try file(".muito/profundo/nao/alcanca/usage.db")
        // contentsOfDirectory devolve caminhos com /private: compara por sufixo.
        let findings = UsageDeepScan.scan(home: home)
        let paths = Set(findings.map(\.path))
        #expect(paths.contains { $0.hasSuffix(".local/share/mimocode/mimocode.db") })
        #expect(findings.first { $0.path.hasSuffix("mimocode.db") }?.tool == .mimo)
        #expect(paths.contains { $0.hasSuffix(".dsh/dsh-usage") })
        #expect(findings.first { $0.path.hasSuffix("dsh-usage") }?.tool == .dsh)
        #expect(findings.first { $0.path.hasSuffix("usage_record.jsonl") }?.tool == .qwen)
        #expect(findings.first { $0.path.hasSuffix("spend-ledger-owner.sqlite") }?.tool == nil)
        #expect(!paths.contains { $0.contains("nao/alcanca") })
    }

    @Test func varreduraEmHomeVaziaNaoAchaNada() throws {
        let base = FileManager.default.temporaryDirectory
            .appendingPathComponent("tokengraph-deepscan-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: base) }
        #expect(UsageDeepScan.scan(home: base).isEmpty)
    }
}
