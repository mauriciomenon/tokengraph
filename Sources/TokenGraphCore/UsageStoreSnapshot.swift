import Foundation

extension UsageStore {
    struct SnapshotRead: Sendable {
        var snapshot: UsageSnapshot?
        var events: [TokenEvent]?
        var error: String?
        var statuses: [ToolStatus]?
        var completed: Bool
    }

    func loadSnapshotIfNeeded() async {
        guard !didLoadSnapshot else { return }
        let refresh = refreshIO
        let task = Task.detached(priority: .userInitiated) {
            UsageStore.readSnapshot(using: refresh)
        }
        cancelSnapshotLoad = { task.cancel() }
        defer { cancelSnapshotLoad = nil }
        let loaded = await withTaskCancellationHandler {
            await task.value
        } onCancel: {
            task.cancel()
        }
        guard !Task.isCancelled, !refreshCancellationRequested else { return }
        diskSnapshot = loaded.snapshot
        snapshotDisplayEvents = loaded.events
        snapshotReadError = loaded.error
        snapshotDisplayStatuses = loaded.statuses
        if let error = loaded.error {
            lastError = error
            AppLog.refresh.error("\(error, privacy: .public)")
        }
        if var snapshot = diskSnapshot {
            let stored = snapshot.statuses ?? []
            let unique = stored.uniqueByTool()
            if unique.count != stored.count {
                cacheWasCorrupt = true
                AppLog.refresh.warning(
                    """
                    cache com \(stored.count - unique.count, privacy: .public) status repetidos; \
                    releitura completa
                    """)
            }
            snapshot.statuses = unique
            diskSnapshot = snapshot
        }
        didLoadSnapshot = loaded.completed
    }

    nonisolated static func readSnapshot(using refresh: UsageRefreshIO) -> SnapshotRead {
        let cached: UsageSnapshot?
        let clock = ContinuousClock()
        let started = clock.now
        defer { AppLog.refresh.notice("abertura: leitura do banco concluida em \(started.duration(to: clock.now), privacy: .public)") }
        do { cached = try refresh.loadCache() } catch {
            return SnapshotRead(
                error: "Falha ao carregar arquivo de uso: \(error.localizedDescription)", completed: false)
        }
        AppLog.refresh.notice("abertura: snapshot carregado em \(started.duration(to: clock.now), privacy: .public)")
        guard var snapshot = cached else {
            return SnapshotRead(completed: true)
        }
        if snapshot.statuses == nil {
            dispatchPrecondition(condition: .notOnQueue(.main))
            snapshot.statuses = UsageStore.makeStatuses(from: snapshot.events)
        }
        do {
            let display = try refresh.history?(snapshot)
            let statuses = UsageStore.makeDisplayStatuses(
                from: display ?? snapshot.events, source: snapshot.statuses ?? [])
            return SnapshotRead(snapshot: snapshot, events: display, statuses: statuses, completed: true)
        } catch {
            return SnapshotRead(
                snapshot: snapshot,
                error: "Falha ao ler historico: \(error.localizedDescription)",
                statuses: UsageStore.makeDisplayStatuses(from: snapshot.events, source: snapshot.statuses ?? []),
                completed: true)
        }
    }
}
