import Foundation

/// Backup diario do historico separado da atualizacao. Com banco grande, a copia e a conferencia
/// (integridade, eventos e totais) levavam minutos e seguravam o fim da recarga. Agora o backup comeca
/// depois de o app ficar aberto `backupDelay`, roda em segundo plano e confere a cada
/// `backupCheckInterval` se venceu (24 h). A copia segura um retrato de leitura do SQLite: uma recarga
/// gravando ao mesmo tempo nao a corrompe.
extension UsageStore {
    public static let backupDelay: Duration = .seconds(10 * 60)
    static let backupCheckInterval: Duration = .seconds(60 * 60)

    /// Idempotente: cada janela chama, um laco so por app.
    public func startBackupSchedule() {
        scheduleBackup(delay: Self.backupDelay, interval: Self.backupCheckInterval) {
            try UsageCache.backupIfDue()
        }
    }

    func scheduleBackup(
        delay: Duration, interval: Duration, run: @escaping @Sendable () throws -> Void
    ) {
        guard backupTask == nil else { return }
        backupTask = Task { [weak self] in
            do { try await Task.sleep(for: delay) } catch { return }
            while !Task.isCancelled {
                let failure = await Task.detached(priority: .utility) { () -> String? in
                    do { try run(); return nil } catch { return error.localizedDescription }
                }.value
                self?.recordBackupResult(failure)
                do { try await Task.sleep(for: interval) } catch { return }
            }
        }
    }
}
