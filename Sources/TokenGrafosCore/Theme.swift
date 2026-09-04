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

    public var background: Color {
        switch self {
        case .system, .dark: Color(hex: 0x171717)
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
        case .system, .dark: Color(hex: 0x262626)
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

    public var text: Color {
        switch self {
        case .light, .githubLight: Color(hex: 0x0F172A)
        case .gruvboxLight: Color(hex: 0x3C3836)
        case .solarizedLight: Color(hex: 0x657B83)
        case .catppuccinLatte: Color(hex: 0x4C4F69)
        default: Color(hex: 0xF8FAFC)
        }
    }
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

    public init(theme: AppTheme = .system, collections: [ColorCollection] = [ColorCollection.factoryDefaults()], activeCollectionID: UUID? = nil) {
        self.theme = theme
        self.collections = collections.isEmpty ? [ColorCollection.factoryDefaults()] : collections
        self.activeCollectionID = activeCollectionID ?? self.collections[0].id
    }

    public var activeCollection: ColorCollection {
        collections.first { $0.id == activeCollectionID } ?? collections[0]
    }
}
