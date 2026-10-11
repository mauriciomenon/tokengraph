import Foundation
import Testing
@testable import TokenGraphCore

/// Banco recriado sem uma ferramenta (carregador falhando) nao pode levar
/// junto o unico backup que ainda tinha as linhas dela.
struct BackupLossGuardTests {
    private func claude(_ id: String) -> TokenEvent {
        TokenEvent(
            date: Date(timeIntervalSince1970: 1_700_000_000), tool: .claude, model: "claude-opus-5-5",
            input: 10, output: 0, total: 10, sourceEventID: id)
    }

    private func kept(in root: URL) throws -> [URL] {
        try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasSuffix("-antes-perda.sqlite3.lzfse") }
    }

    @Test func backupComClaudeEGuardadoQuandoBancoRecriadoPerdeClaude() throws {
        let fixture = ArchiveMigrationTests()
        try fixture.fixture { root, archive, backup in
            let codex = fixture.event("codex-1")
            try UsageArchive.save(fixture.snapshot([codex, claude("claude-1")], saved: 10), at: archive)
            try UsageArchive.backup(from: archive, to: backup)
            #expect(try kept(in: root).isEmpty)

            try FileManager.default.removeItem(at: archive)
            try UsageArchive.save(fixture.snapshot([codex], saved: 20), at: archive)
            try UsageArchive.backup(from: archive, to: backup)

            let preserved = try kept(in: root)
            #expect(preserved.count == 1)
            let rows = try UsageArchive.rowsByTool(at: try restored(try #require(preserved.first), in: root))
            #expect(rows == ["codex": 1, "claude": 1])
            #expect(try UsageArchive.rowsByTool(at: backup) == ["codex": 1])
        }
    }

    @Test func backupSemPerdaSubstituiSemCopiaExtra() throws {
        let fixture = ArchiveMigrationTests()
        try fixture.fixture { root, archive, backup in
            try UsageArchive.save(fixture.snapshot([claude("a")], saved: 10), at: archive)
            try UsageArchive.backup(from: archive, to: backup)
            // Linha que sai da geracao ativa continua no banco: nao e perda.
            try UsageArchive.save(fixture.snapshot([fixture.event("b")], saved: 20), at: archive)
            try UsageArchive.backup(from: archive, to: backup)
            #expect(try kept(in: root).isEmpty)
            #expect(try UsageArchive.rowsByTool(at: backup) == ["claude": 1, "codex": 1])
        }
    }

    @Test func backupGuardaOAnteriorQuandoLinhaPassaAContarMenosSemSumir() throws {
        let fixture = ArchiveMigrationTests()
        try fixture.fixture { root, archive, backup in
            try UsageArchive.save(fixture.snapshot([claude("a"), claude("b")], saved: 10), at: archive)
            try UsageArchive.backup(from: archive, to: backup)
            #expect(try kept(in: root).isEmpty)
            // Mesma contagem de linhas, mas uma delas sai da soma das telas: `COUNT(*)` nao ve isso.
            try fixture.sql(archive, "UPDATE usage_events SET superseded_by='teste' WHERE source_event_id='b'")
            try UsageArchive.backup(from: archive, to: backup)
            let preserved = try kept(in: root)
            #expect(preserved.count == 1)
            let rows = try UsageArchive.rowsByTool(at: backup)
            #expect(rows == ["claude": 2])
        }
    }
}

private func restored(_ copy: URL, in root: URL) throws -> URL {
    let target = root.appendingPathComponent("restaurado-\(UUID().uuidString).sqlite3")
    try UsageArchive.restoreCompressedCopy(from: copy, to: target)
    return target
}
