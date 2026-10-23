import Foundation

public enum ChartKind: String, CaseIterable, Identifiable, Codable, Sendable {
    case heatmap, line, bar, cumulative, stackedTools
    case models, modelsVertical, modelLines, stackedModels, toolsVertical
    case skillUsage, skillByTool, skillByModel
    case stackedOrigins, stackedOriginDetails
    case cumulativeModels
    case leaderModel

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .heatmap: "Mapa de calor"
        case .line: "Linha por ferramenta"
        case .bar: "Barras por ferramenta"
        case .cumulative: "Acumulado"
        case .stackedTools: "Empilhamento por ferramenta"
        case .models: "Barras por modelo"
        case .modelsVertical: "Barras verticais por modelo"
        case .modelLines: "Linhas por modelo"
        case .stackedModels: "Empilhamento por modelo"
        case .toolsVertical: "Barras verticais por ferramenta"
        case .skillUsage: "Skills por chamada"
        case .skillByTool: "Skills por ferramenta"
        case .skillByModel: "Skills por modelo"
        case .stackedOrigins: "Empilhamento por origem"
        case .stackedOriginDetails: "Empilhamento por origem detalhada"
        case .cumulativeModels: "Acumulado por modelo"
        case .leaderModel: "Modelos mais utilizados"
        }
    }

    /// Rotulo curto do botao Adicionar; o nome completo (title) fica no
    /// mouse over. Ponto final SO quando a ultima palavra e abreviacao
    /// (ferram., vert., Empilh.); texto completo nao carrega ponto.
    public var shortTitle: String {
        switch self {
        case .heatmap: "Heatmap"
        case .line: "Linha ferram."
        case .bar: "Barras ferram."
        case .cumulative: "Acumulado"
        case .stackedTools: "Empilh. ferram."
        case .models: "Barras modelo"
        case .modelsVertical: "Modelo vert."
        case .modelLines: "Linha modelo"
        case .stackedModels: "Empilh. modelo"
        case .toolsVertical: "Ferram. vert."
        case .skillUsage: "Skills chamada"
        case .skillByTool: "Skills ferram."
        case .skillByModel: "Skills modelo"
        case .stackedOrigins: "Empilh. origem"
        case .stackedOriginDetails: "Origem detalh."
        case .cumulativeModels: "Acum. modelo"
        case .leaderModel: "Modelo líder"
        }
    }

    /// Titulo padrao de um painel novo deste tipo. O empilhado mantem o nome
    /// historico "Tokens por ferramenta" no painel.
    public var defaultPanelTitle: String {
        title
    }

    /// Titulo padrao anterior (0.60 e anteriores) que migra para o novo nome
    /// com a dimensao ferramenta descrita, ao carregar o layout persistido.
    public var legacyDefaultTitle: String? {
        switch self {
        case .line: "Linha"
        case .bar: "Barras"
        case .stackedTools: "Barras por ferramenta"
        case .stackedModels: "Tokens por modelo"
        default: nil
        }
    }

    /// Renomeacoes de rodada (titulo antigo -> novo) para migrar layouts
    /// persistidos sem tocar em titulos personalizados.
    public var renamedLegacyTitles: [String] {
        switch self {
        case .stackedTools: ["Empilhado por ferramenta", "Tokens por ferramenta"]
        case .stackedModels: ["Tokens por modelo"]
        case .leaderModel: ["Modelo líder por intervalo"]
        default: []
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
        case .modelsVertical: "chart.bar.xaxis"
        case .modelLines: "chart.line.flattrend.xyaxis"
        case .stackedModels: "chart.bar.doc.horizontal.fill"
        case .toolsVertical: "chart.bar.fill"
        case .skillUsage: "square.grid.2x2"
        case .skillByTool: "square.grid.2x2.fill"
        case .skillByModel: "wand.and.stars"
        case .stackedOrigins: "arrow.triangle.branch"
        case .stackedOriginDetails: "arrow.triangle.swap"
        case .cumulativeModels: "chart.line.uptrend.xyaxis.circle"
        case .leaderModel: "crown"
        }
    }

    /// Ordem padrao de organizacao dos paineis (0.251: a ordem que o usuario montou no app): mapa de calor,
    /// barras verticais e modelos mais usados, skills, linhas e acumulados, barras, empilhamentos e, no fim,
    /// barras por modelo. Nenhum tipo implementado pode faltar nesta lista.
    public static let defaultOrganizationOrder: [ChartKind] = [
        .heatmap, .modelsVertical, .leaderModel, .toolsVertical,
        .skillUsage, .skillByModel, .skillByTool,
        .modelLines, .line, .cumulative, .cumulativeModels, .bar,
        .stackedTools, .stackedModels, .stackedOrigins, .stackedOriginDetails,
        .models
    ]

    /// Organizar por forma do grafico: mapa de calor, barras, empilhados, linhas e, por fim, skills.
    /// Dentro de cada familia, ferramenta antes de modelo.
    public static let formOrder: [ChartKind] = [
        .heatmap,
        .toolsVertical, .modelsVertical, .models, .bar, .leaderModel,
        .stackedTools, .stackedModels, .stackedOrigins, .stackedOriginDetails,
        .line, .modelLines, .cumulative, .cumulativeModels,
        .skillUsage, .skillByTool, .skillByModel
    ]

    /// Organizar pela natureza dos dados: visao geral, depois tudo que fala de ferramenta, tudo que
    /// fala de modelo e as skills. Dentro de cada grupo: barras, empilhados e linhas.
    public static let dataOrder: [ChartKind] = [
        .heatmap,
        .toolsVertical, .bar, .stackedTools, .line, .cumulative,
        .modelsVertical, .models, .stackedModels, .modelLines, .cumulativeModels, .leaderModel,
        .stackedOrigins, .stackedOriginDetails,
        .skillUsage, .skillByTool, .skillByModel
    ]

    /// Botoes da secao Adicionar da barra lateral, em pares (grade de 2 colunas): todos os tipos;
    /// com numero impar a ultima linha fica com um botao so.
    public static let sidebarAddOrder: [ChartKind] = [
        .heatmap, .modelsVertical,
        .stackedModels, .stackedTools,
        .cumulative, .models,
        .toolsVertical, .modelLines,
        .line, .bar,
        .skillUsage, .skillByTool,
        .stackedOrigins, .stackedOriginDetails,
        .cumulativeModels, .skillByModel, .leaderModel
    ]

    /// Graficos principais: o conjunto que a acao "Abrir graficos principais"
    /// garante aberto (ate barras por modelo).
    public static let mainPanels: [ChartKind] = [.heatmap, .toolsVertical, .modelsVertical, .models]

    /// Graficos de skills: medem o proprio conteudo e nao usam as guardas de
    /// altura dos graficos de serie.
    public var isSkills: Bool {
        switch self {
        case .skillUsage, .skillByTool, .skillByModel: true
        default: false
        }
    }

    /// Graficos de serie temporal: compartilham eixo de tempo, hover e o
    /// intervalo de cada amostra (hora, meio dia, dia, semana...).
    public var isTimeSeries: Bool {
        switch self {
        case .line, .bar, .cumulative, .modelLines, .stackedTools, .stackedModels,
            .stackedOrigins, .stackedOriginDetails, .cumulativeModels, .leaderModel: true
        default: false
        }
    }

    /// Paineis desenhados com barras: a legenda do periodo fala em barra.
    public var usesBars: Bool {
        switch self {
        case .bar, .stackedTools, .stackedModels, .stackedOrigins, .stackedOriginDetails, .leaderModel: true
        default: false
        }
    }

    /// Paineis por ferramenta: usam o menu de adicionar ferramenta (mesma
    /// mecanica do adicionar modelo) e o numero de itens exibidos.
    public var usesTools: Bool {
        switch self {
        case .line, .bar, .cumulative, .stackedTools, .toolsVertical: true
        default: false
        }
    }

    /// Paineis que enxergam modelos usam o menu de adicionar modelo e o
    /// mesmo conjunto fixavel de variantes.
    public var usesModels: Bool {
        switch self {
        case .models, .modelsVertical, .modelLines, .stackedModels, .cumulativeModels, .leaderModel: true
        default: false
        }
    }
}
