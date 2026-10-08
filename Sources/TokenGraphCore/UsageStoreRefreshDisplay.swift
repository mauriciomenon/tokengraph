import Foundation

extension UsageStore {
    func applyRefreshOutcome(_ outcome: RefreshOutcome, started: Date, retrySave: Bool) async {
        if outcome.persisted {
            diskSnapshot = outcome.snapshot
            unpersistedSnapshot = nil
        } else {
            unpersistedSnapshot = outcome.snapshot
        }
        if outcome.snapshot.hasValidFileRanges { cacheWasCorrupt = false }
        if preset != .custom {
            let now = Date()
            customTo = now
            customFrom = Aggregation.range(preset: preset, from: now, to: now, now: now).lowerBound
        }
        slideCustomScalePanels()
        // A arvore de paineis so precisa ser derrubada quando os eventos foram
        // recarregados de fato; recarga leve com cache reutilizado ja atualiza
        // a UI pelos observables, e manter o redrawToken preserva foco e scroll.
        let dataReloaded = updateRefreshDisplay(outcome, retrySave: retrySave)
        updateErrors(outcome)
        loadedFromCache = outcome.fromCache
        lastDiskRead = outcome.snapshot.savedAt
        seedPanelsIfNeeded()
        recordScan(started: started, usedCache: outcome.fromCache)
        let duracao = String(format: "%.1f", lastScanDuration ?? 0)
        AppLog.refresh.notice(
            """
            recarga concluida: duracao \(duracao, privacy: .public)s, \
            cache=\(outcome.fromCache ? "sim" : "nao", privacy: .public), \
            eventos=\(outcome.snapshot.events.count, privacy: .public)
            """)
        if dataReloaded { redraw() }
        // Skills entram no mesmo ciclo: abrir, Atualizar dados e a recarga de
        // fundo releem as fontes (cada banco com stamp proprio, entao sem
        // mudanca a leitura e barata).
        await ensureSkillEvents(force: true)
    }

    private func updateRefreshDisplay(_ outcome: RefreshOutcome, retrySave: Bool) -> Bool {
        let dataReloaded =
            outcome.displayEvents != nil || !outcome.fromCache || events.isEmpty || (retrySave && outcome.persisted)
        if dataReloaded {
            if let display = outcome.displayEvents {
                events = display
            } else if refreshIO.history == nil || events.isEmpty {
                events = outcome.snapshot.events
            }
        } else {
            clearAggregationCaches(keepingEventFilters: true)
        }
        snapshotDisplayEvents = events
        if refreshIO.history == nil || outcome.displayEvents != nil {
            snapshotReadError = nil
        } else if dataReloaded || snapshotReadError != nil {
            snapshotReadError = outcome.cacheError ?? snapshotReadError
        }
        if let error = outcome.cacheError {
            AppLog.refresh.notice("recarga com aviso: \(error, privacy: .public)")
        }
        let errors = [settingsReadError, settingsWriteError, outcome.cacheError ?? snapshotReadError].compactMap { $0 }
        lastError = errors.isEmpty ? nil : errors.joined(separator: "\n")
        if let display = outcome.displayStatuses {
            statuses = display
        } else if refreshIO.history == nil {
            statuses = (outcome.snapshot.statuses ?? []).uniqueByTool()
        }
        snapshotDisplayStatuses = statuses
        return dataReloaded
    }
}
