import Foundation

extension UsageStore {
    struct DiskRefreshRequest: Sendable {
        let previous: UsageSnapshot?
        let started: Date
        let retrySave: Bool
        let reuseDisplay: Bool
        let force: Bool
        let refreshRemote: Bool
    }
    nonisolated static func readDiskRefresh(
        using refresh: UsageRefreshIO, request: DiskRefreshRequest
    ) -> RefreshOutcome {
        var result: RefreshOutcome
        do {
            let scan = try refresh.stamps(refresh.customRoots)
            result = UsageRefresh.run(
                previous: request.previous, stamps: scan.stamps,
                failedTools: scan.failedTools,
                force: request.force,
                refreshRemote: request.refreshRemote, retrySave: request.retrySave,
                now: request.started, io: refresh)
        } catch is CancellationError {
            return RefreshOutcome(
                snapshot: request.previous
                    ?? UsageSnapshot(savedAt: request.started, stamps: [:], events: []),
                fromCache: true, cancelled: true)
        } catch {
            AppLog.refresh.error("falha ao verificar fontes: \(error.localizedDescription, privacy: .public)")
            result = RefreshOutcome(
                snapshot: request.previous
                    ?? UsageSnapshot(savedAt: request.started, stamps: [:], events: []),
                fromCache: true, cacheError: "Falha ao verificar fontes: \(error.localizedDescription)",
                persisted: !request.retrySave)
        }
        guard !Task.isCancelled, !result.cancelled else {
            result.cancelled = true
            return result
        }
        includeArchiveWarnings(in: &result, using: refresh)
        if result.snapshot.statuses == nil {
            dispatchPrecondition(condition: .notOnQueue(.main))
            result.snapshot.statuses = UsageStore.makeStatuses(from: result.snapshot.events)
        }
        includeDisplayHistory(in: &result, using: refresh, request: request)
        return result
    }

    nonisolated static func includeArchiveWarnings(
        in result: inout RefreshOutcome, using refresh: UsageRefreshIO
    ) {
        do {
            let warnings = try refresh.archiveWarnings?() ?? []
            if !warnings.isEmpty {
                result.cacheError = ([result.cacheError].compactMap { $0 } + warnings).joined(separator: "\n")
            }
        } catch {
            let warning = "Falha ao ler avisos do arquivo de uso: \(error.localizedDescription)"
            result.cacheError = [result.cacheError, warning].compactMap { $0 }.joined(separator: "\n")
        }
        do {
            result.auditAlerts = try refresh.auditAlerts?() ?? []
        } catch {
            // Ler a auditoria falhou: isso sim e falha de leitura dos dados do proprio app.
            let warning = "Falha ao ler a auditoria do arquivo de uso: \(error.localizedDescription)"
            result.cacheError = [result.cacheError, warning].compactMap { $0 }.joined(separator: "\n")
        }
    }

    nonisolated static func includeDisplayHistory(
        in result: inout RefreshOutcome, using refresh: UsageRefreshIO, request: DiskRefreshRequest
    ) {
        if refresh.history == nil {
            result.displayStatuses = UsageStore.makeDisplayStatuses(
                from: result.snapshot.events, source: result.snapshot.statuses ?? [])
        }
        if let history = refresh.history,
            !result.fromCache || !request.reuseDisplay || (request.retrySave && result.persisted) {
            do {
                let display = try history(result.snapshot)
                result.displayEvents = display
                result.displayStatuses = UsageStore.makeDisplayStatuses(
                    from: display, source: result.snapshot.statuses ?? [])
            } catch {
                let message = "Falha ao ler historico: \(error.localizedDescription)"
                result.cacheError = [result.cacheError, message].compactMap { $0 }.joined(separator: "\n")
            }
        }
    }
}
