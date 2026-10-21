import Charts
import SwiftUI
import TokenGraphCore

/// Uma barra por bloco de tempo (mesmo intervalo automatico dos demais graficos
/// de serie): altura = tokens do modelo mais usado no bloco, cor = esse modelo.
struct LeaderModelChart: View {
    var store: UsageStore
    @Environment(\.temaDoGrafico) private var temaDoGrafico
    /// Tema do grafico: o do PNG quando exportado, senao o dos Ajustes.
    private var tema: AppTheme { temaDoGrafico ?? store.settings.theme }
    var panel: ChartPanel
    var range: ClosedRange<Date>
    var barInterval: SampleInterval
    @State private var hoverDate: Date?
    @State private var plotWidth: CGFloat = 0

    var body: some View {
        let tools = store.plottedTools(in: panel, range: range)
        // Todos os modelos ligados: o lider de um bloco pode ficar fora do top N do periodo.
        let all = store.allModelBuckets(range: range, tools: tools, interval: barInterval)
        let leaders = store.leaderModelBuckets(range: range, tools: tools, interval: barInterval)
        // Legenda na ordem de uso (soma das barras de cada lider), como nos demais graficos.
        let names = Dictionary(grouping: leaders, by: \.model)
            .mapValues { $0.reduce(0) { $0 + $1.tokens } }
            .sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }
            .map(\.key)
        let faixa = Aggregation.drawnRange(
            buckets: leaders.map(\.date), interval: barInterval, range: range)
        let dominioX = Aggregation.xDomainWithPadding(faixa, points: 8, plotWidth: plotWidth)
        let largura = Aggregation.larguraBarraEmpilhada(
            dominio: dominioX, intervalo: barInterval, larguraPlot: Double(plotWidth))
        let slotWidth = plotWidth > 0
            ? Double(plotWidth) * Double(barInterval.seconds)
                / max(1, dominioX.upperBound.timeIntervalSince(dominioX.lowerBound))
            : 60
        Chart {
            ForEach(leaders) { leader in
                BarMark(
                    x: .value("Quando", Aggregation.barSpan(for: leader.date, interval: barInterval).center),
                    yStart: .value("Base", panel.logScale ? 1.0 : 0.0),
                    yEnd: .value("Tokens", Double(max(leader.tokens, 1))),
                    width: .fixed(largura)
                )
                .foregroundStyle(Palette.modelGradient(hex: store.modelHex(leader.model)))
                .annotation(
                    position: .top, alignment: .center, spacing: 2,
                    overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .chart))
                ) {
                    // Nome do modelo (com a versao) acima da barra, em ate 2 linhas dentro do bloco.
                    Text(leader.model)
                        .font(.system(size: 9, weight: .medium))
                        .lineLimit(2)
                        .minimumScaleFactor(0.6)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(tema.text)
                        .frame(width: max(24, slotWidth - 2))
                }
            }
            if let hoverDate {
                RuleMark(x: .value("Quando", Aggregation.barSpan(for: hoverDate, interval: barInterval).center))
                    .foregroundStyle(.secondary)
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
            }
        }
        .chartYScale(
            domain: chartYDomain(leaders.map(\.tokens).max() ?? 0, log: panel.logScale),
            type: panel.logScale ? .log : .linear)
        .chartXScale(domain: dominioX)
        .modifier(PeopleYAxis())
        .modifier(PanelChartLegend(
            entries: names.map { ($0, Color(hex: store.modelHex($0))) },
            theme: tema,
            nota: Aggregation.hasPartialBlock(interval: barInterval, period: range)
                ? Aggregation.partialNote(barInterval) : nil))
        .chartForegroundStyleScale(domain: names, range: names.map { Color(hex: store.modelHex($0)) })
        .chartPlotStyle { plot in
            plot.frame(maxWidth: .infinity, maxHeight: .infinity)
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { plotWidth = $0 }
        }
        .modifier(
            TimeHoverOverlay(hoverDate: $hoverDate, dates: leaders.map(\.date)) { date in
                SeriesHoverCard(
                    label: Aggregation.barHoverLabel(date, period: range, interval: barInterval),
                    rows: all.filter { $0.date == date }.sorted { $0.tokens > $1.tokens }.prefix(5).map {
                        SeriesHoverRow(name: $0.model, color: Color(hex: store.modelHex($0.model)), tokens: $0.tokens)
                    },
                    theme: tema)
            }
        )
        .modifier(
            ChartTimeAxis(
                range: faixa, interval: barInterval,
                larguraRotulos: plotWidth > 0 ? Double(plotWidth) : 1_200, periodo: range))
    }
}
