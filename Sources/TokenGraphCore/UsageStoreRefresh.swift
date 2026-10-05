import Foundation

extension UsageStore {
    public func startBackgroundRefresh() {
        guard bootstrapTask == nil, !isRefreshingDisk else { return }
        bootstrapTask = Task {
            await bootstrap()
            bootstrapTask = nil
        }
    }

    public func cancelRefresh() {
        refreshCancellationRequested = true
        cancelSnapshotLoad?()
        pendingForcedRefresh = false
        pendingRemoteRefresh = false
        bootstrapTask?.cancel()
        refreshTask?.cancel()
        skillLoadTask?.cancel()
    }

    public func bootstrap() async {
        guard !isRefreshingDisk else { return }
        refreshCancellationRequested = false
        isRefreshingDisk = true
        defer { finishRefresh() }
        async let detection: Void = refreshToolDetection()
        await loadSnapshotIfNeeded()
        guard !Task.isCancelled, !refreshCancellationRequested else { return }
        if let cache = diskSnapshot {
            if let display = snapshotDisplayEvents { events = display }
            else if refreshIO.history == nil || events.isEmpty { events = cache.events }
            statuses = snapshotDisplayStatuses ?? (cache.statuses ?? []).uniqueByTool()
            loadedFromCache = true
            lastDiskRead = cache.savedAt
            seedPanelsIfNeeded()
        }
        // Cache corrompido (status repetido) e reparado com releitura completa.
        await performRefresh(force: cacheWasCorrupt, refreshRemote: false)
        await detection
        guard !Task.isCancelled, !refreshCancellationRequested else { return }
        seedPanelsIfNeeded()
        await drainRefreshQueue()
    }

    private func loadSnapshotIfNeeded() async {
        guard !didLoadSnapshot else { return }
        let refresh = refreshIO
        let task = Task.detached(priority: .userInitiated) {
            let cached: UsageSnapshot?
            do { cached = try refresh.loadCache() }
            catch {
                return (nil as UsageSnapshot?, nil as [TokenEvent]?,
                        Optional("Falha ao carregar arquivo de uso: \(error.localizedDescription)"), nil as [ToolStatus]?, false)
            }
            guard var snapshot = cached else {
                return (nil as UsageSnapshot?, nil as [TokenEvent]?, nil as String?, nil as [ToolStatus]?, true)
            }
            if snapshot.statuses == nil {
                dispatchPrecondition(condition: .notOnQueue(.main))
                snapshot.statuses = UsageStore.makeStatuses(from: snapshot.events)
            }
            do {
                let display = try refresh.history?(snapshot)
                let statuses = display.map { UsageStore.makeDisplayStatuses(from: $0, source: snapshot.statuses ?? []) }
                return (snapshot, display, nil as String?, statuses, true)
            } catch {
                return (snapshot, nil as [TokenEvent]?, "Falha ao ler historico: \(error.localizedDescription)", nil as [ToolStatus]?, true)
            }
        }
        cancelSnapshotLoad = { task.cancel() }
        defer { cancelSnapshotLoad = nil }
        let loaded = await withTaskCancellationHandler {
            await task.value
        } onCancel: {
            task.cancel()
        }
        guard !Task.isCancelled, !refreshCancellationRequested else { return }
        diskSnapshot = loaded.0
        snapshotDisplayEvents = loaded.1
        snapshotReadError = loaded.2
        snapshotDisplayStatuses = loaded.3
        if let error = loaded.2 {
            lastError = error
            AppLog.refresh.error("\(error, privacy: .public)")
        }
        if var snapshot = diskSnapshot {
            let stored = snapshot.statuses ?? []
            let unique = stored.uniqueByTool()
            if unique.count != stored.count {
                cacheWasCorrupt = true
                AppLog.refresh.warning("cache com \(stored.count - unique.count, privacy: .public) status repetidos; releitura completa")
            }
            snapshot.statuses = unique
            diskSnapshot = snapshot
        }
        didLoadSnapshot = loaded.4
    }

    public func refreshFromDisk(force: Bool, refreshRemote: Bool = false) async {
        guard !isRefreshingDisk else {
            pendingForcedRefresh = pendingForcedRefresh || force
            pendingRemoteRefresh = pendingRemoteRefresh || refreshRemote
            return
        }
        guard !Task.isCancelled else { return }
        refreshCancellationRequested = false
        isRefreshingDisk = true
        defer { finishRefresh() }
        let firstForce = force || pendingForcedRefresh
        let firstRemote = refreshRemote || pendingRemoteRefresh
        pendingForcedRefresh = false
        pendingRemoteRefresh = false
        await runRefresh(force: firstForce, refreshRemote: firstRemote)
        await drainRefreshQueue()
    }

    private func drainRefreshQueue() async {
        while (pendingForcedRefresh || pendingRemoteRefresh), !Task.isCancelled, !refreshCancellationRequested {
            let force = pendingForcedRefresh
            let remote = pendingRemoteRefresh
            pendingForcedRefresh = false
            pendingRemoteRefresh = false
            await runRefresh(force: force, refreshRemote: remote)
        }
    }

