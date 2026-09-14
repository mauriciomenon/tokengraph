import Foundation

extension UsageStore {
    public func setToolsOnAllPanels(_ tools: Set<ToolID>) {
        guard panels.contains(where: { $0.tools != tools }) else { return }
        userChangedPanels = true
        for index in panels.indices {
            panels[index].tools = tools
        }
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
            title: resolvedKind.title,
            kind: resolvedKind,
            tools: tools,
            colorMode: settings.defaultColorMode,
            bestFit: settings.defaultBestFit,
            hideZeroTools: settings.hideZeroTools
        )
        panels.append(panel)
        lastAddedPanelID = panel.id
    }

    public func closePanel(_ id: UUID) {
        guard let index = panels.firstIndex(where: { $0.id == id }) else { return }
        userChangedPanels = true
        pushUndo()
        closedPanels.append(panels.remove(at: index))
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
    }

    public func setPanelsCollapsed(_ collapsed: Bool) {
        guard panels.contains(where: { $0.isCollapsed != collapsed }) else { return }
        userChangedPanels = true
        pushUndo()
        for index in panels.indices { panels[index].isCollapsed = collapsed }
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
    }

    public func replacePanels(_ newPanels: [ChartPanel]) {
        userChangedPanels = true
        pushUndo()
        panels = newPanels
    }

    public func captureBeforeEdit() {
        chipUndoOpen = false
        pushUndo()
    }

    public func beginChipEdit() {
        guard !chipUndoOpen else { return }
        pushUndo()
        chipUndoOpen = true
    }

    public func undo() {
        guard let snapshot = undoStack.popLast() else { return }
        panels = snapshot.panels
        closedPanels = snapshot.closedPanels
        settings.enabledTools = snapshot.enabledTools
        settings.disabledTools = snapshot.disabledTools
        saveSettings()
        preset = snapshot.preset
        customFrom = snapshot.customFrom
        customTo = snapshot.customTo
        chipUndoOpen = false
        clearAggregationCaches()
    }

}
