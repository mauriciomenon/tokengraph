import Foundation

public enum ChartKind: String, CaseIterable, Identifiable, Codable, Sendable {
    case heatmap, line, bar, cumulative, stackedTools, models, modelsVertical, modelLines, stackedModels

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .heatmap: "Mapa de calor"
        case .line: "Linha"
        case .bar: "Barras"
        case .cumulative: "Acumulado"
        case .stackedTools: "Barras por ferramenta"
        case .models: "Barras por modelo"
        case .modelsVertical: "Barras verticais por modelo"
        case .modelLines: "Linhas por modelo"
        case .stackedModels: "Tokens por modelo"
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
