import Foundation

/// Estado que o desfazer devolve: tudo o que os botoes da tela mudam.
public struct UISnapshot: Equatable, Sendable {
    public var closedPanels: [ChartPanel] = []
    public var enabledTools: [String] = []
    public var disabledTools: [String] = []
    public var disabledModels: [String] = []
    public var knownAvailableTools: Set<ToolID> = []
    public var panels: [ChartPanel]
    public var preset: PeriodPreset
    public var customFrom: Date
    public var customTo: Date
    public var toolVisibleCount = 0
    public var modelVisibleCount = 0
    public var modelBarLimit = 0
    public var skillVisibleCount = 0
    public var toolSort: ToolSortMode = .usage
    public var modelSort: ToolSortMode = .usage
}

/// Layout de paineis escolhido pelo usuario, persistido entre sessoes do app.
/// Ausencia (nil) significa que o usuario nunca personalizou; o layout padrao
/// volta a ser semeado a cada sessao nesse caso.
public struct PanelLayout: Equatable, Sendable, Codable {
    public var panels: [ChartPanel]
    public var closedPanels: [ChartPanel]
    public var knownAvailableTools: Set<ToolID>

    public init(panels: [ChartPanel], closedPanels: [ChartPanel], knownAvailableTools: Set<ToolID>) {
        self.panels = panels
        self.closedPanels = closedPanels
        self.knownAvailableTools = knownAvailableTools
    }

    /// Ferramenta renomeada ou removida sai do conjunto sem derrubar o layout.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        panels = try container.decode([ChartPanel].self, forKey: .panels)
        closedPanels = try container.decode([ChartPanel].self, forKey: .closedPanels)
        knownAvailableTools = Set(try container.decodeLenientTools(forKey: .knownAvailableTools) ?? [])
    }
}

public extension Array where Element == ToolStatus {
    /// Um status por ferramenta. Cache gravado por versao antiga ou parcial
    /// pode repetir entradas, e listas repetidas nao podem derrubar a interface.
    func uniqueByTool() -> [ToolStatus] {
        var seen: Set<ToolID> = []
        return filter { seen.insert($0.tool).inserted }
    }
}

public extension ChartPanel {
    static func defaultLayout(available: Set<ToolID>, settings: AppSettings = AppSettings()) -> [ChartPanel] {
        let present = available.isEmpty ? Set(ToolID.allCases) : available
        // Abrir todos segue a ordem de organizacao (principais primeiro, linha
        // no fim), nao a ordem de declaracao do enum.
        return ChartKind.defaultOrganizationOrder.map { kind in
            ChartPanel(
                title: kind.defaultPanelTitle,
                kind: kind,
                tools: present,
                colorMode: settings.defaultColorMode,
                bestFit: settings.defaultBestFit,
                logScale: kind == .modelsVertical || kind == .toolsVertical,
                hideZeroTools: settings.hideZeroTools
            )
        }
    }
}
