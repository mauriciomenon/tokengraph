import Foundation

public struct ChartPanel: Identifiable, Equatable, Codable, Sendable {
    public var id: UUID
    public var title: String
    public var kind: ChartKind
    public var tools: Set<ToolID>
    public var colorMode: ColorMode
    public var usesCustomScale: Bool
    public var scalePreset: PeriodPreset
    public var scaleFrom: Date
    public var scaleTo: Date
    public var bestFit: Bool
    public var logScale: Bool
    public var hideZeroTools: Bool
    public var isCollapsed: Bool
    /// Modelos fixados pelo usuario no menu do painel: entram no grafico mesmo
    /// fora do limite de linhas.
    public var pinnedModels: Set<String>
    /// Ferramentas fixadas no painel: entram no grafico mesmo fora do numero
    /// de itens exibidos, como os modelos fixados.
    public var pinnedTools: Set<ToolID>
    /// Intervalo de cada barra nos graficos empilhados. Nulo (padrao) usa o
    /// intervalo automatico, escolhido para o grafico ficar legivel.
    public var bucketInterval: SampleInterval?
    /// Paineis de skill por ferramenta ou por modelo: a ferramenta ou o modelo
    /// escolhido no seletor (as skills dele em ordem decrescente). Nulo mostra
    /// o total de chamadas por ferramenta ou por modelo.
    public var skillFocus: String?

    public init(
        id: UUID = UUID(),
        title: String,
        kind: ChartKind,
        tools: Set<ToolID>,
        colorMode: ColorMode,
        usesCustomScale: Bool = false,
        scalePreset: PeriodPreset = .last7d,
        scaleFrom: Date = Calendar.current.date(byAdding: .day, value: -7, to: Date()) ?? Date(),
        scaleTo: Date = Date(),
        bestFit: Bool = false,
        logScale: Bool = false,
        hideZeroTools: Bool = true,
        isCollapsed: Bool = false,
        pinnedModels: Set<String> = [],
        pinnedTools: Set<ToolID> = [],
        bucketInterval: SampleInterval? = nil,
        skillFocus: String? = nil
    ) {
        self.id = id
        self.title = title
        self.kind = kind
        self.tools = tools
        self.colorMode = colorMode
        self.usesCustomScale = usesCustomScale
        self.scalePreset = scalePreset
        self.scaleFrom = scaleFrom
        self.scaleTo = scaleTo
        self.bestFit = bestFit
        self.logScale = logScale
        self.hideZeroTools = hideZeroTools
        self.isCollapsed = isCollapsed
        self.pinnedModels = pinnedModels
        self.pinnedTools = pinnedTools
        self.bucketInterval = bucketInterval
        self.skillFocus = skillFocus
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        title = try container.decode(String.self, forKey: .title)
        // Tolerante de proposito (LenientDecoding): um valor aposentado dentro do
        // layout nao pode derrubar o settings.json inteiro.
        kind = container.decodeLenient(ChartKind.self, forKey: .kind) ?? .line
        tools = Set(try container.decodeLenientTools(forKey: .tools) ?? [])
        colorMode = container.decodeLenient(ColorMode.self, forKey: .colorMode) ?? .brand
        usesCustomScale = try container.decodeIfPresent(Bool.self, forKey: .usesCustomScale) ?? false
        // PeriodPreset ja e tolerante e migra nomes antigos no proprio decode.
        scalePreset = try container.decodeIfPresent(PeriodPreset.self, forKey: .scalePreset) ?? .last7d
        scaleFrom =
            try container.decodeIfPresent(Date.self, forKey: .scaleFrom)
            ?? Calendar.current.date(byAdding: .day, value: -7, to: Date())
            ?? Date()
        scaleTo = try container.decodeIfPresent(Date.self, forKey: .scaleTo) ?? Date()
        bestFit = try container.decodeIfPresent(Bool.self, forKey: .bestFit) ?? false
        logScale = try container.decodeIfPresent(Bool.self, forKey: .logScale) ?? false
        hideZeroTools = try container.decodeIfPresent(Bool.self, forKey: .hideZeroTools) ?? true
        isCollapsed = try container.decodeIfPresent(Bool.self, forKey: .isCollapsed) ?? false
        pinnedModels = try container.decodeIfPresent(Set<String>.self, forKey: .pinnedModels) ?? []
        pinnedTools = Set(try container.decodeLenientTools(forKey: .pinnedTools) ?? [])
        bucketInterval = container.decodeLenient(SampleInterval.self, forKey: .bucketInterval)
        skillFocus = try container.decodeIfPresent(String.self, forKey: .skillFocus)
        if pinnedModels.remove("swe-2") != nil { pinnedModels.insert("swe-2 (kimi k3)") }
    }

    /// Periodo proprio nunca invertido: "De" depois de "Até" arrasta o outro
    /// junto (a faixa invertida em silencio mostrava o passado).
    mutating func keepScaleOrder(moved keyPath: AnyKeyPath) {
        if keyPath == \ChartPanel.scaleFrom, scaleTo < scaleFrom {
            scaleTo = scaleFrom
        } else if keyPath == \ChartPanel.scaleTo, scaleFrom > scaleTo {
            scaleFrom = scaleTo
        }
    }
}
