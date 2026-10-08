import AppKit
import Charts
import SwiftUI
import TokenGraphCore

/// Um grafico renderizado para o export em lote: titulo, periodo e o chart
/// nas variantes sem ScrollView/material (mesma regra do export de painel).
struct ChartExportItemView: View {
    var store: UsageStore
    var kind: ChartKind
    var preset: PeriodPreset
    var mode: ExportMode = .themed
    var scheme: ColorScheme = .light

    var body: some View {
        let now = Date()
        let range = Aggregation.range(preset: preset, from: now, to: now, now: now)
        let panel = ChartPanel(
            title: kind.defaultPanelTitle, kind: kind, tools: store.sharedTools,
            colorMode: store.settings.defaultColorMode,
            logScale: kind == .modelsVertical || kind == .toolsVertical,
            hideZeroTools: store.settings.hideZeroTools
        )
        VStack(spacing: 12) {
            Text(panel.title).font(.title2.weight(.semibold))
            Text(Self.periodCaption(range))
                .font(.subheadline)
                .foregroundStyle(.secondary)
            ChartExportSwitch(
                store: store, panel: panel, range: range,
                intervaloDoLote: Self.intervaloDoLote(kind: kind, range: range))
        }
        // Largura UNICA do export (a margem fica so no `ChartExport`, que ja
        // aplica `ExportCanvas.padding`): com margem aqui tambem, o painel era
        // desenhado para a largura cheia dentro de uma area menor e as pontas da
        // grade saiam cortadas.
        // Largura UNICA do export: o mesmo numero alimenta o desenho dos
        // paineis no modo export e a moldura do PNG (antes eram 1160 dentro de
        // 1200 e o conteudo passava da moldura, cortando as bordas).
        .frame(width: ExportCanvas.width - ExportCanvas.padding * 2)
        .background(ExportCanvas.background(theme: store.settings.theme, mode: mode) ?? Color.clear)
        // Fixa o esquema no AMBIENTE: o renderizador nao tem cena para onde
        // propagar a preferencia de esquema da view, so o ambiente vale.
        .environment(\.colorScheme, ExportCanvas.scheme(theme: store.settings.theme, current: scheme))
    }

    /// Intervalo do lote por tipo: linhas seguem o automatico; barras usam a
    /// escada com a largura util do PNG (sem a calha do eixo); heatmap nil
    /// (automatico pela largura, como na tela).
    static func intervaloDoLote(kind: ChartKind, range: ClosedRange<Date>) -> SampleInterval? {
        guard kind.usesBars else {
            guard kind != .heatmap else { return nil }
            // Linha no PNG: mesma escada FINA da tela (o passo por duracao
            // desenhava reta entre poucos pontos diarios).
            return SampleInterval.automaticoParaLinha(
                range: range, largura: ExportCanvas.width - ExportCanvas.padding * 2 - 65)
        }
        let escolhido = SampleInterval.automatic(for: range)
        let ferramentas = kind == .bar ? 6 : 1
        return SampleInterval.legivelParaBarras(
            escolhido: escolhido,
            janela: range.upperBound.timeIntervalSince(range.lowerBound),
            ferramentas: ferramentas,
            largura: ExportCanvas.width - ExportCanvas.padding * 2 - 65,
            piso: kind == .bar ? 3.3 : 4.3)
    }

    static func periodCaption(_ range: ClosedRange<Date>) -> String {
        "Per\u{00ED}odo: \(TokenFormat.periodo(range))"
    }
}

/// Switch de export compartilhado: variantes isExport para heatmap e
/// verticais (sem ScrollView/material), demais direto.
struct ChartExportSwitch: View {
    var store: UsageStore
    var panel: ChartPanel
    var range: ClosedRange<Date>
    /// Intervalo do lote (mesma conta do painel sobre a largura do EXPORT).
    var intervaloDoLote: SampleInterval?

    var body: some View {
        switch panel.kind {
        case .heatmap:
            HeatmapView(
                store: store, range: range, tools: store.plottedTools(in: panel, range: range),
                colorMode: panel.colorMode, settings: store.settings,
                intervalo: intervaloDoLote, isExport: true)
        case .modelsVertical:
            VerticalModelBarChart(store: store, panel: panel, range: range, isExport: true)
        case .toolsVertical:
            VerticalToolBarChart(store: store, panel: panel, range: range, isExport: true)
        case .skillUsage, .skillByTool, .skillByModel:
            SkillUsageChart(store: store, panel: panel, range: range, isExport: true)
        default:
            PanelChartBody(store: store, panel: panel, range: range, intervaloEfetivo: intervaloDoLote)
        }
    }
}

/// Corpo de grafico de painel reutilizavel (o mesmo switch do PanelCard,
/// exposto para o exportador em lote).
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
        case .stackedModels:
            StackedModelChart(store: store, panel: panel, range: range, barInterval: intervalo)
        case .skillUsage, .skillByTool, .skillByModel:
            SkillUsageChart(store: store, panel: panel, range: range)
        }
    }
}
