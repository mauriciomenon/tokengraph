import Foundation
import os
import Testing
@testable import TokenGraphCore

/// Backup diario fora da atualizacao: a gravacao nao faz mais o backup periodico; ele vence por idade e
/// roda agendado, uma vez por app, depois do atraso.
struct BackupScheduleTests {
    private let fixture = ArchiveMigrationTests()

    @Test func gravacaoNaoFazBackupEBackupVencePorIdade() throws {
        try fixture.fixture { root, archive, _ in
            let backup = root.appendingPathComponent("usage-backup.sqlite3")
            let event = TokenEvent(date: Date(timeIntervalSince1970: 1_700_000_000), tool: .codex, model: "m",
                                   input: 1, output: 0, total: 1, sourceEventID: "a")
            try UsageCache.saveArchive(fixture.snapshot([event], saved: 10), archiveURL: archive,
                                       backupURL: backup, sources: [])
            #expect(!FileManager.default.fileExists(atPath: backup.path))

            let now = Date()
            #expect(try UsageCache.backupIfDue(archiveURL: archive, backupURL: backup, now: now))
            #expect(FileManager.default.fileExists(atPath: backup.path))
            // Recente: nao repete.
            #expect(try !UsageCache.backupIfDue(archiveURL: archive, backupURL: backup, now: now))
            // 24 h depois, vence de novo.
            #expect(try UsageCache.backupIfDue(archiveURL: archive, backupURL: backup,
                                               now: now.addingTimeInterval(86_400 + 60)))
        }
    }

    @Test func semBancoNaoHaBackup() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        #expect(try !UsageCache.backupIfDue(archiveURL: root.appendingPathComponent("usage.sqlite3"),
                                            backupURL: root.appendingPathComponent("usage-backup.sqlite3")))
    }

    @Test @MainActor func agendamentoEsperaRodaUmaVezERegistraFalha() async throws {
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        let calls = OSAllocatedUnfairLock(initialState: 0)
        let run: @Sendable () throws -> Void = {
            calls.withLock { $0 += 1 }
            throw LoaderError.message("disco cheio")
        }
        // Duas janelas: um laco so.
        store.scheduleBackup(delay: .milliseconds(200), interval: .seconds(3600), run: run)
        store.scheduleBackup(delay: .milliseconds(200), interval: .seconds(3600), run: run)
        try await Task.sleep(for: .milliseconds(50))
        #expect(calls.withLock { $0 } == 0)  // ainda no atraso
        for _ in 0..<100 where calls.withLock({ $0 }) == 0 || store.activeErrors.isEmpty {
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(calls.withLock { $0 } == 1)
        #expect(store.activeErrors.map(\.detail) == ["Backup do historico pendente: disco cheio"])
        store.backupTask?.cancel()

        // Sucesso depois apaga o indicador.
        store.recordBackupResult(nil)
        #expect(store.activeErrors.isEmpty)
    }
}
