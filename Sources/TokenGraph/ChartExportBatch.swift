import AppKit
import Charts
import SwiftUI
import TokenGraphCore

/// Corpo de grafico de painel reutilizavel: o mesmo switch do PanelCard e do PNG
/// (`PanelExportView`, que tambem desenha o export em lote).
struct PanelChartBody: View {
    var store: UsageStore
    var panel: ChartPanel
    var range: ClosedRange<Date>
    /// Intervalo EFETIVO decidido pelo painel ou pelo lote (escada de
    /// legibilidade ja aplicada). So o heatmap recebe nil (automatico pela
    /// largura); os outros tipos sempre chegam com valor.
    var intervaloEfetivo: SampleInterval?

    /// Intervalo dos graficos temporais. O `??` so existe pelo tipo: PanelCard
    /// e lote sempre decidem um valor para tipos que nao sao heatmap.
    private var intervalo: SampleInterval {
        intervaloEfetivo ?? SampleInterval.automatic(for: range)
    }

    @ViewBuilder var body: some View {
        if store.isAwaitingFirstData && !panel.kind.isSkills {
            ProgressView("Carregando…")
                .frame(maxWidth: .infinity, minHeight: 240)
        } else {
            chart
        }
    }

    @ViewBuilder private var chart: some View {
        switch panel.kind {
        case .heatmap:
            HeatmapView(
                store: store, range: range, tools: store.plottedTools(in: panel, range: range),
                colorMode: panel.colorMode, settings: store.settings, intervalo: intervaloEfetivo)
        case .line:
            SeriesChart(store: store, panel: panel, range: range, mark: .line, intervalo: intervalo)
        case .bar:
            SeriesChart(store: store, panel: panel, range: range, mark: .bar, intervalo: intervalo)
        case .cumulative:
            CumulativeChart(store: store, panel: panel, range: range, intervalo: intervalo)
        case .stackedTools:
            StackedToolChart(store: store, panel: panel, range: range, barInterval: intervalo)
        case .models:
            ModelBarChart(store: store, panel: panel, range: range)
        case .modelsVertical:
            VerticalModelBarChart(store: store, panel: panel, range: range)
        case .toolsVertical:
            VerticalToolBarChart(store: store, panel: panel, range: range)
        case .modelLines:
            ModelLineChart(store: store, panel: panel, range: range, intervalo: intervalo)
        case .cumulativeModels:
            ModelLineChart(store: store, panel: panel, range: range, intervalo: intervalo, cumulative: true)
        case .stackedModels:
            StackedModelChart(store: store, panel: panel, range: range, barInterval: intervalo)
        case .leaderModel:
            LeaderModelChart(store: store, panel: panel, range: range, barInterval: intervalo)
        case .stackedOrigins:
            StackedModelChart(store: store, panel: panel, range: range, barInterval: intervalo, originDetailed: false)
        case .stackedOriginDetails:
            StackedModelChart(store: store, panel: panel, range: range, barInterval: intervalo, originDetailed: true)
        case .skillUsage, .skillByTool, .skillByModel:
            SkillUsageChart(store: store, panel: panel, range: range)
        }
    }
}
