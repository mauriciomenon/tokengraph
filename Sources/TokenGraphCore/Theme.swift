import SwiftUI

public enum AppTheme: String, CaseIterable, Identifiable, Codable, Equatable, Sendable {
    case system, light, dark
    case dracula, ayu, tokyoNight
    case gruvboxDark, gruvboxLight
    case githubDark, githubLight
    case solarizedDark, solarizedLight
    case catppuccinMocha, catppuccinLatte
    case nord, oneDark, monokai, rosePine, everforest, kanagawa
    case paper, mint, win98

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
        case .paper: "Paper"
        case .mint: "Mint"
        case .win98: "Win98"
        }
    }

    public var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light, .gruvboxLight, .githubLight, .solarizedLight, .catppuccinLatte,
            .paper, .mint, .win98: .light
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
        case .paper: Color(hex: 0xF7F5F0)
        case .mint: Color(hex: 0xF0FAF5)
        case .win98: Color(hex: 0x008080)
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
        case .paper: Color(hex: 0xFFFFFF)
        case .mint: Color(hex: 0xFFFFFF)
        case .win98: Color(hex: 0xC0C0C0)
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
        case .paper: Color(hex: 0x1C1B18)
        case .mint: Color(hex: 0x123B2E)
        case .win98: Color(hex: 0x000000)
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
        case .paper: Color(hex: 0x3B6EA5)
        case .mint: Color(hex: 0x10B981)
        case .win98: Color(hex: 0x000080)
        }
    }

    /// Rampa do heatmap quando o painel está em "Cores das ferramentas" com várias ferramentas.
    public func heatmapSteps(for scheme: ColorScheme) -> [Color] {
        // O tema automatico usa a rampa do proprio esquema de cor.
        let theme = self == .system ? (scheme == .dark ? AppTheme.dark : AppTheme.light) : self
        return theme.fixedHeatmapSteps
    }

    /// Rampas fixas por tema. Switch exaustivo: tema novo sem rampa NAO
    /// compila, em vez de travar no primeiro heatmap como ocorria com o
    /// dicionario anterior. .system chega aqui so depois de resolver o
    /// esquema; a entrada system repete a rampa clara para fechar o enum.
    private var fixedHeatmapSteps: [Color] {
        switch self {
        case .system, .light: [Color(hex: 0xBBF7D0), Color(hex: 0x4ADE80), Color(hex: 0x16A34A), Color(hex: 0x14532D)]
        case .dark: [Color(hex: 0x14532D), Color(hex: 0x16A34A), Color(hex: 0x4ADE80), Color(hex: 0xBBF7D0)]
        case .dracula: [Color(hex: 0x44475A), Color(hex: 0x6272A4), Color(hex: 0xBD93F9), Color(hex: 0xFF79C6)]
        case .ayu: [Color(hex: 0x1C252C), Color(hex: 0x39BAE6), Color(hex: 0xFFB454), Color(hex: 0xFF8F40)]
        case .tokyoNight: [Color(hex: 0x1F2335), Color(hex: 0x3D59A1), Color(hex: 0x7AA2F7), Color(hex: 0xBB9AF7)]
        case .gruvboxDark: [Color(hex: 0x3C3836), Color(hex: 0x689D6A), Color(hex: 0x8EC07C), Color(hex: 0xFE8019)]
        case .gruvboxLight: [Color(hex: 0xEBDBB2), Color(hex: 0xA89984), Color(hex: 0x689D6A), Color(hex: 0xAF3A03)]
        case .githubDark: [Color(hex: 0x161B22), Color(hex: 0x0E4429), Color(hex: 0x26A641), Color(hex: 0x39D353)]
        case .githubLight: [Color(hex: 0x9BE9A8), Color(hex: 0x40C463), Color(hex: 0x30A14E), Color(hex: 0x216E39)]
        case .solarizedDark: [Color(hex: 0x073642), Color(hex: 0x586E75), Color(hex: 0x268BD2), Color(hex: 0x2AA198)]
        case .solarizedLight: [Color(hex: 0xEEE8D5), Color(hex: 0x93A1A1), Color(hex: 0x268BD2), Color(hex: 0x859900)]
        case .catppuccinMocha: [Color(hex: 0x313244), Color(hex: 0x45475A), Color(hex: 0x89B4FA), Color(hex: 0xCBA6F7)]
        case .catppuccinLatte: [Color(hex: 0xE6E9EF), Color(hex: 0x9CA0B0), Color(hex: 0x1E66F5), Color(hex: 0x8839EF)]
        case .nord: [Color(hex: 0x3B4252), Color(hex: 0x4C566A), Color(hex: 0x88C0D0), Color(hex: 0x8FBCBB)]
        case .oneDark: [Color(hex: 0x21252B), Color(hex: 0x3E4451), Color(hex: 0x61AFEF), Color(hex: 0x98C379)]
        case .monokai: [Color(hex: 0x3E3D32), Color(hex: 0x75715E), Color(hex: 0xA6E22E), Color(hex: 0xFD971F)]
        case .rosePine: [Color(hex: 0x1F1D2E), Color(hex: 0x403D52), Color(hex: 0x9CCFD8), Color(hex: 0xEBBCBA)]
        case .everforest: [Color(hex: 0x343F44), Color(hex: 0x3D484D), Color(hex: 0x7FBBB3), Color(hex: 0xA7C080)]
        case .kanagawa: [Color(hex: 0x2A2A37), Color(hex: 0x54546D), Color(hex: 0x7E9CD8), Color(hex: 0x98BB6C)]
        case .paper: [Color(hex: 0xE6E2D6), Color(hex: 0xAFC4A2), Color(hex: 0x6FA07A), Color(hex: 0x2E5E4E)]
        case .mint: [Color(hex: 0xD9F5E6), Color(hex: 0x8FE3BE), Color(hex: 0x34B87F), Color(hex: 0x0B6B4A)]
        case .win98: [Color(hex: 0xDFDFDF), Color(hex: 0x9E9E9E), Color(hex: 0x5A5A5A), Color(hex: 0x000080)]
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
    public var showSidebarTools: Bool
    public var toolSort: ToolSortMode
    public var customToolOrder: [String]
    public var modelBarLimit: Int
    /// Itens de modelo e de ferramenta mostrados no mouse over do mapa de calor
    /// (0 desliga). Default 3 para nao poluir a celula.
    public var heatmapHoverTop: Int
    public var defaultColorMode: ColorMode
    public var defaultBestFit: Bool
    public var defaultChartKind: ChartKind
    public var disabledTools: [String]
    public var enabledTools: [String]
    /// Modelos desligados no seletor da sidebar: todos nascem ligados.
    public var disabledModels: [String]
    /// Ordem da lista de modelos da sidebar: por uso (padrao) ou alfabetica.
    public var modelSort: ToolSortMode
    /// Linhas exibidas de cara nos seletores da sidebar (0 esconde a lista).
    public var toolVisibleCount: Int
    public var modelVisibleCount: Int
    /// Linhas exibidas nos paineis de skills (teto de 12 no controle).
    public var skillVisibleCount: Int
    /// Linhas do exportador em lote (menu Edit > Exportar graficos).
    public var exportRows: [ChartExportRow]
    /// Atualizacao automatica em segundo plano (minutos); nil = desligada.
    /// Piso de 10 min e minimo adaptativo pelo tempo de varredura medido.
    public var autoRefreshMinutes: Int?
    public var hideZeroTools: Bool
    public var panelLayout: PanelLayout?
    /// Periodo escolhido pelo usuario: sobrevive a reabertura do app. Sem
    /// isto, cada abertura voltava ao padrao de 1 semana e o heatmap trocava
    /// de formato (diario/semanal) so porque os dados foram atualizados.
    public var periodPreset: PeriodPreset?
    public var customPeriodFrom: Date?
    public var customPeriodTo: Date?
    /// Origens extras indicadas pelo usuario na janela de ferramentas.
    public var customSources: [CustomSource]
    /// Migracao unica da 0.42: liga Log nos paineis verticais ja existentes.
    public var migratedVerticalLog: Bool
    /// Migracao unica da 0.78: rosa/magenta sai das colecoes salvas, para a
    /// paleta das preferencias bater com a cor desenhada nos graficos.
    public var migratedNoPinkColors: Bool
    /// Ordem personalizada dos graficos na organizacao automatica (rawValue
    /// de ChartKind). Vazio = ordem padrao.
    public var customPanelOrder: [String]

    public init(
        theme: AppTheme = .system,
        collections: [ColorCollection] = [ColorCollection.factoryDefaults()],
        activeCollectionID: UUID? = nil,
        showSidebarTools: Bool = true,
        toolSort: ToolSortMode = .usage,
        customToolOrder: [String] = ToolID.allCases.map(\.rawValue),
        modelBarLimit: Int = 12,
        heatmapHoverTop: Int = 3,
        defaultColorMode: ColorMode = .brand,
        defaultBestFit: Bool = false,
        defaultChartKind: ChartKind = .line,
        disabledTools: [String] = [],
        enabledTools: [String] = [],
        disabledModels: [String] = [],
        modelSort: ToolSortMode = .usage,
        toolVisibleCount: Int = 5,
        modelVisibleCount: Int = 6,
        skillVisibleCount: Int = 12,
        exportRows: [ChartExportRow] = ChartExportRow.factoryDefault(),
        autoRefreshMinutes: Int? = nil,
        hideZeroTools: Bool = true,
        panelLayout: PanelLayout? = nil,
        periodPreset: PeriodPreset? = nil,
        customPeriodFrom: Date? = nil,
        customPeriodTo: Date? = nil,
        customSources: [CustomSource] = [],
        migratedVerticalLog: Bool = false,
        migratedNoPinkColors: Bool = false,
        customPanelOrder: [String] = []
    ) {
        self.theme = theme
        self.collections = collections.isEmpty ? [ColorCollection.factoryDefaults()] : collections
        self.activeCollectionID = activeCollectionID ?? self.collections[0].id
        self.showSidebarTools = showSidebarTools
        self.toolSort = toolSort
        self.customToolOrder = customToolOrder.isEmpty ? ToolID.allCases.map(\.rawValue) : customToolOrder
        self.modelBarLimit = min(VisibleLimits.maximum, max(5, modelBarLimit))
        self.heatmapHoverTop = min(8, max(0, heatmapHoverTop))
        self.defaultColorMode = defaultColorMode
        self.defaultBestFit = defaultBestFit
        self.defaultChartKind = defaultChartKind
        self.disabledTools = disabledTools
        self.enabledTools = enabledTools
        self.disabledModels = disabledModels
        self.modelSort = modelSort
        self.toolVisibleCount = min(50, max(0, toolVisibleCount))
        self.modelVisibleCount = min(50, max(0, modelVisibleCount))
        self.skillVisibleCount = min(50, max(0, skillVisibleCount))
        self.exportRows = exportRows.isEmpty ? ChartExportRow.factoryDefault() : exportRows
        if let minutes = autoRefreshMinutes, minutes >= 10 {
            self.autoRefreshMinutes = minutes
        } else {
            self.autoRefreshMinutes = nil
        }
        self.hideZeroTools = hideZeroTools
        self.panelLayout = panelLayout
        self.periodPreset = periodPreset
        self.customPeriodFrom = customPeriodFrom
        self.customPeriodTo = customPeriodTo
        self.customSources = customSources
        self.migratedVerticalLog = migratedVerticalLog
        self.migratedNoPinkColors = migratedNoPinkColors
        self.customPanelOrder = customPanelOrder
        if !self.collections.contains(where: { $0.id == self.activeCollectionID }) {
            self.activeCollectionID = self.collections[0].id
        }
    }

    public init(from decoder: Decoder) throws {
        // Decode TOLERANTE dos campos de enum: `decodeIfPresent` so cobre chave
        // ausente; com chave presente e valor desconhecido (tema removido, painel
        // escrito por versao mais nova, config copiada entre maquinas) o decode
        // lancava, o `try?` do SettingsStore engolia e TODO o arquivo voltava ao
        // padrao: tema, colecoes, layout e periodo sem nenhum aviso.
        func tolerante<T: RawRepresentable>(_ chave: CodingKeys, _ padrao: T) -> T
        where T.RawValue == String {
            guard let bruto = try? container.decodeIfPresent(String.self, forKey: chave),
                  let valor = T(rawValue: bruto) else {
                if let bruto = try? container.decodeIfPresent(String.self, forKey: chave) {
                    AppLog.cache.notice(
                        "preferencia \(chave.stringValue, privacy: .public) com valor desconhecido (\(bruto, privacy: .public)); usando o padrao")
                }
                return padrao
            }
            return valor
        }
        let container = try decoder.container(keyedBy: CodingKeys.self)
        theme = tolerante(.theme, .system)
        let decoded =
            try container.decodeIfPresent([ColorCollection].self, forKey: .collections) ?? [
                ColorCollection.factoryDefaults()
            ]
        collections = decoded.isEmpty ? [ColorCollection.factoryDefaults()] : decoded
        activeCollectionID = try container.decodeIfPresent(UUID.self, forKey: .activeCollectionID) ?? collections[0].id
        showSidebarTools = try container.decodeIfPresent(Bool.self, forKey: .showSidebarTools) ?? true
        toolSort = tolerante(.toolSort, .usage)
        // Personalizada saiu das opcoes de ordenacao: valor antigo persistido
        // cai no padrao em vez de sobrar um modo sem entrada no seletor.
        if toolSort == .custom {
            toolSort = .usage
        }
        customToolOrder =
            try container.decodeIfPresent([String].self, forKey: .customToolOrder) ?? ToolID.allCases.map(\.rawValue)
        let decodedLimit = try container.decodeIfPresent(Int.self, forKey: .modelBarLimit) ?? 12
        modelBarLimit = min(12, max(5, decodedLimit))
        let decodedHover = try container.decodeIfPresent(Int.self, forKey: .heatmapHoverTop) ?? 3
        heatmapHoverTop = min(8, max(0, decodedHover))
        defaultColorMode = tolerante(.defaultColorMode, .brand)
        defaultBestFit = try container.decodeIfPresent(Bool.self, forKey: .defaultBestFit) ?? false
        defaultChartKind = tolerante(.defaultChartKind, .line)
        disabledTools = try container.decodeIfPresent([String].self, forKey: .disabledTools) ?? []
        enabledTools = try container.decodeIfPresent([String].self, forKey: .enabledTools) ?? []
        disabledModels = try container.decodeIfPresent([String].self, forKey: .disabledModels) ?? []
        // Renomeacao swe-2 -> swe-2 (kimi k3): chaves antigas migram.
        disabledModels = disabledModels.map { $0 == "swe-2" ? "swe-2 (kimi k3)" : $0 }
        modelSort = tolerante(.modelSort, .usage)
        let decodedTool = try container.decodeIfPresent(Int.self, forKey: .toolVisibleCount) ?? 5
        // Mesmo clamp do init memberwise: arquivo editado a mao com numero
        // negativo derrubava a sidebar em prefix(-1).
        toolVisibleCount = min(50, max(0, decodedTool))
        let decodedModel = try container.decodeIfPresent(Int.self, forKey: .modelVisibleCount) ?? 6
        modelVisibleCount = min(50, max(0, decodedModel))
        // Skills crescem pelo botao de exibir mais: aqui so o piso.
        let decodedSkill = try container.decodeIfPresent(Int.self, forKey: .skillVisibleCount) ?? 12
        // Mesmo teto sanitario do init memberwise: arquivo editado a mao com
        // 9999 inundava a lista e o seletor.
        skillVisibleCount = min(50, max(0, decodedSkill))
        let decodedAuto = try container.decodeIfPresent(Int.self, forKey: .autoRefreshMinutes)
        autoRefreshMinutes = decodedAuto.flatMap { $0 >= 10 ? $0 : nil }
        let decodedRows = try container.decodeIfPresent([ChartExportRow].self, forKey: .exportRows)
        exportRows = decodedRows ?? ChartExportRow.factoryDefault()
        if exportRows.isEmpty { exportRows = ChartExportRow.factoryDefault() }
        hideZeroTools = try container.decodeIfPresent(Bool.self, forKey: .hideZeroTools) ?? true
        panelLayout = try container.decodeIfPresent(PanelLayout.self, forKey: .panelLayout)
        periodPreset = try container.decodeIfPresent(PeriodPreset.self, forKey: .periodPreset)
        customPeriodFrom = try container.decodeIfPresent(Date.self, forKey: .customPeriodFrom)
        customPeriodTo = try container.decodeIfPresent(Date.self, forKey: .customPeriodTo)
        customSources = try container.decodeIfPresent([CustomSource].self, forKey: .customSources) ?? []
        migratedVerticalLog = try container.decodeIfPresent(Bool.self, forKey: .migratedVerticalLog) ?? false
        migratedNoPinkColors = try container.decodeIfPresent(Bool.self, forKey: .migratedNoPinkColors) ?? false
        customPanelOrder = try container.decodeIfPresent([String].self, forKey: .customPanelOrder) ?? []
        if !collections.contains(where: { $0.id == activeCollectionID }) {
            activeCollectionID = collections[0].id
        }
    }

    public var activeCollection: ColorCollection {
        collections.first { $0.id == activeCollectionID } ?? collections[0]
    }
}
