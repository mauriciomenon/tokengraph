import Foundation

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

/// Periodos em duas semanticas: correntes (Hoje, Mes atual, Ano atual comecam
/// a 0h local) e janelas moveis (Ultimas 24 h, 7, 30 ou 365 dias contam para
/// tras a partir de agora). Os dois sao validos e ficam lado a lado no menu;
/// correntes agrupam no fim, antes do Personalizado.
public enum PeriodPreset: String, CaseIterable, Identifiable, Codable, Sendable {
    case today, last24h, last7d, fifteenDays, last30d, threeMonths, sixMonths, last365d
    case currentMonth, currentYear, custom

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .today: "Hoje"
        case .last24h: "Últimas 24 h"
        case .last7d: "Últimos 7 dias"
        case .fifteenDays: "15 dias"
        case .last30d: "Últimos 30 dias"
        case .threeMonths: "3 meses"
        case .sixMonths: "6 meses"
        case .currentMonth: "Mês atual"
        case .last365d: "Últimos 365 dias"
        case .currentYear: "Ano atual"
        case .custom: "Personalizado"
        }
    }

    /// Duracao das janelas moveis, contada para tras a partir de agora.
    /// Dias e meses seguem o calendario; 24 h e duracao fixa de relogio, nao
    /// o dia civil que encolhe ou cresce na virada de DST.
    public var duration: DateComponents? {
        switch self {
        case .last7d: DateComponents(day: -7)
        case .fifteenDays: DateComponents(day: -15)
        case .last30d: DateComponents(day: -30)
        case .threeMonths: DateComponents(month: -3)
        case .sixMonths: DateComponents(month: -6)
        case .last365d: DateComponents(day: -365)
        case .today, .currentMonth, .currentYear, .custom, .last24h: nil
        }
    }

    /// Janela movil medida em segundos exatos; hoje so as ultimas 24 h.
    public var fixedSeconds: TimeInterval? {
        switch self {
        case .last24h: 86400
        default: nil
        }
    }

    /// Inicio dos periodos correntes a 0h local: hoje, dia 1 do mes e
    /// 1 de janeiro. Presets de janela movel e custom nao tem ancora.
    public func currentStart(_ now: Date = Date(), calendar: Calendar = .current) -> Date? {
        switch self {
        case .today:
            calendar.startOfDay(for: now)
        case .currentMonth:
            calendar.date(from: calendar.dateComponents([.year, .month], from: now))
        case .currentYear:
            calendar.date(from: calendar.dateComponents([.year], from: now))
        default:
            nil
        }
    }

    /// Valores gravados por versoes antigas viram o preset equivalente da
    /// semantica nova, para preferencias e layout salvos continuarem validos.
    public static func migrated(rawValue: String) -> PeriodPreset {
        switch rawValue {
        case "day": .last24h
        case "week": .last7d
        case "month": .last30d
        case "year": .last365d
        default: PeriodPreset(rawValue: rawValue) ?? .last7d
        }
    }

    public init(from decoder: Decoder) throws {
        let raw = (try? decoder.singleValueContainer().decode(String.self)) ?? ""
        let preset = Self.migrated(rawValue: raw)
        if preset == .last7d, raw != "last7d", raw != "week" {
            // Valor fora do catalogo nao deve passar despercebido: cache ou
            // layout gravados com problema continuam trazendo o fallback.
            AppLog.cache.notice("periodo desconhecido \(raw, privacy: .public); usando Ultimos 7 dias")
        }
        self = preset
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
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
    /// Modelos fixados pelo usuario no menu do painel: entram no grafico mesmo
    /// abaixo do corte de 1% ou do limite de linhas.
    public var pinnedModels: Set<String>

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
        pinnedModels: Set<String> = []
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
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        title = try container.decode(String.self, forKey: .title)
        kind = try container.decode(ChartKind.self, forKey: .kind)
        tools = try container.decode(Set<ToolID>.self, forKey: .tools)
        colorMode = try container.decode(ColorMode.self, forKey: .colorMode)
        usesCustomScale = try container.decodeIfPresent(Bool.self, forKey: .usesCustomScale) ?? false
        scalePreset = try container.decodeIfPresent(PeriodPreset.self, forKey: .scalePreset) ?? .last7d
        scaleFrom = try container.decodeIfPresent(Date.self, forKey: .scaleFrom)
            ?? Calendar.current.date(byAdding: .day, value: -7, to: Date())
            ?? Date()
        scaleTo = try container.decodeIfPresent(Date.self, forKey: .scaleTo) ?? Date()
        bestFit = try container.decodeIfPresent(Bool.self, forKey: .bestFit) ?? false
        logScale = try container.decodeIfPresent(Bool.self, forKey: .logScale) ?? false
        hideZeroTools = try container.decodeIfPresent(Bool.self, forKey: .hideZeroTools) ?? true
        isCollapsed = try container.decodeIfPresent(Bool.self, forKey: .isCollapsed) ?? false
        pinnedModels = try container.decodeIfPresent(Set<String>.self, forKey: .pinnedModels) ?? []
        if pinnedModels.remove("swe-2") != nil { pinnedModels.insert("swe-2 (kimi k3)") }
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

extension ChartPanel {
    /// Titulo de painel sob guarda: colagens acidentais (respostas de IA,
    /// texto corrido) nao podem virar titulo de grafico. Sem quebra de linha,
    /// travessao vira hifen, espacos colapsados, limite de 80; vale na edicao
    /// e no carregamento do layout persistido.
    public static func sanitizedTitle(_ text: String, limit: Int = 80) -> String {
        var cleaned = text
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\t", with: " ")
            .replacingOccurrences(of: "—", with: "-")
            .replacingOccurrences(of: "–", with: "-")
        while cleaned.contains("  ") {
            cleaned = cleaned.replacingOccurrences(of: "  ", with: " ")
        }
        cleaned = cleaned.trimmingCharacters(in: .whitespaces)
        if cleaned.count > limit {
            cleaned = String(cleaned.prefix(limit - 1)) + "…"
        }
        return cleaned
    }

    /// Titulo aceito para o painel: um NOME curto; colagem que enche o limite
    /// ou vazio volta ao titulo padrao do tipo (o slop real da 0.49).
    public static func acceptedTitle(_ text: String, kind: ChartKind, limit: Int = 80) -> String {
        let cleaned = sanitizedTitle(text, limit: limit)
        // Fragmento curto e todo minusculo e acidente de digitacao (o heatmap
        // real ficou com "np" e depois com "cil"); sigla curta ("API", "IA") e
        // nome valido e passa.
        let fragmento = cleaned.count < 5 && cleaned == cleaned.lowercased()
        return cleaned.isEmpty || cleaned.count >= limit || fragmento
            ? kind.title : cleaned
    }

    /// Titulo gerado automaticamente pelo tipo (nome atual ou de versoes
    /// anteriores). So um titulo automatico acompanha a troca de tipo: nome
    /// escrito pelo usuario fica onde esta.
    public static func isAutoTitle(_ text: String, kind: ChartKind) -> Bool {
        if text == kind.title || text == kind.defaultPanelTitle { return true }
        if let legacy = kind.legacyDefaultTitle, text == legacy { return true }
        return kind.renamedLegacyTitles.contains(text)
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

    /// Janela recente cobrindo o periodo inteiro reproduz a lista de mais
    /// usados: exibir as duas secoes seria repeticao, nao informacao.
    public var recentIsRedundant: Bool { recentModels == topModels }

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
    public var disabledModels: [String] = []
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
