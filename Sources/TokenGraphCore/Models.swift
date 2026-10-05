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
extension Calendar {
    /// Segunda-feira as 0h da semana local que contem a data: ancora unica do
    /// produto (preset "Semana atual", piso do agrupamento semanal e grade do
    /// heatmap), independente de `firstWeekday`. Com o inicio de semana do
    /// calendario, segunda a sabado caia na semana anterior.
    func mondayStart(of date: Date) -> Date {
        let dia = startOfDay(for: date)
        let deslocamento = (component(.weekday, from: dia) + 5) % 7
        // Normaliza de novo: em zona cujo horario de verao vira a MEIA-NOITE
        // (Santiago, Havana, Cairo...) nao existe 00:00 no dia da virada e somar
        // dias a partir do startOfDay devolve 01:00 — a ancora deixava de ser
        // meia-noite e uma semana virava dois blocos.
        let alvo = self.date(byAdding: .day, value: -deslocamento, to: dia) ?? dia
        return startOfDay(for: alvo)
    }
}

public enum PeriodPreset: String, CaseIterable, Identifiable, Codable, Sendable {
    case today, last24h, currentWeek, last7d, weeks2, currentMonth, last30d
    case threeMonths, sixMonths, currentYear, last365d, custom

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .today: "Hoje"
        case .last24h: "Últimas 24 h"
        case .currentWeek: "Semana atual"
        case .last7d: "Últimos 7 dias"
        case .weeks2: "Últimas 2 semanas"
        case .last30d: "Últimos 30 dias"
        case .threeMonths: "Últimos 3 meses"
        case .sixMonths: "Últimos 6 meses"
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
        case .weeks2: DateComponents(day: -14)
        case .last30d: DateComponents(day: -30)
        case .threeMonths: DateComponents(month: -3)
        case .sixMonths: DateComponents(month: -6)
        case .last365d: DateComponents(day: -365)
        case .today, .currentWeek, .currentMonth, .currentYear, .custom, .last24h: nil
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
        case .currentWeek:
            calendar.mondayStart(of: now)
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
        case "fifteenDays": .weeks2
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

public struct UsageMetadata: Sendable, Hashable, Codable {
    public var reasoningTokens: Int?
    public var cacheReadTokens: Int?
    public var cacheWriteTokens: Int?
    public var requestedModel: String?
    public var effectiveModel: String?
    public var modelOrigin: String?
    public var sessionID: String?
    public var threadID: String?
    public var turnID: String?
    public var requestID: String?
    public var sourcePath: String?
    public var timePrecision: String?
    public var durationMilliseconds: Double?
    public var cost: String?
    public var currency: String?
    public var rawUsageJSON: String?
    public var supersededSourceEventIDs: [String]?
    public var supersededLegacyFingerprints: [String]?
    public var reconciledResidual: Bool?

    public init() {}
}

public struct TokenEvent: Sendable, Hashable, Codable {
    public var date: Date
    public var tool: ToolID
    public var model: String
    public var input: Int
    public var output: Int
    public var cache: Int
    public var total: Int
    /// Rota ou provedor que a ferramenta gravou junto do consumo (por exemplo
    /// `nvidia`, `openrouter`, `siliconflow`). A identidade de um modelo e por
    /// provedor mais nome: o mesmo id pode apontar para modelos diferentes em
    /// provedores diferentes, entao a rota nao pode ser descartada na leitura.
    public var provider: String?
    /// Id completo como a ferramenta gravou na selecao do modelo, com rota, dono
    /// e build (por exemplo `nvidia/deepseek-ai/deepseek-v4-flash-0731`), quando
    /// o consumo traz apenas o nome curto. Fica separado de `model` de proposito:
    /// guardar a evidencia nao muda o rotulo exibido.
    public var qualifiedModel: String?
    /// Verdadeiro quando a propria ferramenta declarou ter resolvido o pedido em
    /// outro modelo. E a evidencia de redirecionamento que o registro traz; nulo
    /// quando nao ha informacao no registro.
    public var modelFallback: Bool?
    /// Identidade da resposta declarada pela fonte, usada para deduplicar copias.
    public var sourceEventID: String?
    private var metadataStorage: MetadataStorage?
    public var metadata: UsageMetadata? {
        get {
            if case .value(let value)? = metadataStorage { return value }
            return nil
        }
        set { metadataStorage = newValue.map(MetadataStorage.value) }
    }

