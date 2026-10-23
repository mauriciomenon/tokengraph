import Foundation
import os
import Testing
@testable import TokenGraphCore

/// Banco recriado sem uma ferramenta (carregador falhando) nao pode levar
/// junto o unico backup que ainda tinha as linhas dela.
/// `testDestinationReadError` e `validateQuickCheckCount` sao locais da tarefa: cada teste so afeta e
/// conta os proprios backups, mesmo com as suites rodando em paralelo.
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

    @Test func backupSobreDestinoValidoNaoRodaQuickCheckDoDestino() throws {
        let fixture = ArchiveMigrationTests()
        try fixture.fixture { _, archive, backup in
            try UsageArchive.save(fixture.snapshot([fixture.event("a")], saved: 10), at: archive)
            try UsageArchive.backup(from: archive, to: backup)
            try UsageArchive.save(
                fixture.snapshot([fixture.event("a"), fixture.event("b")], saved: 20), at: archive)
            let checks = OSAllocatedUnfairLock(initialState: 0)
            try UsageArchive.$validateQuickCheckCount.withValue(checks) {
                try UsageArchive.backup(from: archive, to: backup)
            }
            // So a copia temporaria nova; o destino antigo nao passa por quick_check.
            #expect(checks.withLock { $0 } == 1)
            #expect(try UsageArchive.rowsByTool(at: backup) == ["codex": 2])
        }
    }

    @Test func backupSobreDestinoCorrompidoPreservaOAnterior() throws {
        let fixture = ArchiveMigrationTests()
        try fixture.fixture { root, archive, backup in
            try UsageArchive.save(fixture.snapshot([fixture.event("a")], saved: 10), at: archive)
            try Data("backup corrompido".utf8).write(to: backup)
            try UsageArchive.backup(from: archive, to: backup)
            let preserved = try FileManager.default.contentsOfDirectory(
                at: root, includingPropertiesForKeys: nil
            )
            .filter { $0.lastPathComponent.hasPrefix("backup.sqlite3.corrupt-") }
            #expect(preserved.count == 1)
            #expect(try UsageArchive.rowsByTool(at: backup) == ["codex": 1])
        }
    }

    /// Destino que falha em rowsByTool/activeTotals (corrupcao) mas passa em probeReadable:
    /// o antigo e preservado ao lado (.corrupt) e o novo publicado.
    @Test func backupComDestinoIlegivelNaSondaBarataAindaPreserva() throws {
        let fixture = ArchiveMigrationTests()
        try fixture.fixture { root, archive, backup in
            try UsageArchive.save(fixture.snapshot([fixture.event("a")], saved: 10), at: archive)
            try UsageArchive.backup(from: archive, to: backup)
            // Destino real ainda abre na sonda barata.
            try UsageArchive.probeReadable(at: backup)
            try UsageArchive.save(
                fixture.snapshot([fixture.event("a"), fixture.event("b")], saved: 20), at: archive)
            try UsageArchive.$testDestinationReadError.withValue(
                UsageArchive.Failure.corrupt("pagina interna ilegivel (teste)")
            ) {
                try UsageArchive.backup(from: archive, to: backup)
            }
            let preserved = try FileManager.default.contentsOfDirectory(
                at: root, includingPropertiesForKeys: nil
            )
            .filter { $0.lastPathComponent.hasPrefix("backup.sqlite3.corrupt-") }
            #expect(preserved.count == 1)
            #expect(try UsageArchive.rowsByTool(at: backup) == ["codex": 2])
        }
    }
}

private func restored(_ copy: URL, in root: URL) throws -> URL {
    let target = root.appendingPathComponent("restaurado-\(UUID().uuidString).sqlite3")
    try UsageArchive.restoreCompressedCopy(from: copy, to: target)
    return target
}

/// O app guarda um numero limitado de copias comprimidas e so apaga as que ele mesmo criou.
struct BackupCopyRetentionTests {
    @Test func copiasAntigasAlemDoLimiteSaemEOutrosArquivosFicam() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("tg-retencao-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        func touch(_ name: String) throws { try Data("x".utf8).write(to: root.appendingPathComponent(name)) }
        let weekly = (1...10).map { "usage-backup-semana-2026-W\(String(format: "%02d", $0)).sqlite3.lzfse" }
        let loss = (1...6).map { "usage-backup-2026-10-0\($0)T120000-ab\($0)c-antes-perda.sqlite3.lzfse" }
        let others = ["usage-backup.sqlite3", "outro-semana-2026-W01.sqlite3.lzfse", "usage-backup-semana-2026-W01.sqlite3.lzfse.parcial",
                      "usage-backup-semana-2026-W02.sqlite3"]
        for name in weekly + loss + others { try touch(name) }
        UsageArchive.pruneOldCopies(in: root, base: "usage-backup")
        let remaining = Set(try FileManager.default.contentsOfDirectory(atPath: root.path))
        #expect(Set(weekly.suffix(UsageArchive.keptWeeklyCopies)).isSubset(of: remaining))
        #expect(Set(weekly.prefix(2)).isDisjoint(with: remaining))
        #expect(Set(loss.suffix(UsageArchive.keptLossCopies)).isSubset(of: remaining))
        #expect(Set(loss.prefix(2)).isDisjoint(with: remaining))
        #expect(Set(others).isSubset(of: remaining))
    }
}
