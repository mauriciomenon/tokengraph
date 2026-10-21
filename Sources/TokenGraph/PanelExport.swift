import SwiftUI
import TokenGraphCore

extension EnvironmentValues {
    /// Tema do PNG. nil = tema dos Ajustes. O export em outro tema so injeta
    /// este valor: a tela continua no tema escolhido, nada e aplicado nela.
    @Entry var temaDoGrafico: AppTheme?
    /// PNG sem tema (fundo transparente): partes com fundo proprio ficam sem ele.
    @Entry var exportTransparente = false
}

/// PNG de um painel como na tela: titulo, periodo e o grafico no modo export.
/// Mesma view para o PNG de um painel e para Exportar todos os graficos.
struct PanelExportView: View {
    var store: UsageStore
    var panel: ChartPanel
    /// Periodo global substituto (varredura por periodo); painel com periodo
    /// proprio mantem o dele.
    var presetGlobal: PeriodPreset?
    var now = Date()

    /// Listas (mapa de calor, barras por modelo, skills) medem o proprio
    /// conteudo na tela e no PNG. Com a altura fixa de 360 a lista de Barras
    /// por modelo transbordava por cima do titulo e do periodo.
    static func usaAlturaPropria(_ kind: ChartKind) -> Bool {
        kind == .heatmap || kind == .models || kind.isSkills
    }

    private var range: ClosedRange<Date> {
        guard let presetGlobal, !panel.usesCustomScale else { return store.resolvedRange(panel: panel) }
        return Aggregation.range(preset: presetGlobal, from: now, to: now, now: now)
    }

    private var preset: PeriodPreset {
        panel.usesCustomScale ? panel.scalePreset : (presetGlobal ?? store.preset)
    }

    /// Intervalo para a largura do PNG (nao a da janela).
    private var intervalo: SampleInterval? {
        SampleInterval.efetivo(
            kind: panel.kind, escolhido: panel.bucketInterval, range: range, preset: preset,
            larguraContainer: Double(ExportCanvas.width - ExportCanvas.padding * 2),
            ferramentasPorBloco: store.drawnToolCount(
                panel: panel, range: range, limit: VisibleLimits.tools(store.settings)))
    }

    /// Titulo do PNG: nos paineis de skill por ferramenta ou por modelo, com o
    /// item escolhido no seletor (na tela ele aparece no seletor; no PNG sumia).
    private var titulo: String {
        guard panel.kind == .skillByTool || panel.kind == .skillByModel,
            let foco = SkillUsageChart.activeFocus(store: store, panel: panel, range: range)
        else { return panel.title }
        return "\(panel.title): \(SkillUsageChart.focusTitle(foco, kind: panel.kind))"
    }

    var body: some View {
        VStack(spacing: 12) {
            Text(titulo).font(.title2.weight(.semibold))
            Text("Per\u{00ED}odo: \(TokenFormat.periodo(range))")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            grafico.frame(height: Self.usaAlturaPropria(panel.kind) ? nil : 360)
        }
    }

    /// Variantes sem ScrollView/material, que o ImageRenderer nao renderiza.
    @ViewBuilder private var grafico: some View {
        switch panel.kind {
        case .heatmap:
            HeatmapView(
                store: store, range: range, tools: store.plottedTools(in: panel, range: range),
                colorMode: panel.colorMode, settings: store.settings, intervalo: intervalo, isExport: true)
        case .modelsVertical:
            VerticalModelBarChart(store: store, panel: panel, range: range)
        case .toolsVertical:
            VerticalToolBarChart(store: store, panel: panel, range: range)
        case .skillUsage, .skillByTool, .skillByModel:
            SkillUsageChart(store: store, panel: panel, range: range, isExport: true)
        default:
            PanelChartBody(store: store, panel: panel, range: range, intervaloEfetivo: intervalo)
        }
    }
}
