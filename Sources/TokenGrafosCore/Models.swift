import Foundation
import SwiftUI

public enum ToolID: String, CaseIterable, Identifiable, Codable, Sendable, Hashable {
    case claude
    case codex
    case cursor
    case opencode
    case pi
    case gemini

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .claude: "Claude Code"
        case .codex: "Codex"
        case .cursor: "Cursor"
        case .opencode: "Open Code"
        case .pi: "Pi"
        case .gemini: "Gemini CLI"
        }
    }
}

public enum ChartKind: String, CaseIterable, Identifiable, Codable, Sendable {
    case heatmap
    case line
    case bar
    case cumulative
    case stackedTools

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .heatmap: "Mapa de calor"
        case .line: "Linha"
        case .bar: "Barras"
        case .cumulative: "Acumulado"
        case .stackedTools: "Barras por ferramenta"
        }
    }
}

public enum ColorMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case discrete
    case brand

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .discrete: "Discreto (1–2 cores)"
        case .brand: "Cores das ferramentas"
        }
    }
}

public enum PeriodPreset: String, CaseIterable, Identifiable, Sendable {
    case day
    case week
    case fifteenDays
    case month
    case threeMonths
    case sixMonths
    case year
    case custom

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

public struct TokenEvent: Sendable, Hashable {
    public var date: Date
    public var tool: ToolID
    public var model: String
    public var input: Int
    public var output: Int
    public var cache: Int
    public var total: Int

    public init(
        date: Date,
        tool: ToolID,
        model: String = "",
        input: Int,
        output: Int,
        cache: Int = 0,
        total: Int
    ) {
        self.date = date
        self.tool = tool
        self.model = model
        self.input = input
        self.output = output
        self.cache = cache
        self.total = total
    }
}

public struct ChartPanel: Identifiable, Equatable, Sendable {
    public var id: UUID
    public var title: String
    public var kind: ChartKind
    public var tools: Set<ToolID>
    public var colorMode: ColorMode

    public init(
        id: UUID = UUID(),
        title: String,
        kind: ChartKind,
        tools: Set<ToolID>,
        colorMode: ColorMode
    ) {
        self.id = id
        self.title = title
        self.kind = kind
        self.tools = tools
        self.colorMode = colorMode
    }
}

public struct ToolStatus: Sendable, Equatable {
    public var tool: ToolID
    public var available: Bool
    public var eventCount: Int
    public var warning: String?

    public init(tool: ToolID, available: Bool, eventCount: Int, warning: String? = nil) {
        self.tool = tool
        self.available = available
        self.eventCount = eventCount
        self.warning = warning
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

public struct HeatmapCell: Identifiable, Sendable, Hashable {
    public var date: Date
    public var tokens: Int
    public var weekIndex: Int
    public var rowIndex: Int

    public var id: TimeInterval { date.timeIntervalSince1970 }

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

public extension ChartPanel {
    static func defaultLayout(available: Set<ToolID>) -> [ChartPanel] {
        let present = available.isEmpty ? Set(ToolID.allCases) : available
        let two = Array(present.prefix(2))
        let three = Array(present.prefix(3))
        return [
            ChartPanel(
                title: "Mapa de calor — todas",
                kind: .heatmap,
                tools: present,
                colorMode: .brand
            ),
            ChartPanel(
                title: "Linha — \(two.map(\.title).joined(separator: " + "))",
                kind: .line,
                tools: Set(two),
                colorMode: .brand
            ),
            ChartPanel(
                title: "Barras — \(three.map(\.title).joined(separator: " + "))",
                kind: .bar,
                tools: Set(three),
                colorMode: .brand
            ),
            ChartPanel(
                title: "Acumulado — todas",
                kind: .cumulative,
                tools: present,
                colorMode: .discrete
            ),
            ChartPanel(
                title: "Tokens por ferramenta",
                kind: .stackedTools,
                tools: present,
                colorMode: .brand
            ),
        ]
    }
}
