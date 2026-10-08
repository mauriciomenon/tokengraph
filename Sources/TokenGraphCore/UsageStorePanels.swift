import Foundation

extension UsageStore {
    public func setToolsOnAllPanels(_ tools: Set<ToolID>) {
        guard panels.contains(where: { $0.tools != tools }) else { return }
        userChangedPanels = true
        pushUndo()
        for index in panels.indices {
            panels[index].tools = tools
        }
        persistPanelLayout()
    }

    public func addPanel(kind: ChartKind? = nil) {
        userChangedPanels = true
        pushUndo()
        let resolvedKind = kind ?? settings.defaultChartKind
        let tools: Set<ToolID>
        if let shared = panels.first?.tools {
            tools = shared
        } else if availableTools.isEmpty {
            tools = diskTools
        } else {
            tools = availableTools
        }
        let panel = ChartPanel(
            title: resolvedKind.defaultPanelTitle,
            kind: resolvedKind,
            tools: tools,
            colorMode: settings.defaultColorMode,
            bestFit: settings.defaultBestFit,
            logScale: resolvedKind == .modelsVertical || resolvedKind == .toolsVertical,
            hideZeroTools: settings.hideZeroTools
        )
        panels.append(panel)
        lastAddedPanelID = panel.id
        persistPanelLayout()
    }

    /// Adiciona painel so se ainda nao existir um do mesmo tipo; se
    /// existir, rola ate ele em vez de duplicar.
    public func addPanelOnce(kind: ChartKind) {
        if let existing = panels.first(where: { $0.kind == kind }) {
            lastAddedPanelID = existing.id
            return
        }
        addPanel(kind: kind)
    }

    public func movePanelUp(_ id: UUID) {
        guard let index = panels.firstIndex(where: { $0.id == id }), index > 0 else { return }
        userChangedPanels = true
        pushUndo()
        panels.swapAt(index, index - 1)
        persistPanelLayout()
    }

    public func closePanel(_ id: UUID) {
        guard let index = panels.firstIndex(where: { $0.id == id }) else { return }
        userChangedPanels = true
        pushUndo()
        closedPanels.append(panels.remove(at: index))
        persistPanelLayout()
    }

    public func reopenPanel(_ id: UUID) {
        guard let index = closedPanels.firstIndex(where: { $0.id == id }) else { return }
        userChangedPanels = true
        pushUndo()
        var panel = closedPanels.remove(at: index)
        if !panels.isEmpty { panel.tools = sharedTools }
        panels.append(panel)
        slideCustomScalePanels(only: id)
        lastAddedPanelID = id
        persistPanelLayout()
    }

    public func setPanelsCollapsed(_ collapsed: Bool) {
        guard panels.contains(where: { $0.isCollapsed != collapsed }) else { return }
        userChangedPanels = true
        pushUndo()
        for index in panels.indices { panels[index].isCollapsed = collapsed }
        persistPanelLayout()
    }

    public func setPanelCollapsed(_ id: UUID, collapsed: Bool) {
        editPanel(id, keyPath: \.isCollapsed, value: collapsed)
    }

    public func removePanel(_ id: UUID) {
        guard panels.contains(where: { $0.id == id }) || closedPanels.contains(where: { $0.id == id }) else { return }
        userChangedPanels = true
        pushUndo()
        panels.removeAll { $0.id == id }
        closedPanels.removeAll { $0.id == id }
        persistPanelLayout()
    }

    public func replacePanels(_ newPanels: [ChartPanel]) {
        userChangedPanels = true
        pushUndo()
        panels = newPanels
        persistPanelLayout()
    }

    public func captureBeforeEdit() {
        pushUndo()
    }

    /// Fixa ou solta um modelo neste painel. Fixados aparecem nos graficos de
    /// modelo mesmo abaixo do corte de importancia ou do limite de linhas.
    /// Fixa ou solta uma ferramenta do painel. Mesma mecanica do modelo: entra
    /// no grafico mesmo fora do numero de itens exibidos.
    public func togglePinnedTool(_ tool: ToolID, in panelID: UUID) {
        guard let index = panels.firstIndex(where: { $0.id == panelID }),
            panels[index].kind.usesTools
        else { return }
        userChangedPanels = true
        pushUndo()
        if !panels[index].pinnedTools.insert(tool).inserted {
            panels[index].pinnedTools.remove(tool)
        }
        persistPanelLayout()
    }

    /// Fixados resolvidos contra os mesmos eventos que o grafico desenha
    /// (`modelEvents`): versao que so existe em ferramenta ou modelo desligado
    /// nao aparece no menu como se estivesse no grafico.
    public func displayPinnedModels(in panel: ChartPanel) -> Set<String> {
        access(keyPath: \.events)
        access(keyPath: \.settings)
        if let cached = pinnedModelsCache[panel.pinnedModels] { return cached }
        let resolved = Aggregation.resolvedModelSelection(panel.pinnedModels, events: modelEvents)
        pinnedModelsCache[panel.pinnedModels] = resolved
        return resolved
    }

    /// Alterna somente o modelo clicado. Fixado por alias antigo (que cobre
    /// varias versoes) e trocado pelas outras versoes dele; os demais fixados
    /// ficam como estavam.
    public func togglePinnedModel(_ model: String, in panelID: UUID) {
        guard let index = panels.firstIndex(where: { $0.id == panelID }),
            panels[index].kind.usesModels
        else { return }
        userChangedPanels = true
        pushUndo()
        let clicked = Aggregation.displayModelName(model)
        var pins = panels[index].pinnedModels
        let aliases = pins.filter {
            $0 != clicked && Aggregation.resolvedModelSelection([$0], events: modelEvents).contains(clicked)
        }
        if pins.remove(clicked) == nil, aliases.isEmpty {
            pins.insert(clicked)
        }
        for alias in aliases {
            pins.remove(alias)
            pins.formUnion(Aggregation.resolvedModelSelection([alias], events: modelEvents).subtracting([clicked]))
        }
        panels[index].pinnedModels = pins
        persistPanelLayout()
    }

    public var canRedo: Bool { !redoStack.isEmpty }

    private var currentSnapshot: UISnapshot {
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
        )
    }

    public func undo() {
        guard let snapshot = undoStack.popLast() else { return }
        redoStack.append(currentSnapshot)
        applySnapshot(snapshot)
    }

    public func redo() {
        guard let snapshot = redoStack.popLast() else { return }
        undoStack.append(currentSnapshot)
        applySnapshot(snapshot)
    }

    private func applySnapshot(_ snapshot: UISnapshot) {
        panels = snapshot.panels
        // Periodo proprio movel tambem volta ancorado em agora.
        slideCustomScalePanels()
        closedPanels = snapshot.closedPanels
        settings.enabledTools = snapshot.enabledTools
        settings.disabledTools = snapshot.disabledTools
        settings.disabledModels = snapshot.disabledModels
        knownAvailableTools = snapshot.knownAvailableTools
        persistPanelLayout()
        preset = snapshot.preset
        // Preset movel volta ancorado em agora; so o personalizado guarda datas.
        if preset == .custom {
            customFrom = snapshot.customFrom
            customTo = snapshot.customTo
        } else {
            anchorRollingPeriod()
        }
        persistPeriod()
        clearAggregationCaches()
    }

}
