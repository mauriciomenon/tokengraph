import Foundation

extension UsageStore {
    /// Erros da recarga: ferramentas com falha e falhas do proprio app. Novos
    /// erros entram no registro circular; os atuais acendem o indicador.
    func updateErrors(_ outcome: RefreshOutcome, now: Date = Date()) {
        let other = [settingsReadError, settingsWriteError, outcome.cacheError ?? snapshotReadError, backupError]
            .compactMap { $0 }
        // Falhas e motivos da MESMA recarga: os status de exibicao sao refeitos
        // do historico e perdiam o motivo quando a leitura do historico falhava
        // ("Falha sem detalhe").
        let current = ErrorLog.entries(
            failedTools: outcome.snapshot.failedTools, statuses: outcome.snapshot.statuses ?? statuses,
            other: other, date: now) + ErrorLog.auditEntries(outcome.auditAlerts, date: now)
        errorLog.record(current, previouslyActive: activeErrors)
        activeErrors = current
        saveErrorLog()
    }

    /// "Marcar como conferido": os alertas da conferencia do banco deixam de acender o indicador.
    /// Falha de leitura continua ativa; o historico guarda tudo.
    public func acknowledgeAuditAlerts() {
        guard activeErrors.contains(where: { $0.source == ErrorLog.auditSource }) else { return }
        do {
            try UsageArchive.acknowledgeAuditAlerts(at: AppPaths.archiveFile)
            activeErrors.removeAll { $0.source == ErrorLog.auditSource }
        } catch {
            AppLog.refresh.error(
                "falha ao marcar alertas como conferidos: \(error.localizedDescription, privacy: .public)")
        }
    }

    func loadErrorLog() {
        guard let url = errorLogURL else { return }
        do {
            errorLog = try JSONDecoder().decode(ErrorLog.self, from: Data(contentsOf: url))
        } catch CocoaError.fileReadNoSuchFile {
            return
        } catch {
            AppLog.refresh.error("registro de erros ilegivel: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Resultado do backup agendado: falha nova entra no registro na hora; sucesso apaga o indicador.
    /// A mesma falha repetida nao duplica.
    func recordBackupResult(_ failure: String?, now: Date = Date()) {
        let detail = failure.map { "Backup do historico pendente: \($0)" }
        guard detail != backupError else { return }
        let previous = backupError
        backupError = detail
        activeErrors.removeAll { $0.source == "TokenGraph" && $0.detail == previous }
        let current = ErrorLog.entries(failedTools: [], statuses: [], other: detail.map { [$0] } ?? [], date: now)
        errorLog.record(current, previouslyActive: activeErrors)
        activeErrors += current
        saveErrorLog()
    }

    private func saveErrorLog() {
        guard let url = errorLogURL else { return }
        do {
            try JSONEncoder().encode(errorLog).write(to: url, options: .atomic)
        } catch {
            AppLog.refresh.error("falha ao gravar registro de erros: \(error.localizedDescription, privacy: .public)")
        }
    }
}