    private enum CodingKeys: String, CodingKey {
        case date, tool, model, input, output, cache, total
        case provider, qualifiedModel, modelFallback, sourceEventID
        case metadataStorage = "metadata"
    }

    // Indirecao conserva semantica de valor sem reservar metadata vazia por evento.
    private indirect enum MetadataStorage: Sendable, Hashable, Codable {
        case value(UsageMetadata)

        init(from decoder: Decoder) throws {
            self = .value(try UsageMetadata(from: decoder))
        }

        func encode(to encoder: Encoder) throws {
            switch self {
            case .value(let value): try value.encode(to: encoder)
            }
        }
    }

    public init(
        date: Date, tool: ToolID, model: String = "", input: Int, output: Int, cache: Int = 0, total: Int,
        provider: String? = nil, qualifiedModel: String? = nil, modelFallback: Bool? = nil,
        sourceEventID: String? = nil, metadata: UsageMetadata? = nil
    ) {
        self.date = date
        self.tool = tool
        self.model = model
        self.input = input
        self.output = output
        self.cache = cache
        self.total = total
        self.provider = provider
        self.qualifiedModel = qualifiedModel
        self.modelFallback = modelFallback
        self.sourceEventID = sourceEventID
        self.metadataStorage = metadata.map(MetadataStorage.value)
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
    /// Ferramentas fixadas no painel: entram no grafico mesmo fora do numero
    /// de itens exibidos, como os modelos fixados.
    public var pinnedTools: Set<ToolID>
    /// Intervalo de cada barra nos graficos empilhados. Nulo (padrao) usa o
    /// intervalo automatico, escolhido para o grafico ficar legivel.
    public var bucketInterval: SampleInterval?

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
        bucketInterval: SampleInterval? = nil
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
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        title = try container.decode(String.self, forKey: .title)
        // Tolerante de proposito: um tipo de grafico aposentado (ou ferramenta
        // renomeada) dentro do layout derrubava o decode do settings.json
        // INTEIRO, e o app voltava ao padrao de fabrica sem aviso.
        if let bruto = try container.decodeIfPresent(String.self, forKey: .kind),
           let tipo = ChartKind(rawValue: bruto) {
            kind = tipo
        } else {
            if let bruto = try container.decodeIfPresent(String.self, forKey: .kind) {
                AppLog.cache.notice("tipo de painel desconhecido \(bruto, privacy: .public); usando Linha")
            }
            kind = .line
        }
        tools = Set(
            (try container.decodeIfPresent([String].self, forKey: .tools) ?? [])
                .compactMap { ToolID(rawValue: $0) })
        colorMode = (try container.decodeIfPresent(String.self, forKey: .colorMode))
            .flatMap { ColorMode(rawValue: $0) } ?? .brand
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
        pinnedTools = Set(
            (try container.decodeIfPresent([String].self, forKey: .pinnedTools) ?? [])
                .compactMap { ToolID(rawValue: $0) })
        bucketInterval = try container.decodeIfPresent(SampleInterval.self, forKey: .bucketInterval)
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
        // Rabinho colado no nome do tipo ("Mapa de caloreixe" = "Mapa de calor" +
        // "eixe"): acidente de digitacao/colagem no campo do titulo, mesma
        // familia do "np" e do "cil". Volta ao nome do tipo. Nao pega sufixo
        // deliberado, que comeca com espaco ("Mapa de calor 2") ou tem maiuscula.
        let rabinho = String(cleaned.dropFirst(kind.title.count))
        let colado = cleaned.hasPrefix(kind.title) && !rabinho.isEmpty
            && rabinho.count <= 6 && rabinho.first != " "
            && rabinho.allSatisfy { $0.isLowercase }
        return cleaned.isEmpty || cleaned.count >= limit || fragmento || colado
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

/// Entrada do mouse over da celula do mapa de calor (modelo ou ferramenta, com
/// os tokens do PROPRIO bloco da celula).
public struct HeatmapHoverEntry: Sendable, Hashable {
    public var name: String
    public var tokens: Int

    public init(name: String, tokens: Int) {
        self.name = name
        self.tokens = tokens
    }
}

/// Conteudo do mouse over de uma celula: modelos e ferramentas mais usados no
/// bloco, ja na ordem de uso. Vem calculado na MESMA passada da grade porque a
/// celula (coluna x faixa de hora) nao e um intervalo continuo de tempo — refazer
/// a conta por fora dava outro conjunto (a hora da coluna ao lado).
public struct HeatmapHover: Sendable, Hashable {
    /// Teto de entradas guardadas por celula; o limite exibido vem de Settings.
    public static let maximumEntries = 8
    public var models: [HeatmapHoverEntry] = []
    public var tools: [HeatmapHoverEntry] = []

    public init(models: [HeatmapHoverEntry] = [], tools: [HeatmapHoverEntry] = []) {
        self.models = models
        self.tools = tools
    }

    public var isEmpty: Bool { models.isEmpty && tools.isEmpty }
}

public struct HeatmapCell: Identifiable, Sendable, Hashable {
    public var date: Date
    public var tokens: Int
    public var weekIndex: Int
    public var rowIndex: Int
    /// Inicio e fim do bloco que a celula representa (-1 = fora do periodo).
    public var spanStart: Date?
    public var spanEnd: Date?
    public var hover = HeatmapHover()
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

/// Tamanho de cada amostra dos graficos temporais, escolhido no painel. A escada
/// cobre de uma hora a quatro semanas, com alinhamento de calendario (hora dentro
/// do dia, dia no inicio do dia, semanas contadas de uma segunda de 1970).
public enum SampleInterval: String, Codable, Sendable, CaseIterable, CustomStringConvertible {
    case hours1, hours6, hours12, days1, weeks1, weeks2, weeks4

    public var description: String {
        switch self {
        case .hours1: "1 hora"
        case .hours6: "6 horas"
        case .hours12: "12 horas"
        case .days1: "1 dia"
        case .weeks1: "1 semana"
        case .weeks2: "2 semanas"
        case .weeks4: "4 semanas"
        }
    }

    public var seconds: Int {
        switch self {
        case .hours1: 3600
        case .hours6: 21_600
        case .hours12: 43_200
        case .days1: 86_400
        case .weeks1: 604_800
        case .weeks2: 1_209_600
        case .weeks4: 2_419_200
        }
    }

    /// Bloco ao qual a data pertence.
    public func floor(_ date: Date, calendar: Calendar = .current) -> Date {
        switch self {
        case .hours1, .hours6, .hours12:
            let inicio = calendar.startOfDay(for: date)
            // Hora de RELOGIO (component), nao horas decorridas: no dia da virada
            // de horario de verao as duas diferem e o bloco de 6 h/12 h caia na
            // hora errada (barra de 06:00 desenhada as 05:00 ou as 23:00).
            let horas = calendar.component(.hour, from: date)
            let passo = max(1, seconds / 3600)
            return calendar.date(byAdding: .hour, value: (horas / passo) * passo, to: inicio) ?? inicio
        case .days1:
            return calendar.startOfDay(for: date)
        case .weeks1, .weeks2, .weeks4:
            // Grade de semanas ancorada em SEGUNDA-feira, igual para 1, 2 e 4
            // semanas e igual a grade do heatmap. O deslocamento sai do proprio
            // dia (0 = segunda ... 6 = domingo) e nao do inicio de semana do
            // calendario: era isso que jogava segunda a sabado para o grupo da
            // semana ANTERIOR (o piso nao era idempotente).
            let dia = calendar.startOfDay(for: date)
            let segunda = calendar.mondayStart(of: date)
            let passo = max(1, seconds / (7 * 86_400))
            guard passo > 1,
                  let referencia = calendar.date(from: DateComponents(year: 1970, month: 1, day: 5))
            else { return segunda }
            let semanas = Int((segunda.timeIntervalSince(referencia) / (7 * 86_400)).rounded())
            let inicio = (semanas / passo) * passo
            return calendar.date(byAdding: .day, value: inicio * 7, to: referencia) ?? segunda
        }
    }

    /// Inicio do bloco seguinte ao informado.
    public func next(after inicio: Date, calendar: Calendar = .current) -> Date? {
        switch self {
        case .hours1, .hours6, .hours12:
            return calendar.date(byAdding: .hour, value: max(1, seconds / 3600), to: inicio)
        case .days1:
            // startOfDay depois de somar: sem isso o cursor "anda" 01:00 nos dias
            // seguintes a virada de horario de verao a meia-noite e o bloco nao
            // casa mais com a chave do dia (as barras ficavam vazias).
            let seguinte = calendar.date(byAdding: .day, value: 1, to: inicio) ?? inicio
            return calendar.startOfDay(for: seguinte)
        case .weeks1, .weeks2, .weeks4:
            let seguinte = calendar.date(byAdding: .day, value: seconds / 86_400, to: inicio) ?? inicio
            return calendar.startOfDay(for: seguinte)
        }
    }

    /// Regra automatica de cada familia de grafico.
    public static func automatic(for range: ClosedRange<Date>) -> SampleInterval {
        let segundos = range.upperBound.timeIntervalSince(range.lowerBound)
        if segundos <= 2 * 86_400 { return .hours1 }
        return segundos <= 120 * 86_400 ? .days1 : .weeks1
    }

    /// Escada de intervalos para engrossar barras agrupadas.
    static let escadaLegivel: [SampleInterval] =
        [.hours1, .hours6, .hours12, .days1, .weeks1, .weeks2, .weeks4]

    /// Barras agrupadas inteligentes em relacao ao periodo: enquanto a largura
    /// estimada de cada barra (faixa do bloco dividida pelas ferramentas do
    /// grupo) ficar abaixo do piso, o intervalo engrossa um passo. Periodos
    /// longos com intervalo fino viravam fio de cabelo com espaco morto.
    public static func legivelParaBarras(
        escolhido: SampleInterval, janela: Double, ferramentas: Int, largura: Double, piso: Double = 3
    ) -> SampleInterval {
        guard let indice = escadaLegivel.firstIndex(of: escolhido) else { return escolhido }
        var atual = escolhido
        for passo in indice..<escadaLegivel.count {
            atual = escadaLegivel[passo]
            let blocos = max(1.0, janela / Double(atual.seconds))
            let larguraBarra = largura / blocos / Double(max(1, ferramentas))
            if larguraBarra >= piso { return atual }
        }
        return atual
    }

    /// Intervalo automatico de LINHA: o grafico de linha LIGA ponto a ponto,
    /// entao o desenho anguloso vem de passo grosso demais — uma amostra por DIA
    /// numa semana liga 7 totais diarios em reta e esconde o formato real do dia
    /// (era o comportamento do `automatic`, que escolhe por DURACAO). Aqui o
    /// passo e o MAIS FINO da escada que ainda caiba na largura com pelo menos
    /// `minimoPorPonto` de largura por amostra: semana sai de 6 em 6 h, dois dias
    /// de hora em hora, mes de 12 em 12 h. Nenhum valor e inventado (mesmo dado
    /// real, passo menor) e a legenda "Cada ponto cobre X" acompanha.
    ///
    /// Nunca devolve passo MAIS GROSSO que a regra por duracao: o automatico de
    /// linha so pode ficar mais fino, nunca piorar periodos longos.
    public static func automaticoParaLinha(
        range: ClosedRange<Date>, largura: Double, minimoPorPonto: Double = 12
    ) -> SampleInterval {
        let janela = range.upperBound.timeIntervalSince(range.lowerBound)
        let larguraValida = max(80, largura)
        var escolhido = escadaLegivel.last ?? .weeks4
        for passo in escadaLegivel {
            let pontos = max(1.0, janela / Double(passo.seconds))
            if larguraValida / pontos >= minimoPorPonto {
                escolhido = passo
                break
            }
        }
        let porDuracao = automatic(for: range)
        guard let indiceEscolhido = escadaLegivel.firstIndex(of: escolhido),
              let indiceDuracao = escadaLegivel.firstIndex(of: porDuracao) else { return escolhido }
        return indiceEscolhido <= indiceDuracao ? escolhido : porDuracao
    }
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