    private func finishRefresh() {
        isRefreshingDisk = false
        refreshTask = nil
        if Task.isCancelled || refreshCancellationRequested {
            pendingForcedRefresh = false
            pendingRemoteRefresh = false
        }
    }

    private func runRefresh(force: Bool, refreshRemote: Bool) async {
        if let beforeRun = refreshIO.beforeRun { await beforeRun() }
        guard !Task.isCancelled, !refreshCancellationRequested else { return }
        // A varredura de programas custa centenas de stats: roda na abertura,
        // em recarga forcada, depois de mudar fontes customizadas e no botao de
        // Settings. Recargas leves reutilizam a ultima deteccao.
        let shouldDetect = force || pendingDetectionRefresh || toolDetections.isEmpty
        async let detection: Void = detectIfNeeded(shouldDetect)
        await loadSnapshotIfNeeded()
        guard !Task.isCancelled, !refreshCancellationRequested else { return }
        await performRefresh(force: force, refreshRemote: refreshRemote)
        await detection
        guard !Task.isCancelled, !refreshCancellationRequested else { return }
        // A deteccao roda em paralelo com a recarga e pode terminar depois do
        // seed de paineis; ferramenta descoberta agora entra nos paineis ainda
        // nesta passada.
        seedPanelsIfNeeded()
    }

    /// Varredura manual de instalacoes: procura programas e pastas de dados
    /// das ferramentas suportadas agora, mesmo em recarga leve, e recarrega as
    /// fontes por stamps. Nao consulta API remota: e uma varredura local.
    public func scanForTools() async {
        // A deteccao entra no passe com force: se houver recarga em andamento, a
        // fila de um pedido forcado garante que ela rode em seguida, em vez de
        // ficar so no flag e esperar o proximo ciclo (10 min ou mais).
        pendingForcedRefresh = true
        pendingDetectionRefresh = true
        await refreshFromDisk(force: false, refreshRemote: false)
    }

    /// Varredura agressiva por fontes de uso no sistema (home, Application
    /// Support e raizes XDG), incluindo pastas de ferramentas desinstaladas.
    /// So nomes de arquivos: nao le conteudo. Resultado fica na janela
    /// Ferramentas para o usuario decidir o que adicionar como origem.
    public func runDeepScan() async {
        guard !isDeepScanning else { return }
        isDeepScanning = true
        defer { isDeepScanning = false }
        let findings = await Task.detached(priority: .userInitiated) { UsageDeepScan.scan() }.value
        deepScanFindings = findings
        AppLog.refresh.notice(
            "varredura profunda concluida: \(findings.count, privacy: .public) fontes candidatas")
    }

    private func detectIfNeeded(_ shouldDetect: Bool) async {
        guard shouldDetect else { return }
        await refreshToolDetection()
    }

