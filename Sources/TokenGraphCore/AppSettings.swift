import SwiftUI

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
    /// Atualizacao automatica em segundo plano (minutos); nil = padrao (60 min); 0 = desligada.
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
    /// Classes de origem desligadas (`UsageOrigin.Kind`): todas nascem ligadas.
    public var disabledOrigins: [String] = []
    /// Procura de ferramentas instaladas: 0 = a cada abertura do app; senao, no maximo uma vez a cada
    /// N dias (dia, semanas, meses), reaproveitando a ultima procura salva entre aberturas.
    public var toolDetectionDays: Int = 0 {
        didSet {
            if !Self.toolDetectionDayOptions.contains(toolDetectionDays) { toolDetectionDays = 0 }
        }
    }
    public static let toolDetectionDayOptions = [0, 1, 7, 14, 30, 90]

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
        self.modelBarLimit = min(VisibleLimits.maximum, max(VisibleLimits.minimumModelSeries, modelBarLimit))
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
        // 0 fica gravado (desligada pelo usuario); abaixo de 10 volta ao padrao (nil = 60 min).
        if let minutes = autoRefreshMinutes, minutes >= 10 || minutes == 0 {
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
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let theme = container.decodeLenient(AppTheme.self, forKey: .theme) ?? .system
        let toolSort = container.decodeLenient(ToolSortMode.self, forKey: .toolSort) ?? .usage
        let modelSort = container.decodeLenient(ToolSortMode.self, forKey: .modelSort) ?? .usage
        let colorMode = container.decodeLenient(ColorMode.self, forKey: .defaultColorMode) ?? .brand
        let chartKind = container.decodeLenient(ChartKind.self, forKey: .defaultChartKind) ?? .line
        let collectionValues =
            try container.decodeIfPresent([ColorCollection].self, forKey: .collections)
            ?? [ColorCollection.factoryDefaults()]
        let customOrder =
            try container.decodeIfPresent([String].self, forKey: .customToolOrder)
            ?? ToolID.allCases.map(\.rawValue)
        let disabledModels = try container.decodeIfPresent([String].self, forKey: .disabledModels) ?? []
        self.init(
            theme: theme,
            collections: collectionValues,
            activeCollectionID: try container.decodeIfPresent(UUID.self, forKey: .activeCollectionID),
            showSidebarTools: try container.decodeIfPresent(Bool.self, forKey: .showSidebarTools) ?? true,
            toolSort: toolSort == .custom ? .usage : toolSort,
            customToolOrder: customOrder,
            modelBarLimit: try container.decodeIfPresent(Int.self, forKey: .modelBarLimit) ?? 12,
            heatmapHoverTop: try container.decodeIfPresent(Int.self, forKey: .heatmapHoverTop) ?? 3,
            defaultColorMode: colorMode,
            defaultBestFit: try container.decodeIfPresent(Bool.self, forKey: .defaultBestFit) ?? false,
            defaultChartKind: chartKind,
            disabledTools: try container.decodeIfPresent([String].self, forKey: .disabledTools) ?? [],
            enabledTools: try container.decodeIfPresent([String].self, forKey: .enabledTools) ?? [],
            disabledModels: disabledModels.map { $0 == "swe-2" ? "swe-2 (kimi k3)" : $0 },
            modelSort: modelSort,
            toolVisibleCount: try container.decodeIfPresent(Int.self, forKey: .toolVisibleCount) ?? 5,
            modelVisibleCount: try container.decodeIfPresent(Int.self, forKey: .modelVisibleCount) ?? 6,
            skillVisibleCount: try container.decodeIfPresent(Int.self, forKey: .skillVisibleCount) ?? 12,
            exportRows: try container.decodeIfPresent([ChartExportRow].self, forKey: .exportRows)
                ?? ChartExportRow.factoryDefault(),
            autoRefreshMinutes: try container.decodeIfPresent(Int.self, forKey: .autoRefreshMinutes),
            hideZeroTools: try container.decodeIfPresent(Bool.self, forKey: .hideZeroTools) ?? true,
            panelLayout: try container.decodeIfPresent(PanelLayout.self, forKey: .panelLayout),
            periodPreset: try container.decodeIfPresent(PeriodPreset.self, forKey: .periodPreset),
            customPeriodFrom: try container.decodeIfPresent(Date.self, forKey: .customPeriodFrom),
            customPeriodTo: try container.decodeIfPresent(Date.self, forKey: .customPeriodTo),
            customSources: try container.decodeIfPresent([LenientElement<CustomSource>].self, forKey: .customSources)?
                .compactMap(\.value) ?? [],
            migratedVerticalLog: try container.decodeIfPresent(Bool.self, forKey: .migratedVerticalLog) ?? false,
            migratedNoPinkColors: try container.decodeIfPresent(Bool.self, forKey: .migratedNoPinkColors) ?? false,
            customPanelOrder: try container.decodeIfPresent([String].self, forKey: .customPanelOrder) ?? [])
        // O decode antigo preservava uma ordem explicitamente vazia.
        customToolOrder = customOrder
        disabledOrigins = try container.decodeIfPresent([String].self, forKey: .disabledOrigins) ?? []
        toolDetectionDays = try container.decodeIfPresent(Int.self, forKey: .toolDetectionDays) ?? 0
    }

    public var activeCollection: ColorCollection {
        collections.first { $0.id == activeCollectionID } ?? collections[0]
    }
}
