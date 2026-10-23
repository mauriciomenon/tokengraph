import Foundation

extension UsageStore {
    public func startBackgroundRefresh() {
        // Cada janela nova chama isto. Abertura concluida nao se repete: a janela nova so recarrega se a
        // ultima recarga ja passou do intervalo automatico (reabrir depois de horas sem janela).
        // Com a atualizacao automatica desligada, janela nova nao recarrega (o usuario usa Atualizar dados).
        // Gravacao pendente (falhou antes) e retentada mesmo assim, como a abertura fazia.
        if didBootstrap {
            if unpersistedSnapshot != nil {
                Task { await refreshFromDisk(force: false) }
            } else if effectiveAutoRefreshMinutes != nil {
                Task { await runAutoRefresh() }
            }
            return
        }
        guard bootstrapTask == nil, !isRefreshingDisk else { return }
        bootstrapTask = Task {
            await bootstrap()
            // Falha ou cancelamento na carga do historico: a proxima janela tenta a abertura de novo.
            // O intervalo conta do fim da abertura, que pode levar minutos.
            if !Task.isCancelled, !refreshCancellationRequested, didLoadSnapshot {
                didBootstrap = true
                if lastAutoRefreshStart == nil { lastAutoRefreshStart = Date() }
            }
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
        async let detection: Void = refreshToolDetectionIfDue()
        await showEarlyDisplay()
        await loadSnapshotIfNeeded()
        guard !Task.isCancelled, !refreshCancellationRequested else { return }
        if let cache = diskSnapshot {
            if let display = snapshotDisplayEvents {
                // A abertura rapida ja publicou estes eventos; reatribuir refaz os caches das telas.
                if events != display { events = display }
            } else if refreshIO.history == nil || events.isEmpty {
                events = cache.events
            }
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

    /// A carga do snapshot completo (todas as linhas com metadata) leva alguns segundos; as telas so
    /// precisam do que exibem, que sai bem antes. Mostra isso primeiro; se a leitura rapida
    /// falhar, a abertura segue so pelo caminho normal.
    private func showEarlyDisplay() async {
        guard let early = refreshIO.earlyDisplay, events.isEmpty, !didLoadSnapshot else { return }
        let display = await Task.detached(priority: .userInitiated) { early() }.value
        guard let display, !Task.isCancelled, !refreshCancellationRequested, events.isEmpty else { return }
        events = display.events
        statuses = display.statuses
        loadedFromCache = true
        lastDiskRead = display.savedAt
        seedPanelsIfNeeded()
        AppLog.refresh.notice("abertura: telas com \(display.events.count, privacy: .public) eventos antes do snapshot completo")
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
        while pendingForcedRefresh || pendingRemoteRefresh, !Task.isCancelled, !refreshCancellationRequested {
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
        let request = DiskRefreshRequest(
            previous: previous, started: started, retrySave: retrySave,
            reuseDisplay: reuseDisplay, force: force, refreshRemote: refreshRemote)
        let task = Task.detached(priority: .userInitiated) {
            UsageStore.readDiskRefresh(using: refresh, request: request)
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
        await applyRefreshOutcome(outcome, started: started, retrySave: retrySave)
    }

    func recordScan(started: Date, usedCache: Bool) {
        lastScanDuration = Date().timeIntervalSince(started)
        lastScanUsedCache = usedCache
        cacheByteCount = refreshIO.size()
    }

    nonisolated static func makeDisplayStatuses(from events: [TokenEvent], source: [ToolStatus])
        -> [ToolStatus] {
        let sources = Dictionary(
            source.uniqueByTool().map { ($0.tool, $0) }, uniquingKeysWith: { first, _ in first })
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

    nonisolated static func makeStatuses(
        from events: some Sequence<TokenEvent>
    ) -> [ToolStatus] {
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
                AppLog.refresh.error(
                    "soma de contadores fora do limite: \(event.tool.rawValue, privacy: .public)")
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