    private func performRefresh(force: Bool, refreshRemote: Bool) async {
        // Uma leitura recusada protege o arquivo; o proximo pedido tenta novamente.
        guard didLoadSnapshot else { return }
        let settingsErrors = [settingsReadError, settingsWriteError].compactMap { $0 }
        lastError = settingsErrors.isEmpty ? nil : settingsErrors.joined(separator: "\n")
        let started = Date()
        let previous = unpersistedSnapshot ?? diskSnapshot
        let retrySave = unpersistedSnapshot != nil
        let reuseDisplay = !events.isEmpty && snapshotReadError == nil
        var refresh = refreshIO
        refresh.customRoots = customRootsByTool
        let task = Task.detached(priority: .userInitiated) {
            var result: RefreshOutcome
            do {
                let scan = try refresh.stamps(refresh.customRoots)
                result = UsageRefresh.run(previous: previous, stamps: scan.stamps,
                                          failedTools: scan.failedTools,
                                          force: force,
                                          refreshRemote: refreshRemote, retrySave: retrySave,
                                          now: started, io: refresh)
            } catch is CancellationError {
                return RefreshOutcome(
                    snapshot: previous ?? UsageSnapshot(savedAt: started, stamps: [:], events: []),
                    fromCache: true, cancelled: true)
            } catch {
                AppLog.refresh.error("falha ao verificar fontes: \(error.localizedDescription, privacy: .public)")
                result = RefreshOutcome(snapshot: previous ?? UsageSnapshot(savedAt: started, stamps: [:], events: []),
                    fromCache: true, cacheError: "Falha ao verificar fontes: \(error.localizedDescription)",
                    persisted: !retrySave)
            }
            guard !Task.isCancelled, !result.cancelled else {
                result.cancelled = true
                return result
            }
            do {
                let warnings = try refresh.archiveWarnings?() ?? []
                if !warnings.isEmpty {
                    result.cacheError = ([result.cacheError].compactMap { $0 } + warnings).joined(separator: "\n")
                }
            } catch {
                let warning = "Falha ao ler avisos do arquivo de uso: \(error.localizedDescription)"
                result.cacheError = [result.cacheError, warning].compactMap { $0 }.joined(separator: "\n")
            }
            if result.snapshot.statuses == nil {
                dispatchPrecondition(condition: .notOnQueue(.main))
                result.snapshot.statuses = UsageStore.makeStatuses(from: result.snapshot.events)
            }
            if let history = refresh.history,
               !result.fromCache || !reuseDisplay || (retrySave && result.persisted) {
                do {
                    let display = try history(result.snapshot)
                    result.displayEvents = display
                    result.displayStatuses = UsageStore.makeDisplayStatuses(
                        from: display, source: result.snapshot.statuses ?? [])
                }
                catch {
                    let message = "Falha ao ler historico: \(error.localizedDescription)"
                    result.cacheError = [result.cacheError, message].compactMap { $0 }.joined(separator: "\n")
                }
            }
            return result
        }
        refreshTask = task
        if Task.isCancelled || refreshCancellationRequested { task.cancel() }
        let outcome = await withTaskCancellationHandler {
            await task.value
        } onCancel: {
            task.cancel()
        }
        refreshTask = nil
        guard !Task.isCancelled, !refreshCancellationRequested, !outcome.cancelled else { return }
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
        let dataReloaded = !outcome.fromCache || events.isEmpty || (retrySave && outcome.persisted)
        if dataReloaded {
            if let display = outcome.displayEvents { events = display }
            else if refreshIO.history == nil || events.isEmpty { events = outcome.snapshot.events }
        } else {
            clearAggregationCaches()
        }
        snapshotDisplayEvents = events
        snapshotReadError = refreshIO.history != nil && dataReloaded && outcome.displayEvents == nil
            ? outcome.cacheError : nil
        if let error = outcome.cacheError {
            AppLog.refresh.notice("recarga com aviso: \(error, privacy: .public)")
        }
        let errors = [settingsReadError, settingsWriteError, outcome.cacheError].compactMap { $0 }
        lastError = errors.isEmpty ? nil : errors.joined(separator: "\n")
        if let display = outcome.displayStatuses { statuses = display }
        else if refreshIO.history == nil { statuses = (outcome.snapshot.statuses ?? []).uniqueByTool() }
        snapshotDisplayStatuses = statuses
        loadedFromCache = outcome.fromCache
        lastDiskRead = outcome.snapshot.savedAt
        seedPanelsIfNeeded()
        recordScan(started: started, usedCache: outcome.fromCache)
        let duracao = String(format: "%.1f", lastScanDuration ?? 0)
        AppLog.refresh.notice(
            "recarga concluida: duracao \(duracao, privacy: .public)s, cache=\(outcome.fromCache ? "sim" : "nao", privacy: .public), eventos=\(outcome.snapshot.events.count, privacy: .public)")
        if dataReloaded { redraw() }
        // Skills entram no mesmo ciclo: abrir, Atualizar dados e a recarga de
        // fundo releem as fontes (cada banco com stamp proprio, entao sem
        // mudanca a leitura e barata).
        await ensureSkillEvents(force: true)
    }

    private func recordScan(started: Date, usedCache: Bool) {
        lastScanDuration = Date().timeIntervalSince(started)
        lastScanUsedCache = usedCache
        cacheByteCount = refreshIO.size()
    }

    nonisolated static func makeDisplayStatuses(from events: [TokenEvent], source: [ToolStatus]) -> [ToolStatus] {
        let sources = Dictionary(source.uniqueByTool().map { ($0.tool, $0) }, uniquingKeysWith: { first, _ in first })
        return makeStatuses(from: events).map { status in
            var display = status
            if let current = sources[status.tool] {
                display.available = display.available || current.available
                display.warning = [display.warning, current.warning].compactMap { $0 }.joined(separator: "\n")
                if display.warning?.isEmpty == true { display.warning = nil }
                display.detail = current.detail
            }
            return display
        }
    }

    nonisolated static func makeStatuses(from events: [TokenEvent]) -> [ToolStatus] {
        var byTool: [ToolID: ToolStatus] = [:]
        for event in events {
            var current = byTool[event.tool] ?? ToolStatus(tool: event.tool, available: true, eventCount: 0)
            current.eventCount += 1
            let input = current.input.addingReportingOverflow(event.input)
            let output = current.output.addingReportingOverflow(event.output)
            let total = current.total.addingReportingOverflow(event.total)
            current.input = input.overflow ? Int.max : input.partialValue
            current.output = output.overflow ? Int.max : output.partialValue
            current.total = total.overflow ? Int.max : total.partialValue
            if input.overflow || output.overflow || total.overflow {
                current.warning = "Soma de contadores excede o limite numerico."
                AppLog.refresh.error("soma de contadores fora do limite: \(event.tool.rawValue, privacy: .public)")
            }
            byTool[event.tool] = current
        }
        return ToolID.allCases.map { tool in
            let aggregate = byTool[tool] ?? ToolStatus(tool: tool, available: false, eventCount: 0)
            return ToolStatus(
                tool: tool,
                available: aggregate.eventCount > 0 || tool.isPresentOnDisk,
                eventCount: aggregate.eventCount,
                input: aggregate.input,
                output: aggregate.output,
                total: aggregate.total,
                warning: aggregate.warning
            )
        }
    }
}
