import Foundation

extension UsageStore {
    public func bootstrap() async {
        guard !isRefreshingDisk else { return }
        isRefreshingDisk = true
        defer { isRefreshingDisk = false }
        async let detection: Void = refreshToolDetection()
        await loadSnapshotIfNeeded()
        if let cache = diskSnapshot {
            events = cache.events
            statuses = (cache.statuses ?? []).uniqueByTool()
            loadedFromCache = true
            lastDiskRead = cache.savedAt
            seedPanelsIfNeeded()
        }
        // Cache corrompido (status repetido) e reparado com releitura completa.
        await performRefresh(force: cacheWasCorrupt, refreshRemote: false)
        await detection
        seedPanelsIfNeeded()
    }

    private func loadSnapshotIfNeeded() async {
        guard !didLoadSnapshot else { return }
        let refresh = refreshIO
        diskSnapshot = await Task.detached(priority: .userInitiated) {
            guard var snapshot = refresh.loadCache() else { return nil as UsageSnapshot? }
            if snapshot.statuses == nil {
                dispatchPrecondition(condition: .notOnQueue(.main))
                snapshot.statuses = UsageStore.makeStatuses(from: snapshot.events)
            }
            return snapshot
        }.value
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
        didLoadSnapshot = true
    }

    public func refreshFromDisk(force: Bool, refreshRemote: Bool = false) async {
        guard !isRefreshingDisk else {
            // Recarga em andamento: o pedido do usuario nao pode sumir em
            // silencio (a janela de uma recarga chega a dezenas de segundos).
            // Guarda o pedido e roda uma vez ao terminar.
            // Guarda a INTENCAO: um pedido remoto atras de uma recarga de fundo
            // nao pode terminar sem buscar a fonte remota.
            if force || refreshRemote {
                pendingForcedRefresh = true
                pendingRemoteRefresh = pendingRemoteRefresh || refreshRemote
            }
            return
        }
        isRefreshingDisk = true
        defer { isRefreshingDisk = false }
        var remoto = refreshRemote
        repeat {
            let forcado = force || pendingForcedRefresh
            remoto = remoto || pendingRemoteRefresh
            pendingForcedRefresh = false
            pendingRemoteRefresh = false
            await runRefresh(force: forcado, refreshRemote: remoto)
        } while pendingForcedRefresh && !Task.isCancelled
    }

    private func runRefresh(force: Bool, refreshRemote: Bool) async {
        if let beforeRun = refreshIO.beforeRun { await beforeRun() }
        // A varredura de programas custa centenas de stats: roda na abertura,
        // em recarga forcada, depois de mudar fontes customizadas e no botao de
        // Settings. Recargas leves reutilizam a ultima deteccao.
        let shouldDetect = force || pendingDetectionRefresh || toolDetections.isEmpty
        async let detection: Void = detectIfNeeded(shouldDetect)
        await loadSnapshotIfNeeded()
        await performRefresh(force: force, refreshRemote: refreshRemote)
        await detection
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
        lastError = nil
        let started = Date()
        let previous = diskSnapshot
        var refresh = refreshIO
        refresh.customRoots = customRootsByTool
        let outcome = await Task.detached(priority: .userInitiated) {
            var result: RefreshOutcome
            do {
                let scan = try refresh.stamps(refresh.customRoots)
                result = UsageRefresh.run(previous: previous, stamps: scan.stamps,
                                          failedTools: scan.failedTools,
                                          force: force,
                                          refreshRemote: refreshRemote, now: started, io: refresh)
            } catch {
                AppLog.refresh.error("falha ao verificar fontes: \(error.localizedDescription, privacy: .public)")
                result = RefreshOutcome(snapshot: previous ?? UsageSnapshot(savedAt: started, stamps: [:], events: []),
                    fromCache: true, cacheError: "Falha ao verificar fontes: \(error.localizedDescription)")
            }
            if result.snapshot.statuses == nil {
                dispatchPrecondition(condition: .notOnQueue(.main))
                result.snapshot.statuses = UsageStore.makeStatuses(from: result.snapshot.events)
            }
            return result
        }.value
        diskSnapshot = outcome.snapshot
        if preset != .custom {
            let now = Date()
            customTo = now
            customFrom = Aggregation.range(preset: preset, from: now, to: now, now: now).lowerBound
        }
        slideCustomScalePanels()
        // A arvore de paineis so precisa ser derrubada quando os eventos foram
        // recarregados de fato; recarga leve com cache reutilizado ja atualiza
        // a UI pelos observables, e manter o redrawToken preserva foco e scroll.
        let dataReloaded = !outcome.fromCache || events.isEmpty
        if dataReloaded {
            events = outcome.snapshot.events
        } else {
            clearAggregationCaches()
        }
        if let error = outcome.cacheError {
            AppLog.refresh.notice("recarga com aviso: \(error, privacy: .public)")
        }
        lastError = outcome.cacheError
        statuses = (outcome.snapshot.statuses ?? []).uniqueByTool()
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

    nonisolated static func makeStatuses(from events: [TokenEvent]) -> [ToolStatus] {
        var byTool: [ToolID: ToolStatus] = [:]
        for event in events {
            var current = byTool[event.tool] ?? ToolStatus(tool: event.tool, available: true, eventCount: 0)
            current.eventCount += 1
            current.input += event.input
            current.output += event.output
            current.total += event.total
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
                total: aggregate.total
            )
        }
    }
}
