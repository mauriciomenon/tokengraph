import SwiftUI

public enum AppTheme: String, CaseIterable, Identifiable, Codable, Equatable, Sendable {
    case system, light, dark
    case dracula, ayu, tokyoNight
    case gruvboxDark, gruvboxLight
    case githubDark, githubLight
    case solarizedDark, solarizedLight
    case catppuccinMocha, catppuccinLatte
    case nord, oneDark, monokai, rosePine, everforest, kanagawa

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .system: "Sistema"
        case .light: "Claro"
        case .dark: "Escuro"
        case .dracula: "Dracula"
        case .ayu: "Ayu"
        case .tokyoNight: "Tokyo Night"
        case .gruvboxDark: "Gruvbox Dark"
        case .gruvboxLight: "Gruvbox Light"
        case .githubDark: "GitHub Dark"
        case .githubLight: "GitHub Light"
        case .solarizedDark: "Solarized Dark"
        case .solarizedLight: "Solarized Light"
        case .catppuccinMocha: "Catppuccin Mocha"
        case .catppuccinLatte: "Catppuccin Latte"
        case .nord: "Nord"
        case .oneDark: "One Dark"
        case .monokai: "Monokai"
        case .rosePine: "Rosé Pine"
        case .everforest: "Everforest"
        case .kanagawa: "Kanagawa"
        }
    }

    public var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light, .gruvboxLight, .githubLight, .solarizedLight, .catppuccinLatte: .light
        default: .dark
        }
    }

    public var errorColor: Color {
        if self == .system { return .red }
        return colorScheme == .light ? Color(hex: 0xB42318) : Color(hex: 0xFF8A80)
    }

    public var background: Color {
        switch self {
        case .system: Color(nsColor: .windowBackgroundColor)
        case .dark: Color(hex: 0x171717)
        case .light: Color(hex: 0xF8FAFC)
        case .dracula: Color(hex: 0x282A36)
        case .ayu: Color(hex: 0x0F1419)
        case .tokyoNight: Color(hex: 0x1A1B26)
        case .gruvboxDark: Color(hex: 0x282828)
        case .gruvboxLight: Color(hex: 0xFBF1C7)
        case .githubDark: Color(hex: 0x0D1117)
        case .githubLight: Color(hex: 0xFFFFFF)
        case .solarizedDark: Color(hex: 0x002B36)
        case .solarizedLight: Color(hex: 0xFDF6E3)
        case .catppuccinMocha: Color(hex: 0x1E1E2E)
        case .catppuccinLatte: Color(hex: 0xEFF1F5)
        case .nord: Color(hex: 0x2E3440)
        case .oneDark: Color(hex: 0x282C34)
        case .monokai: Color(hex: 0x272822)
        case .rosePine: Color(hex: 0x191724)
        case .everforest: Color(hex: 0x2D353B)
        case .kanagawa: Color(hex: 0x1F1F28)
        }
    }

    public var card: Color {
        switch self {
        case .system: Color(nsColor: .controlBackgroundColor)
        case .dark: Color(hex: 0x262626)
        case .light: Color(hex: 0xFFFFFF)
        case .dracula: Color(hex: 0x21222C)
        case .ayu: Color(hex: 0x1B212A)
        case .tokyoNight: Color(hex: 0x24283B)
        case .gruvboxDark: Color(hex: 0x3C3836)
        case .gruvboxLight: Color(hex: 0xEBDBB2)
        case .githubDark: Color(hex: 0x161B22)
        case .githubLight: Color(hex: 0xF6F8FA)
        case .solarizedDark: Color(hex: 0x073642)
        case .solarizedLight: Color(hex: 0xEEE8D5)
        case .catppuccinMocha: Color(hex: 0x313244)
        case .catppuccinLatte: Color(hex: 0xE6E9EF)
        case .nord: Color(hex: 0x3B4252)
        case .oneDark: Color(hex: 0x21252B)
        case .monokai: Color(hex: 0x3E3D32)
        case .rosePine: Color(hex: 0x1F1D2E)
        case .everforest: Color(hex: 0x343F44)
        case .kanagawa: Color(hex: 0x2A2A37)
        }
    }

    /// Borda de cabelo ao redor do card do painel: linha fina de separacao
    /// que acompanha o tema (branco translucido nos escuros, cinza nos claros).
    public var cardBorder: Color {
        switch self {
        case .system: Color(nsColor: .separatorColor)
        default: colorScheme == .light ? Color.black.opacity(0.10) : Color.white.opacity(0.14)
        }
    }

    public var text: Color {
        switch self {
        case .system: .primary
        case .light, .githubLight: Color(hex: 0x0F172A)
        case .gruvboxLight: Color(hex: 0x3C3836)
        case .solarizedLight: Color(hex: 0x657B83)
        case .catppuccinLatte: Color(hex: 0x4C4F69)
        default: Color(hex: 0xF8FAFC)
        }
    }

    /// Cor de destaque do tema (gráfico de modelos, acentos fora das cores de ferramenta).
    public var accent: Color {
        switch self {
        case .system, .dark, .light: .accentColor
        case .dracula: Color(hex: 0xBD93F9)
        case .ayu: Color(hex: 0xFF8F40)
        case .tokyoNight: Color(hex: 0x7AA2F7)
        case .gruvboxDark: Color(hex: 0xFE8019)
        case .gruvboxLight: Color(hex: 0xAF3A03)
        case .githubDark: Color(hex: 0x39D353)
        case .githubLight: Color(hex: 0x216E39)
        case .solarizedDark, .solarizedLight: Color(hex: 0x268BD2)
        case .catppuccinMocha: Color(hex: 0xCBA6F7)
        case .catppuccinLatte: Color(hex: 0x1E66F5)
        case .nord: Color(hex: 0x88C0D0)
        case .oneDark: Color(hex: 0x61AFEF)
        case .monokai: Color(hex: 0xA6E22E)
        case .rosePine: Color(hex: 0x9CCFD8)
        case .everforest: Color(hex: 0x7FBBB3)
        case .kanagawa: Color(hex: 0x7E9CD8)
        }
    }

    /// Rampa do heatmap quando o painel está em "Cores das ferramentas" com várias ferramentas.
    public func heatmapSteps(for scheme: ColorScheme) -> [Color] {
        if self == .system {
            return (scheme == .dark ? AppTheme.dark : AppTheme.light).heatmapSteps(for: scheme)
        }
        return Self.heatmapColors[self]!
    }

    private static let heatmapColors: [AppTheme: [Color]] = [
        .dark: [Color(hex: 0x14532D), Color(hex: 0x16A34A), Color(hex: 0x4ADE80), Color(hex: 0xBBF7D0)],
        .light: [Color(hex: 0xBBF7D0), Color(hex: 0x4ADE80), Color(hex: 0x16A34A), Color(hex: 0x14532D)],
        .dracula: [Color(hex: 0x44475A), Color(hex: 0x6272A4), Color(hex: 0xBD93F9), Color(hex: 0xFF79C6)],
        .ayu: [Color(hex: 0x1C252C), Color(hex: 0x39BAE6), Color(hex: 0xFFB454), Color(hex: 0xFF8F40)],
        .tokyoNight: [Color(hex: 0x1F2335), Color(hex: 0x3D59A1), Color(hex: 0x7AA2F7), Color(hex: 0xBB9AF7)],
        .gruvboxDark: [Color(hex: 0x3C3836), Color(hex: 0x689D6A), Color(hex: 0x8EC07C), Color(hex: 0xFE8019)],
        .gruvboxLight: [Color(hex: 0xEBDBB2), Color(hex: 0xA89984), Color(hex: 0x689D6A), Color(hex: 0xAF3A03)],
        .githubDark: [Color(hex: 0x161B22), Color(hex: 0x0E4429), Color(hex: 0x26A641), Color(hex: 0x39D353)],
        .githubLight: [Color(hex: 0x9BE9A8), Color(hex: 0x40C463), Color(hex: 0x30A14E), Color(hex: 0x216E39)],
        .solarizedDark: [Color(hex: 0x073642), Color(hex: 0x586E75), Color(hex: 0x268BD2), Color(hex: 0x2AA198)],
        .solarizedLight: [Color(hex: 0xEEE8D5), Color(hex: 0x93A1A1), Color(hex: 0x268BD2), Color(hex: 0x859900)],
        .catppuccinMocha: [Color(hex: 0x313244), Color(hex: 0x45475A), Color(hex: 0x89B4FA), Color(hex: 0xCBA6F7)],
        .catppuccinLatte: [Color(hex: 0xE6E9EF), Color(hex: 0x9CA0B0), Color(hex: 0x1E66F5), Color(hex: 0x8839EF)],
        .nord: [Color(hex: 0x3B4252), Color(hex: 0x4C566A), Color(hex: 0x88C0D0), Color(hex: 0x8FBCBB)],
        .oneDark: [Color(hex: 0x21252B), Color(hex: 0x3E4451), Color(hex: 0x61AFEF), Color(hex: 0x98C379)],
        .monokai: [Color(hex: 0x3E3D32), Color(hex: 0x75715E), Color(hex: 0xA6E22E), Color(hex: 0xFD971F)],
        .rosePine: [Color(hex: 0x1F1D2E), Color(hex: 0x403D52), Color(hex: 0x9CCFD8), Color(hex: 0xEBBCBA)],
        .everforest: [Color(hex: 0x343F44), Color(hex: 0x3D484D), Color(hex: 0x7FBBB3), Color(hex: 0xA7C080)],
        .kanagawa: [Color(hex: 0x2A2A37), Color(hex: 0x54546D), Color(hex: 0x7E9CD8), Color(hex: 0x98BB6C)]
    ]
}

