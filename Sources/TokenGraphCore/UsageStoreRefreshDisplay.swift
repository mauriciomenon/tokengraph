import Foundation

extension UsageStore {
    func applyRefreshOutcome(_ outcome: RefreshOutcome, started: Date, retrySave: Bool) async {
        if outcome.persisted {
            diskSnapshot = outcome.snapshot
            // As telas ja tem os eventos delas (historico); o snapshot completo so volta numa recarga que
            // precise reler alguma ferramenta. Cerca de 200 MB a menos com o app aberto.
            if refreshIO.releasesSnapshotEvents, refreshIO.history != nil { diskSnapshot?.releaseEvents() }
            unpersistedSnapshot = nil
        } else if !outcome.snapshot.eventsReleased {
            // Snapshot sem eventos nao e gravacao pendente: o banco ja tem tudo (so o solto volta assim).
            unpersistedSnapshot = outcome.snapshot
        }
        if outcome.snapshot.hasValidFileRanges { cacheWasCorrupt = false }
        if preset != .custom { anchorRollingPeriod() }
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

    /// Devolve se os eventos das telas mudaram: so entao a arvore de paineis e redesenhada.
    private func updateRefreshDisplay(_ outcome: RefreshOutcome, retrySave: Bool) -> Bool {
        let dataReloaded =
            outcome.displayEvents != nil || !outcome.fromCache || events.isEmpty || (retrySave && outcome.persisted)
        let before = events
        // Recarga sem dado novo nao toca no cache dos graficos: periodo movel ja invalida ao andar
        // (`anchorRollingPeriod`), periodo fixo com os mesmos eventos da o mesmo resultado. A excecao e
        // o calendario do sistema (fuso, primeiro dia da semana): dias e horas dos graficos dependem dele.
        // O deslocamento entra na chave: a virada do horario de verao nao muda o nome do fuso.
        NSTimeZone.resetSystemTimeZone()
        let fuso = TimeZone.current
        let calendario = "\(fuso.identifier)|\(fuso.secondsFromGMT())|\(Calendar.current.firstWeekday)"
        let calendarioMudou = calendarioDoCache != nil && calendario != calendarioDoCache
        if calendario != calendarioDoCache {
            if calendarioMudou { clearAggregationCaches(keepingEventFilters: true) }
            calendarioDoCache = calendario
        }
        if dataReloaded {
            if let display = outcome.displayEvents {
                events = display
            } else if refreshIO.history == nil || events.isEmpty {
                events = outcome.snapshot.events
            }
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
        // Releitura com os mesmos eventos (gravacao refeita, historico relido sem mudanca): nada a redesenhar.
        // Fuso ou primeiro dia da semana mudou: dias e horas dos graficos mudam com os mesmos eventos.
        return calendarioMudou || (dataReloaded && !Self.sameEvents(before, events))
    }
}
