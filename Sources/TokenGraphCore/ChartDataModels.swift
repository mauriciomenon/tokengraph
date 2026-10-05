import Foundation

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
        var cleaned =
            text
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
        let colado =
            cleaned.hasPrefix(kind.title) && !rabinho.isEmpty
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
