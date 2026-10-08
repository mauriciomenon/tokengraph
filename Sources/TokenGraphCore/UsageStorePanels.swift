import Foundation

/// Acoes sobre paineis. Desfazer, persistencia e marcacao de layout do
/// usuario vem de `perform` (UsageStoreActions), nunca a mao.
extension UsageStore {
    public func setToolsOnAllPanels(_ tools: Set<ToolID>) {
        perform {
            for index in panels.indices { panels[index].tools = tools }
        }
    }

    /// Painel novo com os padroes do Settings e a selecao de ferramentas em vigor.
    func makePanel(kind: ChartKind) -> ChartPanel {
        let tools: Set<ToolID> =
            panels.isEmpty ? (availableTools.isEmpty ? diskTools : availableTools) : sharedTools
        return ChartPanel(
            title: kind.defaultPanelTitle,
            kind: kind,
            tools: tools,
            colorMode: settings.defaultColorMode,
            bestFit: settings.defaultBestFit,
            logScale: kind == .modelsVertical || kind == .toolsVertical,
            hideZeroTools: settings.hideZeroTools
        )
    }

    public func addPanel(kind: ChartKind? = nil) {
        let panel = makePanel(kind: kind ?? settings.defaultChartKind)
        perform { panels.append(panel) }
        lastAddedPanelID = panel.id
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
        perform { panels.swapAt(index, index - 1) }
    }

    public func closePanel(_ id: UUID) {
        guard let index = panels.firstIndex(where: { $0.id == id }) else { return }
        perform { closedPanels.append(panels.remove(at: index)) }
    }

    public func reopenPanel(_ id: UUID) {
        guard let index = closedPanels.firstIndex(where: { $0.id == id }) else { return }
        perform {
            var panel = closedPanels.remove(at: index)
            if !panels.isEmpty { panel.tools = sharedTools }
            panels.append(panel)
            slideCustomScalePanels(only: id)
        }
        lastAddedPanelID = id
    }

    public func setPanelsCollapsed(_ collapsed: Bool) {
        perform {
            for index in panels.indices { panels[index].isCollapsed = collapsed }
        }
    }

    public func setPanelCollapsed(_ id: UUID, collapsed: Bool) {
        editPanel(id, keyPath: \.isCollapsed, value: collapsed)
    }

    public func removePanel(_ id: UUID) {
        perform {
            panels.removeAll { $0.id == id }
            closedPanels.removeAll { $0.id == id }
        }
    }

    public func replacePanels(_ newPanels: [ChartPanel]) {
        perform { panels = newPanels }
    }

    /// Fixa ou solta uma ferramenta do painel: entra no grafico mesmo fora do
    /// numero de itens exibidos.
    public func togglePinnedTool(_ tool: ToolID, in panelID: UUID) {
        guard let index = panels.firstIndex(where: { $0.id == panelID }),
            panels[index].kind.usesTools
        else { return }
        perform {
            if !panels[index].pinnedTools.insert(tool).inserted {
                panels[index].pinnedTools.remove(tool)
            }
        }
    }

    /// Fixados resolvidos contra os mesmos eventos que o grafico desenha
    /// (`modelEvents`): versao que so existe em ferramenta ou modelo desligado
    /// nao aparece no menu como se estivesse no grafico.
    public func displayPinnedModels(in panel: ChartPanel) -> Set<String> {
        memoized("pinnedModels|" + panel.pinnedModels.cacheToken) {
            Aggregation.resolvedModelSelection(panel.pinnedModels, events: modelEvents)
        }
    }

    /// Alterna somente o modelo clicado. Fixado por alias antigo (que cobre
    /// varias versoes) e trocado pelas outras versoes dele; os demais fixados
    /// ficam como estavam.
    public func togglePinnedModel(_ model: String, in panelID: UUID) {
        guard let index = panels.firstIndex(where: { $0.id == panelID }),
            panels[index].kind.usesModels
        else { return }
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
        perform { panels[index].pinnedModels = pins }
    }
}
