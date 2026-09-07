import Foundation
import SwiftUI

public enum ToolID: String, CaseIterable, Identifiable, Codable, Sendable, Hashable {
    case claude, codex, cursor, opencode, pi, gemini
    case omp, agy, hermes, grok, mimo, codewhale
    case vscode, cursorAgent, qcoder, devin, minicode, kimi
    case ccswitch, openclaude
    case cline, continueAgent, factory, kiro, openclaw, qwen, roo, copilot, aider
    case kilocode, minimax, augment, codeium, ccMirror, windsurf, amp
    case zcode

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .claude: "Claude Code"
        case .codex: "Codex"
        case .cursor: "Cursor"
        case .opencode: "Open Code"
        case .pi: "Pi"
        case .gemini: "Gemini CLI"
        case .omp: "Oh My Pi / OMP"
        case .agy: "Agy"
        case .hermes: "Hermes"
        case .grok: "Grok"
        case .mimo: "Mimo"
        case .codewhale: "CodeWhale"
        case .vscode: "VS Code"
        case .cursorAgent: "Cursor Agent"
        case .qcoder: "QCoder"
        case .devin: "Devin"
        case .minicode: "MiniCode"
        case .kimi: "Kimi CLI"
        case .ccswitch: "CCSwitch"
        case .openclaude: "OpenClaude"
        case .cline: "Cline"
        case .continueAgent: "Continue"
        case .factory: "Factory"
        case .kiro: "Kiro"
        case .openclaw: "OpenClaw"
        case .qwen: "Qwen CLI"
        case .roo: "Roo"
        case .copilot: "Copilot"
        case .aider: "Aider"
        case .kilocode: "Kilo Code"
        case .minimax: "MiniMax"
        case .augment: "Augment"
        case .codeium: "Codeium"
        case .ccMirror: "CC Mirror"
        case .windsurf: "Windsurf"
        case .amp: "Amp"
        case .zcode: "Zcode"
        }
    }

    public var defaultHex: UInt32 {
        switch self {
        case .claude: 0xD97757
        case .codex: 0x4F46E5
        case .cursor: 0xF97316
        case .opencode: 0x22D3EE
        case .pi: 0x10B981
        case .gemini: 0x4285F4
        case .omp: 0xF43F5E
        case .agy: 0xA855F7
        case .hermes: 0xEAB308
        case .grok: 0xA3A3A3
        case .mimo: 0x14B8A6
        case .codewhale: 0x0EA5E9
        case .vscode: 0x007ACC
        case .cursorAgent: 0xFB923C
        case .qcoder: 0x84CC16
        case .devin: 0x6366F1
        case .minicode: 0xF59E0B
        case .kimi: 0xF472B6
        case .ccswitch: 0x94A3B8
        case .openclaude: 0xEA580C
        case .cline: 0x38BDF8
        case .continueAgent: 0x22C55E
        case .factory: 0x78716C
        case .kiro: 0xC084FC
        case .openclaw: 0xFB7185
        case .qwen: 0x6366F1
        case .roo: 0xFBBF24
        case .copilot: 0xA855F7
        case .aider: 0x2DD4BF
        case .kilocode: 0xF43F5E
        case .minimax: 0xEF4444
        case .augment: 0x8B5CF6
        case .codeium: 0x06B6D4
        case .ccMirror: 0x64748B
        case .windsurf: 0x0EA5E9
        case .amp: 0xE11D48
        case .zcode: 0x65A30D
        }
    }

    public var sessionRoots: [URL] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        switch self {
        case .claude:
            return [home.appendingPathComponent(".claude/projects"), home.appendingPathComponent(".config/claude/projects")]
        case .codex:
            return [home.appendingPathComponent(".codex/sessions"), home.appendingPathComponent(".codex/archived_sessions")]
        case .cursor:
            return []
        case .opencode:
            return [home.appendingPathComponent(".local/share/opencode")]
        case .pi:
            return [home.appendingPathComponent(".pi/agent/sessions")]
        case .gemini:
            return [home.appendingPathComponent(".gemini/tmp")]
        case .omp:
            return [home.appendingPathComponent(".omp/agent/sessions")]
        case .agy:
            return [home.appendingPathComponent(".agy")]
        case .hermes:
            return [home.appendingPathComponent(".hermes/state.db")]
        case .grok:
            return [home.appendingPathComponent(".grok/sessions")]
        case .mimo:
            return [home.appendingPathComponent(".mimo"), home.appendingPathComponent(".mimocode")]
        case .codewhale:
            return [home.appendingPathComponent(".codewhale/sessions")]
        case .vscode:
            return [home.appendingPathComponent("Library/Application Support/Code/User/globalStorage/github.copilot-chat")]
        case .cursorAgent:
            return [home.appendingPathComponent(".local/share/cursor-agent")]
        case .qcoder:
            return [home.appendingPathComponent(".qcoder")]
        case .devin:
            return [home.appendingPathComponent(".devin")]
        case .minicode:
            return [home.appendingPathComponent(".minicode")]
        case .kimi:
            return [home.appendingPathComponent(".kimi/sessions"), home.appendingPathComponent(".kimi/user-history")]
        case .ccswitch:
            return [
                home.appendingPathComponent(".ccswitch"),
                home.appendingPathComponent(".cc-switch"),
                home.appendingPathComponent(".config/ccswitch"),
            ]
        case .openclaude:
            return [home.appendingPathComponent(".openclaude"), home.appendingPathComponent(".config/openclaude")]
        case .cline:
            return [home.appendingPathComponent(".cline")]
        case .continueAgent:
            return [home.appendingPathComponent(".continue")]
        case .factory:
            return [home.appendingPathComponent(".factory")]
        case .kiro:
            return [home.appendingPathComponent(".kiro")]
        case .openclaw:
            return [home.appendingPathComponent(".openclaw")]
        case .qwen:
            return [home.appendingPathComponent(".qwen")]
        case .roo:
            return [home.appendingPathComponent(".roo")]
        case .copilot:
            return [home.appendingPathComponent(".copilot")]
        case .aider:
            return [home.appendingPathComponent(".aider-desk"), home.appendingPathComponent(".aider")]
        case .kilocode:
            return [home.appendingPathComponent(".kilocode")]
        case .minimax:
            return [
                home.appendingPathComponent(".minimax"),
                home.appendingPathComponent(".minimax-agent"),
                home.appendingPathComponent(".minimax-code"),
            ]
        case .augment:
            return [home.appendingPathComponent(".augment")]
        case .codeium:
            return [home.appendingPathComponent(".codeium")]
        case .ccMirror:
            return [home.appendingPathComponent(".cc-mirror")]
        case .windsurf:
            return [
                home.appendingPathComponent(".windsurf"),
                home.appendingPathComponent("Library/Application Support/Windsurf"),
            ]
        case .amp:
            return [home.appendingPathComponent(".amp")]
        case .zcode:
            return [home.appendingPathComponent(".zcode/cli/db/db.sqlite"), home.appendingPathComponent(".zcode/cli/agents")]
        }
    }

    public var isPresentOnDisk: Bool {
        if self == .cursor {
            let db = FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Library/Application Support/Cursor/User/globalStorage/state.vscdb")
            return FileManager.default.fileExists(atPath: db.path)
        }
        return sessionRoots.contains { FileManager.default.fileExists(atPath: $0.path) }
    }
}

