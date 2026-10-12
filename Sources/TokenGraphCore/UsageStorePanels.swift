import Foundation

/// Acoes sobre paineis. Desfazer, persistencia e marcacao de layout do
/// usuario vem de `perform` (UsageStoreActions), nunca a mao.
extension UsageStore {
    /// Painel novo com os padroes do Settings e a selecao de ferramentas em vigor.
    func makePanel(kind: ChartKind) -> ChartPanel {
        let tools: Set<ToolID> =
            panels.isEmpty ? (availableTools.isEmpty ? diskTools : availableTools) : sharedTools
        return ChartPanel.novo(kind: kind, tools: tools, settings: settings)
    }

    public func addPanel(kind: ChartKind? = nil) {
        let panel = makePanel(kind: kind ?? settings.defaultChartKind)
        perform { panels.append(panel) }
        lastAddedPanelID = panel.id
    }

    /// Pedido de painel novo (barra lateral e menus). Tipo ainda nao aberto: adiciona. Tipo ja aberto:
    /// nao adiciona sozinho, rola ate o existente e deixa a pergunta em `pendingRepeatedKind`; quem
    /// decide e o usuario (`confirmRepeatedPanel` ou `cancelRepeatedPanel`).
    public func requestPanel(kind: ChartKind) {
        if let existing = panels.first(where: { $0.kind == kind }) {
            lastAddedPanelID = existing.id
            pendingRepeatedKind = kind
            return
        }
        addPanel(kind: kind)
    }

    /// O usuario quis outro painel do mesmo tipo mesmo assim.
    public func confirmRepeatedPanel() {
        guard let kind = pendingRepeatedKind else { return }
        pendingRepeatedKind = nil
        addPanel(kind: kind)
    }

    public func cancelRepeatedPanel() {
        pendingRepeatedKind = nil
    }

    /// Rotulo discreto para painel cujo tipo aparece mais de uma vez entre os abertos ("2 deste tipo").
    public func repeatedLabel(for panel: ChartPanel) -> String? {
        let count = panels.filter { $0.kind == panel.kind }.count
        return count > 1 ? "\(count) deste tipo" : nil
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
