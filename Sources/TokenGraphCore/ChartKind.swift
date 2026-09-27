import Foundation

public enum ChartKind: String, CaseIterable, Identifiable, Codable, Sendable {
    case heatmap, line, bar, cumulative, stackedTools, models, modelsVertical, modelLines, stackedModels, toolsVertical

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .heatmap: "Mapa de calor"
        case .line: "Linha por ferramenta"
        case .bar: "Barras por ferramenta"
        case .cumulative: "Acumulado"
        case .stackedTools: "Empilhado por ferramenta"
        case .models: "Barras por modelo"
        case .modelsVertical: "Barras verticais por modelo"
        case .modelLines: "Linhas por modelo"
        case .stackedModels: "Tokens por modelo"
        case .toolsVertical: "Barras verticais por ferramenta"
        }
    }

    /// Rotulo curto do botao Adicionar; o nome completo (title) fica no
    /// mouse over. Sufixo indica a dimensao: (F.) ferramenta, (mod.) modelo.
    public var shortTitle: String {
        switch self {
        case .heatmap: "Heatmap"
        case .line: "Linha (F.)"
        case .bar: "Barras (F.)"
        case .cumulative: "Acumulado"
        case .stackedTools: "Ferramenta (B)"
        case .models: "Modelo (B)"
        case .modelsVertical: "Modelo (B.v.)"
        case .modelLines: "Linha (mod.)"
        case .stackedModels: "Token (mod.)"
        case .toolsVertical: "Ferramenta (B.v.)"
        }
    }

    /// Titulo padrao de um painel novo deste tipo. O empilhado mantem o nome
    /// historico "Tokens por ferramenta" no painel.
    public var defaultPanelTitle: String {
        switch self {
        case .stackedTools: "Tokens por ferramenta"
        default: title
        }
    }

    /// Titulo padrao anterior (0.60 e anteriores) que migra para o novo nome
    /// com a dimensao ferramenta descrita, ao carregar o layout persistido.
    public var legacyDefaultTitle: String? {
        switch self {
        case .line: "Linha"
        case .bar: "Barras"
        case .stackedTools: "Barras por ferramenta"
        default: nil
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
        }
    }

    /// Paineis que enxergam modelos usam o menu de adicionar modelo e o
    /// mesmo conjunto fixavel de variantes.
    public var usesModels: Bool {
        switch self {
        case .models, .modelsVertical, .modelLines, .stackedModels: true
        default: false
        }
    }
}
