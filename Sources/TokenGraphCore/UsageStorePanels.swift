import Foundation

extension UsageStore {
    public func setToolsOnAllPanels(_ tools: Set<ToolID>) {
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
        if panel.usesCustomScale, panel.scalePreset != .custom {
            let now = Date()
            panel.scaleTo = now
            panel.scaleFrom = Aggregation.range(
                preset: panel.scalePreset, from: now, to: now, now: now
            ).lowerBound
        }
        panels.append(panel)
        lastAddedPanelID = id
    }

    public func setPanelsCollapsed(_ collapsed: Bool) {
        guard panels.contains(where: { $0.isCollapsed != collapsed }) else { return }
        pushUndo()
        for index in panels.indices { panels[index].isCollapsed = collapsed }
    }

    public func setPanelCollapsed(_ id: UUID, collapsed: Bool) {
        guard let index = panels.firstIndex(where: { $0.id == id }),
              panels[index].isCollapsed != collapsed else { return }
        pushUndo()
        panels[index].isCollapsed = collapsed
    }

    public func removePanel(_ id: UUID) {
        guard panels.contains(where: { $0.id == id }) || closedPanels.contains(where: { $0.id == id }) else { return }
        userChangedPanels = true
        pushUndo()
        panels.removeAll { $0.id == id }
        closedPanels.removeAll { $0.id == id }
    }

    public func replacePanels(_ newPanels: [ChartPanel]) {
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