public enum ChartKind: String, CaseIterable, Identifiable, Codable, Sendable {
    case heatmap, line, bar, cumulative, stackedTools, models, modelLines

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
        hideZeroTools: Bool = false,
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
        hideZeroTools = try container.decodeIfPresent(Bool.self, forKey: .hideZeroTools) ?? false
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
    public var detail: String? = nil

    public init(tool: ToolID, available: Bool, eventCount: Int, input: Int = 0, output: Int = 0, total: Int = 0, warning: String? = nil, detail: String? = nil) {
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

public extension ChartPanel {
    static func defaultLayout(available: Set<ToolID>) -> [ChartPanel] {
        let present = available.isEmpty ? Set(ToolID.allCases) : available
        return [
            ChartPanel(title: "Mapa de calor", kind: .heatmap, tools: present, colorMode: .brand),
            ChartPanel(title: "Linha", kind: .line, tools: present, colorMode: .brand),
            ChartPanel(title: "Barras", kind: .bar, tools: present, colorMode: .brand),
            ChartPanel(title: "Acumulado", kind: .cumulative, tools: present, colorMode: .discreteBlue),
            ChartPanel(title: "Tokens por ferramenta", kind: .stackedTools, tools: present, colorMode: .brand),
            ChartPanel(title: "Barras por modelo", kind: .models, tools: present, colorMode: .brand),
            ChartPanel(title: "Linhas por modelo", kind: .modelLines, tools: present, colorMode: .brand),
        ]
    }
}
