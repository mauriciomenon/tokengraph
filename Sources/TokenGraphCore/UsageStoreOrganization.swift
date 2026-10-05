import Foundation

extension UsageStore {
    /// Ordem de organizacao em vigor: a personalizada do usuario (Settings),
    /// completada com os tipos que ela nao citar, na ordem padrao. Nenhum tipo
    /// implementado fica de fora, mesmo que a lista salva esteja incompleta.
    public var organizationOrder: [ChartKind] {
        let named = settings.customPanelOrder.compactMap(ChartKind.init(rawValue:))
        var seen = Set<ChartKind>()
        var order = named.filter { seen.insert($0).inserted }
        for kind in ChartKind.defaultOrganizationOrder where !seen.contains(kind) {
            order.append(kind)
            seen.insert(kind)
        }
        return order
    }

    /// Reordena os paineis abertos (e os fechados, para o menu Reabrir) pela
    /// ordem de organizacao; empate mantem a posicao atual.
    public func organizePanels() {
        let order = organizationOrder
        let rank = Dictionary(uniqueKeysWithValues: order.enumerated().map { ($1, $0) })
        guard !panels.isEmpty || !closedPanels.isEmpty else { return }
        let organized = panels.enumerated().sorted { first, second in
            let firstRank = rank[first.element.kind] ?? order.count
            let secondRank = rank[second.element.kind] ?? order.count
            if firstRank != secondRank { return firstRank < secondRank }
            return first.offset < second.offset
        }.map(\.element)
        let organizedClosed = closedPanels.enumerated().sorted { first, second in
            let firstRank = rank[first.element.kind] ?? order.count
            let secondRank = rank[second.element.kind] ?? order.count
            if firstRank != secondRank { return firstRank < secondRank }
            return first.offset < second.offset
        }.map(\.element)
        guard organized != panels || organizedClosed != closedPanels else { return }
        userChangedPanels = true
        pushUndo()
        panels = organized
        closedPanels = organizedClosed
        persistPanelLayout()
    }

    /// Abre os graficos principais (heatmap, verticais de ferramenta e de
    /// modelo, barras por modelo): cria os que faltam e organiza a lista.
    public func openMainPanels() {
        var changed = false
        for kind in ChartKind.mainPanels where !panels.contains(where: { $0.kind == kind }) {
            var panel =
                closedPanels.first { $0.kind == kind }
                ?? ChartPanel(
                    title: kind.defaultPanelTitle,
                    kind: kind,
                    tools: panels.first?.tools ?? (availableTools.isEmpty ? diskTools : availableTools),
                    colorMode: settings.defaultColorMode,
                    bestFit: settings.defaultBestFit,
                    logScale: kind == .modelsVertical || kind == .toolsVertical,
                    hideZeroTools: settings.hideZeroTools
                )
            if !panels.isEmpty { panel.tools = sharedTools }
            if let index = closedPanels.firstIndex(where: { $0.id == panel.id }) {
                closedPanels.remove(at: index)
            }
            panels.append(panel)
            lastAddedPanelID = panel.id
            changed = true
        }
        if changed { userChangedPanels = true }
        organizePanels()
        if changed { persistPanelLayout() }
    }

    /// Ordem personalizada vinda das Settings: lista vazia volta ao padrao.
    public func setCustomPanelOrder(_ order: [ChartKind]) {
        let raw = order.map(\.rawValue)
        guard raw != settings.customPanelOrder else { return }
        settings.customPanelOrder = raw
        saveSettings()
    }

    /// Move um tipo uma posicao na ordem personalizada; a lista em vigor vira
    /// a base, para o primeiro movimento ja gravar a ordem completa.
    public func movePanelKind(_ kind: ChartKind, up ascending: Bool) {
        var order = organizationOrder
        guard let index = order.firstIndex(of: kind) else { return }
        let target = ascending ? index - 1 : index + 1
        guard order.indices.contains(target) else { return }
        order.swapAt(index, target)
        setCustomPanelOrder(order)
    }
}

extension UsageStore {
    /// Paineis fechados na ordem de organizacao: o menu Reabrir lista na mesma
    /// sequencia dos paineis abertos.
    public var closedPanelsInOrganizationOrder: [ChartPanel] {
        let order = organizationOrder
        let rank = Dictionary(uniqueKeysWithValues: order.enumerated().map { ($1, $0) })
        return closedPanels.enumerated().sorted { first, second in
            let firstRank = rank[first.element.kind] ?? order.count
            let secondRank = rank[second.element.kind] ?? order.count
            if firstRank != secondRank { return firstRank < secondRank }
            return first.offset < second.offset
        }.map(\.element)
    }
}
