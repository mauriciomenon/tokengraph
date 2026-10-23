import Foundation

extension UsageStore {
    public var availableTools: Set<ToolID> {
        Set(ToolID.allCases.filter(isToolEnabled))
    }

    public var periodTotals: TokenTotals {
        totals(range: range, tools: Set(ToolID.allCases))
    }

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
    }

    public func flushSettings() {
        saveSettings()
    }

    /// Varias mudancas de preferencias numa acao viram uma gravacao so, no fim (sem esperar pausa).
    func batchSettings(_ body: () -> Void) {
        settingsBatchDepth += 1
        defer {
            settingsBatchDepth -= 1
            if settingsBatchDepth == 0 { saveSettings() }
        }
        body()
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
        batchSettings {
            settings.collections.append(collection)
            settings.activeCollectionID = collection.id
        }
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

}
