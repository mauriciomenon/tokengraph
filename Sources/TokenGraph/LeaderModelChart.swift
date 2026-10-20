import Charts
import SwiftUI
import TokenGraphCore

/// Uma barra por bloco de tempo (mesmo intervalo automatico dos demais graficos
/// de serie): altura = tokens do modelo mais usado no bloco, cor = esse modelo.
struct LeaderModelChart: View {
    var store: UsageStore
    var panel: ChartPanel
    var range: ClosedRange<Date>
    var barInterval: SampleInterval
    @State private var hoverDate: Date?
    @State private var plotWidth: CGFloat = 0

    var body: some View {
        let tools = store.plottedTools(in: panel, range: range)
        // Limite maximo: o lider de um bloco pode ficar fora do top N do periodo.
        let all = store.modelBuckets(
            range: range, tools: tools, limit: VisibleCountControl.maxVisible,
            pinned: panel.pinnedModels, interval: barInterval)
        let leaders = Aggregation.leaderPerBucket(all)
        let names = Array(Set(leaders.map(\.model))).sorted()
        let faixa = Aggregation.drawnRange(
            buckets: leaders.map(\.date), interval: barInterval, range: range)
        let dominioX = Aggregation.xDomainWithPadding(faixa, points: 8, plotWidth: plotWidth)
        let largura = Aggregation.larguraBarraEmpilhada(
            dominio: dominioX, intervalo: barInterval, larguraPlot: Double(plotWidth))
        let peaks = Aggregation.drawnPeaks(
            leaders, date: \.date, tokens: \.tokens, interval: barInterval, combine: +)
        let placement = ChartInlineLegendPlacement.forSeries(
            peaks, date: { $0.date }, tokens: { $0.tokens }, range: dominioX)
        Chart {
            ForEach(leaders) { leader in
                BarMark(
                    x: .value("Quando", Aggregation.barSpan(for: leader.date, interval: barInterval).center),
                    yStart: .value("Base", panel.logScale ? 1.0 : 0.0),
                    yEnd: .value("Tokens", Double(max(leader.tokens, 1))),
                    width: .fixed(largura)
                )
                .foregroundStyle(Palette.modelGradient(hex: store.modelHex(leader.model)))
            }
            if let hoverDate {
                RuleMark(x: .value("Quando", Aggregation.barSpan(for: hoverDate, interval: barInterval).center))
                    .foregroundStyle(.secondary)
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
            }
        }
        .chartYScale(
            domain: chartYDomain(leaders.map(\.tokens).max() ?? 0, log: panel.logScale,
                                 inlineLegend: placement != .none),
            type: panel.logScale ? .log : .linear)
        .chartXScale(domain: dominioX)
        .modifier(PeopleYAxis())
        .modifier(PanelChartLegend(
            placement: placement,
            entries: names.map { ($0, Color(hex: store.modelHex($0))) },
            theme: store.settings.theme))
        .chartPlotStyle { plot in
            plot.frame(maxWidth: .infinity, maxHeight: .infinity)
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { plotWidth = $0 }
        }
        .modifier(
            TimeHoverOverlay(hoverDate: $hoverDate, dates: leaders.map(\.date)) { date in
                SeriesHoverCard(
                    label: Aggregation.hoverLabel(date, range: range, interval: barInterval),
                    rows: all.filter { $0.date == date }.sorted { $0.tokens > $1.tokens }.prefix(5).map {
                        SeriesHoverRow(name: $0.model, color: Color(hex: store.modelHex($0.model)), tokens: $0.tokens)
                    },
                    theme: store.settings.theme)
            }
        )
        .modifier(
            ChartTimeAxis(
                range: faixa, interval: barInterval,
                larguraRotulos: plotWidth > 0 ? Double(plotWidth) : 1_200))
    }
}
