import Foundation

extension UsageStore {
    /// Erros da recarga: ferramentas com falha e falhas do proprio app. Novos
    /// erros entram no registro circular; os atuais acendem o indicador.
    func updateErrors(_ outcome: RefreshOutcome, now: Date = Date()) {
        let other = [settingsReadError, settingsWriteError, outcome.cacheError ?? snapshotReadError].compactMap { $0 }
        let current = ErrorLog.entries(
            failedTools: outcome.snapshot.failedTools, statuses: statuses, other: other, date: now)
        errorLog.record(current, previouslyActive: activeErrors)
        activeErrors = current
        saveErrorLog()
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

    private func saveErrorLog() {
        guard let url = errorLogURL else { return }
        do {
            try JSONEncoder().encode(errorLog).write(to: url, options: .atomic)
        } catch {
            AppLog.refresh.error("falha ao gravar registro de erros: \(error.localizedDescription, privacy: .public)")
        }
    }
}