public struct ColorCollection: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var hexByTool: [String: String]

    public init(id: UUID = UUID(), name: String, hexByTool: [String: String]) {
        self.id = id
        self.name = name
        self.hexByTool = hexByTool
    }

    public static func factoryDefaults() -> ColorCollection {
        var hex: [String: String] = [:]
        for tool in ToolID.allCases {
            hex[tool.rawValue] = String(format: "%06X", tool.defaultHex)
        }
        return ColorCollection(name: "Padrão", hexByTool: hex)
    }
}

public struct AppSettings: Codable, Equatable, Sendable {
    public var theme: AppTheme
    public var collections: [ColorCollection]
    public var activeCollectionID: UUID
    public var showPanelTools: Bool
    public var showSidebarTools: Bool
    public var toolSort: ToolSortMode
    public var customToolOrder: [String]
    public var modelBarLimit: Int
    public var defaultColorMode: ColorMode
    public var defaultBestFit: Bool
    public var defaultChartKind: ChartKind
    public var disabledTools: [String]
    public var enabledTools: [String]
    public var hideZeroTools: Bool
    public var panelLayout: PanelLayout?
    /// Origens extras indicadas pelo usuario na janela de ferramentas.
    public var customSources: [CustomSource]
    /// Migracao unica da 0.42: liga Log nos paineis verticais ja existentes.
    public var migratedVerticalLog: Bool

