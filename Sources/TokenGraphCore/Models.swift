import Foundation

public enum ChartKind: String, CaseIterable, Identifiable, Codable, Sendable {
    case heatmap, line, bar, cumulative, stackedTools, models, modelLines, stackedModels

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .heatmap: "Mapa de calor"
        case .line: "Linha"
        case .bar: "Barras"
        case .cumulative: "Acumulado"
        case .stackedTools: "Barras por ferramenta"
        case .models: "Barras por modelo"
        case .modelLines: "Linhas por modelo"
        case .stackedModels: "Tokens por modelo"
        }
    }

    public var symbol: String {
        switch self {
        case .heatmap: "square.grid.3x3"
        case .line: "chart.xyaxis.line"
        case .bar: "chart.bar"
        case .cumulative: "chart.line.uptrend.xyaxis"
        case .stackedTools: "chart.bar.doc.horizontal"
        case .models: "cpu"
        case .modelLines: "chart.line.flattrend.xyaxis"
        case .stackedModels: "chart.bar.doc.horizontal.fill"
        }
    }
}

public enum ColorMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case brand
    case discreteBlue
    case discreteGreen
    case github
    case fire
    case ice
    case mono

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .brand: "Cores das ferramentas"
        case .discreteBlue: "Discreto azul"
        case .discreteGreen: "Discreto verde"
        case .github: "GitHub"
        case .fire: "Fogo"
        case .ice: "Gelo"
        case .mono: "Mono"
        }
    }
}

public enum PeriodPreset: String, CaseIterable, Identifiable, Codable, Sendable {
    case day, week, fifteenDays, month, threeMonths, sixMonths, year, custom

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .day: "1 dia"
        case .week: "1 semana"
        case .fifteenDays: "15 dias"
        case .month: "1 mês"
        case .threeMonths: "3 meses"
        case .sixMonths: "6 meses"
        case .year: "1 ano"
        case .custom: "Personalizado"
        }
    }

    public var duration: DateComponents? {
        switch self {
        case .day: DateComponents(day: -1)
        case .week: DateComponents(day: -7)
        case .fifteenDays: DateComponents(day: -15)
        case .month: DateComponents(month: -1)
        case .threeMonths: DateComponents(month: -3)
        case .sixMonths: DateComponents(month: -6)
        case .year: DateComponents(year: -1)
        case .custom: nil
        }
    }
}

public struct TokenEvent: Sendable, Hashable, Codable {
    public var date: Date
    public var tool: ToolID
    public var model: String
    public var input: Int
    public var output: Int
    public var cache: Int
    public var total: Int

    public init(date: Date, tool: ToolID, model: String = "", input: Int, output: Int, cache: Int = 0, total: Int) {
        self.date = date
        self.tool = tool
        self.model = model
        self.input = input
        self.output = output
        self.cache = cache
        self.total = total
    }
}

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

    public init(
        id: UUID = UUID(),
        title: String,
        kind: ChartKind,
        tools: Set<ToolID>,
        colorMode: ColorMode,
        usesCustomScale: Bool = false,
        scalePreset: PeriodPreset = .week,
        scaleFrom: Date = Calendar.current.date(byAdding: .day, value: -7, to: Date()) ?? Date(),
        scaleTo: Date = Date(),
        bestFit: Bool = false,
        logScale: Bool = false,
        hideZeroTools: Bool = true,
        isCollapsed: Bool = false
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
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        title = try container.decode(String.self, forKey: .title)
        kind = try container.decode(ChartKind.self, forKey: .kind)
        tools = try container.decode(Set<ToolID>.self, forKey: .tools)
        colorMode = try container.decode(ColorMode.self, forKey: .colorMode)
        usesCustomScale = try container.decodeIfPresent(Bool.self, forKey: .usesCustomScale) ?? false
        scalePreset = try container.decodeIfPresent(PeriodPreset.self, forKey: .scalePreset) ?? .week
        scaleFrom = try container.decodeIfPresent(Date.self, forKey: .scaleFrom)
            ?? Calendar.current.date(byAdding: .day, value: -7, to: Date())
            ?? Date()
        scaleTo = try container.decodeIfPresent(Date.self, forKey: .scaleTo) ?? Date()
        bestFit = try container.decodeIfPresent(Bool.self, forKey: .bestFit) ?? false
        logScale = try container.decodeIfPresent(Bool.self, forKey: .logScale) ?? false
        hideZeroTools = try container.decodeIfPresent(Bool.self, forKey: .hideZeroTools) ?? true
        isCollapsed = try container.decodeIfPresent(Bool.self, forKey: .isCollapsed) ?? false
    }
}

