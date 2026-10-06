import Foundation

extension UsageStore {
    public var availableTools: Set<ToolID> {
        Set(ToolID.allCases.filter(isToolEnabled))
    }

    /// Eventos das ferramentas ligadas na barra lateral. Toda agregação usa isto.
    /// Totais do período global, sem filtro de ferramenta ligada. Inventário da sidebar.
    public var periodInventoryByTool: [ToolID: TokenTotals] {
        access(keyPath: \.events)
        let current = range
        if let periodToolsCache, periodToolsCache.range == current {
            return periodToolsCache.totals
        }
        let totals = Aggregation.totalsByTool(events: events, range: current)
        periodToolsCache = (current, totals)
        return totals
    }

    public var activeEvents: [TokenEvent] {
        access(keyPath: \.events)
        let gatewayEnabled = settings.enabledTools.contains(ToolID.opencodex.rawValue)
        if settings.disabledTools.isEmpty && (gatewayEnabled || !eventTools.contains(.opencodex)) { return events }
        if let enabledEventsCache { return enabledEventsCache }
        var disabled = Set(settings.disabledTools)
        if !gatewayEnabled { disabled.insert(ToolID.opencodex.rawValue) }
        let result = events.filter { !disabled.contains($0.tool.rawValue) }
        enabledEventsCache = result
        return result
    }

    public var periodTotals: TokenTotals {
        totals(range: range, tools: Set(ToolID.allCases))
    }

    public var warningStatuses: [ToolStatus] {
        statuses.filter { $0.warning != nil || $0.detail != nil }
    }

    /// Falso quando as preferencias vieram injetadas: nenhuma escrita em disco
    /// do usuario (settings ou cache) e permitida nesse modo.
    public var persistsUserData: Bool { persistSettings }

    /// Persiste o layout da edicao atual antes de retornar ao chamador.
    func persistPanelLayout() {
        panelLayoutDirty = true
        flushPanelLayout()
    }

    /// Grava agora o layout pendente, somente quando houve mudanca real.
    public func flushPanelLayout() {
        guard panelLayoutDirty else { return }
        panelLayoutDirty = false
        // Guarda de titulo tambem aqui: qualquer mutacao de layout conserta
        // titulo automatico que ficou apontando para outro grafico, sem
        // depender de a carga ter passado pela normalizacao.
        _ = normalizePanelTitles(&panels)
        _ = normalizePanelTitles(&closedPanels)
        let layout = PanelLayout(
            panels: panels, closedPanels: closedPanels, knownAvailableTools: knownAvailableTools
        )
        guard settings.panelLayout != layout else { return }
        settings.panelLayout = layout
    }

    func updateCustomRoots() {
        var grouped: [ToolID: [URL]] = [:]
        for source in settings.customSources {
            let url = URL(fileURLWithPath: SourceScanner.expand(source.path))
            grouped[source.tool, default: []].append(url)
        }
        customRootsByTool = grouped
    }

    public func redraw() {
        redrawToken = UUID()
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(350))
        }
    }

    public func flushSettings() {
        saveSettings()
    }

    public func saveSettings() {
        guard persistSettings else { return }
        guard settingsReadError == nil else {
            lastError = settingsReadError
            return
        }
        guard settings != lastPersistedSettings else { return }
        do {
            try SettingsStore.save(settings, to: settingsDestination, expectedOriginal: lastPersistedSettings)
            lastPersistedSettings = settings
            if lastError == settingsWriteError { lastError = settingsReadError }
            settingsWriteError = nil
        } catch {
            settingsWriteError = "Falha ao gravar preferencias: \(error.localizedDescription)"
            lastError = settingsWriteError
        }
    }

    public func saveCurrentColors(name: String) {
        var collection = settings.activeCollection
        collection.id = UUID()
        collection.name = name
        settings.collections.append(collection)
        settings.activeCollectionID = collection.id
        saveSettings()
    }

    func seedPanelsIfNeeded(includeExisting: Bool = false) {
        var available = availableTools
        let ownPeriods = Set(panels.lazy.filter { $0.usesCustomScale && !$0.kind.isSkills }.map {
            min($0.scaleFrom, $0.scaleTo)...max($0.scaleFrom, $0.scaleTo)
        })
        for period in ownPeriods {
            available.formUnion(ToolID.allCases.filter { isToolEnabled($0, range: period) })
        }
        if !didSeedPanels && !userChangedPanels {
            panels = ChartPanel.defaultLayout(available: available, settings: settings)
            didSeedPanels = true
            knownAvailableTools = available
            return
        }
        let newcomers = includeExisting ? available : available.subtracting(knownAvailableTools)
        knownAvailableTools.formUnion(available)
        guard !newcomers.isEmpty else { return }
        guard panels.contains(where: { !$0.tools.isSuperset(of: newcomers) }) else { return }
        for index in panels.indices {
            panels[index].tools.formUnion(newcomers)
        }
        persistPanelLayout()
    }

    func pushUndo() {
        // Qualquer acao nova invalida o refazer (comportamento padrao de
        // desfazer/refazer).
        redoStack.removeAll()
        undoStack.append(
            UISnapshot(
                closedPanels: closedPanels,
                enabledTools: settings.enabledTools,
                disabledTools: settings.disabledTools,
                disabledModels: settings.disabledModels,
                knownAvailableTools: knownAvailableTools,
                panels: panels,
                preset: preset,
                customFrom: customFrom,
                customTo: customTo
            ))
        if undoStack.count > 5 {
            undoStack.removeFirst(undoStack.count - 5)
        }
    }

}
