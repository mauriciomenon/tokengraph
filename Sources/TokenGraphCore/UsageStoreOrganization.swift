import Foundation

/// Criterio do organizador automatico de paineis.
public enum PanelOrganization: String, CaseIterable, Identifiable, Sendable {
    /// Ordem das Configuracoes (personalizada ou padrao).
    case settings
    /// Por forma: mapa de calor, barras, empilhados, linhas, skills.
    case form
    /// Por natureza dos dados: ferramenta, modelo, skills.
    case data

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .settings: "Pela ordem das Configurações"
        case .form: "Por forma (barras, empilhados, linhas)"
        case .data: "Por dados (ferramenta, modelo, skills)"
        }
    }

    func order(settingsOrder: [ChartKind]) -> [ChartKind] {
        switch self {
        case .settings: settingsOrder
        case .form: ChartKind.formOrder
        case .data: ChartKind.dataOrder
        }
    }
}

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

    /// Paineis na ordem de organizacao; empate mantem a posicao atual. Unica
    /// conta de ordem para abertos, fechados e o menu Reabrir.
    func organized(_ list: [ChartPanel], by order: [ChartKind]? = nil) -> [ChartPanel] {
        let order = order ?? panelOrganization.order(settingsOrder: organizationOrder)
        let rank = Dictionary(uniqueKeysWithValues: order.enumerated().map { ($1, $0) })
        return list.enumerated().sorted { first, second in
            let firstRank = rank[first.element.kind] ?? order.count
            let secondRank = rank[second.element.kind] ?? order.count
            if firstRank != secondRank { return firstRank < secondRank }
            return first.offset < second.offset
        }.map(\.element)
    }

    /// Paineis fechados na ordem de organizacao: o menu Reabrir lista na mesma
    /// sequencia dos paineis abertos.
    public var closedPanelsInOrganizationOrder: [ChartPanel] {
        // Tipo que ja esta aberto nao volta (nunca dois do mesmo tipo): nao entra no menu Reabrir.
        organized(closedPanels.filter { closed in !panels.contains { $0.kind == closed.kind } })
    }

    /// Reordena os paineis abertos (e os fechados, para o menu Reabrir) pela
    /// ordem de organizacao.
    public func organizePanels(by criterion: PanelOrganization = .settings) {
        let order = criterion.order(settingsOrder: organizationOrder)
        perform {
            panelOrganization = criterion
            panels = organized(panels, by: order)
            closedPanels = organized(closedPanels, by: order)
        }
    }

    /// Abre os graficos principais (heatmap, verticais de ferramenta e de
    /// modelo, barras por modelo): cria os que faltam e organiza a lista, numa
    /// acao so (um desfazer volta tudo).
    public func openMainPanels() {
        var lastAdded: UUID?
        perform {
            for kind in ChartKind.mainPanels where !panels.contains(where: { $0.kind == kind }) {
                var panel: ChartPanel
                if let index = closedPanels.firstIndex(where: { $0.kind == kind }) {
                    panel = closedPanels.remove(at: index)
                    if !panels.isEmpty { panel.tools = sharedTools }
                } else {
                    panel = makePanel(kind: kind)
                }
                panels.append(panel)
                lastAdded = panel.id
            }
            panels = organized(panels)
            closedPanels = organized(closedPanels)
        }
        if let lastAdded { lastAddedPanelID = lastAdded }
    }

    /// Ordem personalizada vinda das Settings: lista vazia volta ao padrao.
    public func setCustomPanelOrder(_ order: [ChartKind]) {
        let raw = order.map(\.rawValue)
        guard raw != settings.customPanelOrder else { return }
        panelOrganization = .settings
        settings.customPanelOrder = raw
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