public struct ToolStatus: Sendable, Equatable, Codable {
    public var tool: ToolID
    public var available: Bool
    public var eventCount: Int
    public var input: Int
    public var output: Int
    public var total: Int
    public var warning: String?
    public var detail: String?

    public init(
        tool: ToolID, available: Bool, eventCount: Int, input: Int = 0, output: Int = 0, total: Int = 0,
        warning: String? = nil, detail: String? = nil
    ) {
        self.tool = tool
        self.available = available
        self.eventCount = eventCount
        self.input = input
        self.output = output
        self.total = total
        self.warning = warning
        self.detail = detail
    }
}

public struct TimeBucket: Identifiable, Sendable, Hashable {
    public var date: Date
    public var tool: ToolID
    public var tokens: Int
    public var id: String { "\(tool.rawValue)-\(date.timeIntervalSince1970)" }
    public init(date: Date, tool: ToolID, tokens: Int) {
        self.date = date
        self.tool = tool
        self.tokens = tokens
    }
}

public struct ModelPoint: Identifiable, Sendable, Hashable {
    public var date: Date
    public var model: String
    public var tokens: Int
    public var id: String { "\(model)-\(date.timeIntervalSince1970)" }
    public init(date: Date, model: String, tokens: Int) {
        self.date = date
        self.model = model
        self.tokens = tokens
    }
}

public struct ModelStat: Sendable, Equatable, Hashable {
    public var name: String
    public var tokens: Int

    public init(name: String, tokens: Int) {
        self.name = name
        self.tokens = tokens
    }
}

public struct HeatmapInsights: Sendable, Equatable {
    public var topModels: [ModelStat]
    public var recentModels: [ModelStat]
    public var recentWindowDays: Int
    public var longestStreak: Int
    public var currentStreak: Int

    public var mostUsed: ModelStat? { topModels.first }
    public var recentUsed: ModelStat? { recentModels.first }

    public init(
        topModels: [ModelStat] = [],
        recentModels: [ModelStat] = [],
        recentWindowDays: Int = 0,
        longestStreak: Int = 0,
        currentStreak: Int = 0
    ) {
        self.topModels = topModels
        self.recentModels = recentModels
        self.recentWindowDays = recentWindowDays
        self.longestStreak = longestStreak
        self.currentStreak = currentStreak
    }
}

public struct HeatmapCell: Identifiable, Sendable, Hashable {
    public var date: Date
    public var tokens: Int
    public var weekIndex: Int
    public var rowIndex: Int
    public var id: String { "\(weekIndex)-\(rowIndex)-\(date.timeIntervalSince1970)" }
    public init(date: Date, tokens: Int, weekIndex: Int, rowIndex: Int) {
        self.date = date
        self.tokens = tokens
        self.weekIndex = weekIndex
        self.rowIndex = rowIndex
    }
}

public enum BucketGranularity: Sendable {
    case hour
    case day
}

public struct UISnapshot: Equatable, Sendable {
    public var closedPanels: [ChartPanel] = []
    public var enabledTools: [String] = []
    public var disabledTools: [String] = []
    public var panels: [ChartPanel]
    public var preset: PeriodPreset
    public var customFrom: Date
    public var customTo: Date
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
        return ChartKind.allCases.map { kind in
            ChartPanel(
                title: kind == .stackedTools
                    ? "Tokens por ferramenta"
                    : (kind == .stackedModels ? "Tokens por modelo" : kind.title),
                kind: kind,
                tools: present,
                colorMode: settings.defaultColorMode,
                bestFit: settings.defaultBestFit,
                hideZeroTools: settings.hideZeroTools
            )
        }
    }
}