    public init(
        theme: AppTheme = .system,
        collections: [ColorCollection] = [ColorCollection.factoryDefaults()],
        activeCollectionID: UUID? = nil,
        showPanelTools: Bool = true,
        showSidebarTools: Bool = true,
        toolSort: ToolSortMode = .usage,
        customToolOrder: [String] = ToolID.allCases.map(\.rawValue),
        modelBarLimit: Int = 12,
        defaultColorMode: ColorMode = .brand,
        defaultBestFit: Bool = false,
        defaultChartKind: ChartKind = .line,
        disabledTools: [String] = [],
        enabledTools: [String] = [],
        hideZeroTools: Bool = true,
        panelLayout: PanelLayout? = nil,
        customSources: [CustomSource] = [],
        migratedVerticalLog: Bool = false
    ) {
        self.theme = theme
        self.collections = collections.isEmpty ? [ColorCollection.factoryDefaults()] : collections
        self.activeCollectionID = activeCollectionID ?? self.collections[0].id
        self.showPanelTools = showPanelTools
        self.showSidebarTools = showSidebarTools
        self.toolSort = toolSort
        self.customToolOrder = customToolOrder.isEmpty ? ToolID.allCases.map(\.rawValue) : customToolOrder
        self.modelBarLimit = min(12, max(5, modelBarLimit))
        self.defaultColorMode = defaultColorMode
        self.defaultBestFit = defaultBestFit
        self.defaultChartKind = defaultChartKind
        self.disabledTools = disabledTools
        self.enabledTools = enabledTools
        self.hideZeroTools = hideZeroTools
        self.panelLayout = panelLayout
        self.customSources = customSources
        self.migratedVerticalLog = migratedVerticalLog
        if !self.collections.contains(where: { $0.id == self.activeCollectionID }) {
            self.activeCollectionID = self.collections[0].id
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        theme = try container.decodeIfPresent(AppTheme.self, forKey: .theme) ?? .system
        let decoded =
            try container.decodeIfPresent([ColorCollection].self, forKey: .collections) ?? [
                ColorCollection.factoryDefaults()
            ]
        collections = decoded.isEmpty ? [ColorCollection.factoryDefaults()] : decoded
        activeCollectionID = try container.decodeIfPresent(UUID.self, forKey: .activeCollectionID) ?? collections[0].id
        showPanelTools = try container.decodeIfPresent(Bool.self, forKey: .showPanelTools) ?? true
        showSidebarTools = try container.decodeIfPresent(Bool.self, forKey: .showSidebarTools) ?? true
        toolSort = try container.decodeIfPresent(ToolSortMode.self, forKey: .toolSort) ?? .usage
        customToolOrder =
            try container.decodeIfPresent([String].self, forKey: .customToolOrder) ?? ToolID.allCases.map(\.rawValue)
        let decodedLimit = try container.decodeIfPresent(Int.self, forKey: .modelBarLimit) ?? 12
        modelBarLimit = min(12, max(5, decodedLimit))
        defaultColorMode = try container.decodeIfPresent(ColorMode.self, forKey: .defaultColorMode) ?? .brand
        defaultBestFit = try container.decodeIfPresent(Bool.self, forKey: .defaultBestFit) ?? false
        defaultChartKind = try container.decodeIfPresent(ChartKind.self, forKey: .defaultChartKind) ?? .line
        disabledTools = try container.decodeIfPresent([String].self, forKey: .disabledTools) ?? []
        enabledTools = try container.decodeIfPresent([String].self, forKey: .enabledTools) ?? []
        hideZeroTools = try container.decodeIfPresent(Bool.self, forKey: .hideZeroTools) ?? true
        panelLayout = try container.decodeIfPresent(PanelLayout.self, forKey: .panelLayout)
        customSources = try container.decodeIfPresent([CustomSource].self, forKey: .customSources) ?? []
        migratedVerticalLog = try container.decodeIfPresent(Bool.self, forKey: .migratedVerticalLog) ?? false
        if !collections.contains(where: { $0.id == activeCollectionID }) {
            activeCollectionID = collections[0].id
        }
    }

    public var activeCollection: ColorCollection {
        collections.first { $0.id == activeCollectionID } ?? collections[0]
    }
}
