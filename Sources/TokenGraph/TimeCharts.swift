import Charts
import SwiftUI
import TokenGraphCore

enum SeriesMark {
    case line
    case bar
}

struct SeriesChart: View {
    var store: UsageStore
    var panel: ChartPanel
    var range: ClosedRange<Date>
    var mark: SeriesMark
    @Environment(\.colorScheme) private var colorScheme
    @State private var hoverDate: Date?

    var body: some View {
        let tools = store.visibleTools(
            range: range, panel: panel,
            limit: min(store.settings.toolVisibleCount, VisibleCountControl.maxVisible)
        ).sorted { $0.title < $1.title }
        let intervalo = panel.bucketInterval ?? SampleInterval.automatic(for: range)
        let points = mark == .line
            ? store.denseBuckets(range: range, tools: Set(tools), interval: intervalo)
            : store.buckets(range: range, tools: Set(tools), interval: intervalo)
        let pointsByTool = Dictionary(grouping: points, by: \.tool)
        // Cores seguem calculadas na ordem alfabetica, preservando a cor de
        // cada ferramenta; o dominio da escala em ordem de uso ordena a legenda
        // sem trocar nenhuma cor.
        let colorByTitle = Dictionary(
            uniqueKeysWithValues: zip(
                tools.map(\.title),
                Palette.distinctSeriesColors(
                    for: tools, mode: panel.colorMode, settings: store.settings, scheme: colorScheme
                )
            )
        )
        let totals = store.totalsByTool(range: range)
        let usageTools = tools.sorted {
            let left = totals[$0]?.total ?? 0
            let right = totals[$1]?.total ?? 0
            return left != right ? left > right : $0.title < $1.title
        }
        let legendEntries: [(name: String, color: Color)] = usageTools.map {
            ($0.title, colorByTitle[$0.title] ?? .accentColor)
        }
        // Legenda economizando linha: flutua no topo do plot quando o comeco
        // (ou o fim) do periodo tem folga; senao fica embaixo, como sempre.
        let peaks = Dictionary(grouping: points, by: \.date).map {
            (date: $0.key, tokens: $0.value.map(\.tokens).max() ?? 0)
        }
        let legendPlacement = ChartInlineLegendPlacement.forSeries(
            peaks, date: { $0.date }, tokens: { $0.tokens }, range: range
        )
        Chart {
            ForEach(tools, id: \.self) { tool in
                ForEach(pointsByTool[tool] ?? []) { point in
                    switch mark {
                    case .line:
                        LineMark(
                            x: .value("Quando", point.date),
                            y: .value("Tokens", chartYValue(point.tokens, log: panel.logScale))
                        )
                        .foregroundStyle(by: .value("Ferramenta", tool.title))
                        .interpolationMethod(.linear)
                        if point.tokens > 0 {
                            PointMark(
                                x: .value("Quando", point.date),
                                y: .value("Tokens", chartYValue(point.tokens, log: panel.logScale))
                            )
                            .foregroundStyle(by: .value("Ferramenta", tool.title))
                            .symbolSize(12)
                        }
                    case .bar:
                        if point.tokens > 0 {
                            BarMark(
                                x: .value(
                                    "Quando",
                                    Aggregation.barCenter(
                                        for: max(point.date, range.lowerBound), interval: intervalo,
                                        range: range, width: Double(intervalo.seconds))),
                                yStart: .value("Base", panel.logScale ? 1.0 : 0.0),
                                yEnd: .value("Tokens", Double(point.tokens))
                            )
                            .position(by: .value("Ferramenta", tool.title))
                            .foregroundStyle(by: .value("Ferramenta", tool.title))
                        }
                    }
                }
            }
            if let hoverDate {
                RuleMark(x: .value("Quando", hoverDate))
                    .foregroundStyle(.secondary)
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
            }
        }
        .chartForegroundStyleScale(
            domain: usageTools.map(\.title),
            range: usageTools.map { colorByTitle[$0.title]! }
        )
        .chartYScale(
            domain: chartYDomain((points.map(\.tokens).max() ?? 0), log: panel.logScale),
            type: panel.logScale ? .log : .linear
        )
        .chartXScale(domain: range)
        .modifier(ChartTimeAxis(range: range))
        .chartYAxis {
            AxisMarks(position: .leading) { value in
                AxisGridLine()
                AxisTick()
                AxisValueLabel { peopleAxisText(value) }
            }
        }
        .chartLegend(
            position: legendPlacement == .none ? .bottom : .overlay,
            alignment: legendPlacement.chartAlignment
        ) {
            if legendPlacement == .none {
                ChartZeroLegend(entries: legendEntries)
            } else {
                ChartInlineLegend(entries: legendEntries, theme: store.settings.theme)
            }
        }
        .chartPlotStyle { plot in
            plot.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .modifier(TimeHoverOverlay(hoverDate: $hoverDate, dates: Array(Set(points.map(\.date))).sorted()) { date in
            ToolHoverCard(
                date: date,
                points: points,
                tools: tools,
                colorMode: panel.colorMode,
                settings: store.settings,
                showPercent: mark == .bar,
                range: range,
                scheme: colorScheme,
                interval: intervalo
            )
        })
    }

}

struct CumulativeChart: View {
    var store: UsageStore
    var panel: ChartPanel
    var range: ClosedRange<Date>
    @Environment(\.colorScheme) private var colorScheme
    @State private var hoverDate: Date?

    var body: some View {
        let tools = Set(store.visibleTools(
            range: range, panel: panel,
            limit: min(store.settings.toolVisibleCount, VisibleCountControl.maxVisible)))
        let intervalo = panel.bucketInterval ?? SampleInterval.automatic(for: range)
        let buckets = store.buckets(range: range, tools: tools, interval: intervalo)
        let points = store.denseCumulative(range: range, tools: tools, interval: intervalo)
        let orderedTools = tools.sorted { $0.title < $1.title }
        let colorTool = orderedTools.first { tool in
            buckets.contains { $0.tool == tool && $0.tokens > 0 }
        } ?? orderedTools.first ?? .cursor
        let color = Palette.seriesColor(
            for: colorTool, index: 0, mode: panel.colorMode,
            settings: store.settings, scheme: colorScheme
        )
        Chart {
            ForEach(points, id: \.date) { point in
                AreaMark(
                    x: .value("Quando", point.date),
                    yStart: .value("Base", panel.logScale ? 1.0 : 0.0),
                    yEnd: .value("Acumulado", chartYValue(point.tokens, log: panel.logScale))
                )
                .foregroundStyle(color.opacity(0.07))
                LineMark(
                    x: .value("Quando", point.date),
                    y: .value("Acumulado", chartYValue(point.tokens, log: panel.logScale))
                )
                .foregroundStyle(color.opacity(0.65))
                .interpolationMethod(.linear)
            }
            if let hoverDate {
                RuleMark(x: .value("Quando", hoverDate))
                    .foregroundStyle(.secondary)
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
            }
        }
        .chartYScale(
            domain: chartYDomain(points.last?.tokens ?? 0, log: panel.logScale),
            type: panel.logScale ? .log : .linear
        )
        .chartXScale(domain: range)
        .modifier(ChartTimeAxis(range: range))
        .chartYAxis {
            AxisMarks(position: .leading) { value in
                AxisGridLine()
                AxisTick()
                AxisValueLabel { peopleAxisText(value) }
            }
        }
        .chartPlotStyle { plot in
            plot.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .modifier(TimeHoverOverlay(hoverDate: $hoverDate, dates: points.map(\.date)) { date in
            VStack(alignment: .leading, spacing: 3) {
                Text(Aggregation.hoverLabel(date, range: range, interval: intervalo))
                    .font(.caption2.weight(.semibold))
                if let point = points.first(where: { $0.date == date }) {
                    Text("Acumulado \(compact(point.tokens))")
                        .font(.caption2.monospacedDigit())
                }
            }
            .padding(8)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
            .shadow(radius: 2)
        })
    }
}

struct StackedToolChart: View {
    var store: UsageStore
    var panel: ChartPanel
    var range: ClosedRange<Date>
    @Environment(\.colorScheme) private var colorScheme
    @State private var hoverDate: Date?
    /// Altura real da area de plotagem: converte o fio de separacao de pontos
    /// para unidade do eixo, sem depender do tamanho do painel.
    @State private var plotHeight: CGFloat = 0
    /// Largura real da area de plotagem: define a largura da barra em pontos.
    @State private var plotWidth: CGFloat = 0

    var body: some View {
        let tools = store.visibleTools(
            range: range, panel: panel,
            limit: min(store.settings.toolVisibleCount, VisibleCountControl.maxVisible)
        ).sorted { $0.title < $1.title }
        let totals = store.totalsByTool(range: range)
        let usageTools = tools.sorted {
            let left = totals[$0]?.total ?? 0
            let right = totals[$1]?.total ?? 0
            return left != right ? left > right : $0.title < $1.title
        }
        // Uma UNICA ordem de empilhamento no grafico inteiro: a mesma ferramenta
        // ocupa sempre a mesma faixa de altura, entao as cores formam bandas.
        // Ordenar por uso DE CADA DIA fazia a cor pular de altura a cada barra e
        // o grafico parecia dado sobreposto com so uma parte visivel.
        let intervalo = panel.bucketInterval ?? panel.bucketInterval ?? SampleInterval.automatic(for: range)
        let points = Aggregation.stackedOrder(
            store.buckets(range: range, tools: Set(tools), interval: intervalo),
            name: { $0.tool.title },
            order: usageTools.map(\.title),
            date: \.date
        )
        // Mesma regra do SeriesChart: cores por ordem alfabetica estavel,
        // dominio da escala por uso para ordenar a legenda.
        let colorByTitle = Dictionary(
            uniqueKeysWithValues: zip(
                tools.map(\.title),
                Palette.distinctSeriesColors(
                    for: tools, mode: panel.colorMode, settings: store.settings, scheme: colorScheme
                )
            )
        )
        let legendEntries: [(name: String, color: Color)] = usageTools.map {
            ($0.title, colorByTitle[$0.title] ?? .accentColor)
        }
        // Legenda flutuante no topo quando ha folga; senao embaixo.
        let peaks = Dictionary(grouping: points, by: \.date).map {
            (date: $0.key, tokens: $0.value.map(\.tokens).reduce(0, +))
        }
        let legendPlacement = ChartInlineLegendPlacement.forSeries(
            peaks, date: { $0.date }, tokens: { $0.tokens }, range: range
        )
        // Mesma separacao do empilhamento por modelo: o BarMark nao tem
        // contorno, entao o fio de 0,75 pt vem do vao entre os segmentos.
        let dominio = chartYDomain(
            panel.logScale ? (points.map(\.tokens).max() ?? 0) : maxDailySum(points),
            log: panel.logScale
        )
        let alturaBase = plotHeight > 0 ? plotHeight : 320
        let vao = 1.0 * (dominio.upperBound - dominio.lowerBound) / Double(alturaBase)
        let segmentos = Aggregation.stackedSegments(
            points, date: \.date, name: { $0.tool.title }, tokens: \.tokens, gap: vao)
        Chart {
            ForEach(segmentos, id: \.self) { segmento in
                segmentMark(segmento)
            }
            if let hoverDate {
                RuleMark(x: .value("Quando", hoverDate))
                    .foregroundStyle(.secondary)
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
            }
        }
        .chartForegroundStyleScale(
            domain: usageTools.map(\.title),
            range: usageTools.map { colorByTitle[$0.title]! }
        )
        .chartYScale(domain: dominio, type: panel.logScale ? .log : .linear)
        .chartXScale(domain: range)
        .modifier(ChartTimeAxis(range: range))
        .chartYAxis {
            AxisMarks(position: .leading) { value in
                AxisGridLine()
                AxisTick()
                AxisValueLabel { peopleAxisText(value) }
            }
        }
        .chartLegend(
            position: legendPlacement == .none ? .bottom : .overlay,
            alignment: legendPlacement.chartAlignment
        ) {
            if legendPlacement == .none {
                ChartZeroLegend(entries: legendEntries)
            } else {
                ChartInlineLegend(entries: legendEntries, theme: store.settings.theme)
            }
        }
        .chartPlotStyle { plot in
            plot.frame(maxWidth: .infinity, maxHeight: .infinity)
                .onGeometryChange(for: CGSize.self) { $0.size } action: { tamanho in
                    plotHeight = tamanho.height
                    plotWidth = tamanho.width
                }
        }
        .modifier(TimeHoverOverlay(hoverDate: $hoverDate, dates: points.map(\.date)) { date in
            ToolHoverCard(
                date: date,
                points: points,
                tools: tools,
                colorMode: panel.colorMode,
                settings: store.settings,
                showPercent: true,
                range: range,
                scheme: colorScheme,
                interval: intervalo
            )
        })
    }

    /// Marca de um segmento: largura um pouco menor que a faixa e, no modo log,
    /// barras lado a lado (somar no log nao faz sentido).
    /// Largura da barra em pontos: 85% da faixa, tirada da area de plotagem real.
    /// No eixo de data o `ratio` do Swift Charts colapsa a barra, por isso a
    /// medida vai fixa em pontos.
    private var barWidth: Double {
        let intervalo = panel.bucketInterval ?? panel.bucketInterval ?? SampleInterval.automatic(for: range)
        let passo = Double(intervalo.seconds)
        let faixas = max(1.0, range.upperBound.timeIntervalSince(range.lowerBound) / passo)
        let base = plotWidth > 0 ? Double(plotWidth) : 900
        return max(1, base / faixas * 0.85)
    }

    /// Intervalo de cada barra: o escolhido no painel ou o automatico do periodo.
    private var barInterval: SampleInterval {
        panel.bucketInterval ?? SampleInterval.automatic(for: range)
    }

    @ChartContentBuilder
    private func segmentMark(_ segmento: Aggregation.StackedSegment) -> some ChartContent {
        if panel.logScale {
            BarMark(
                x: .value(
                    "Quando",
                    Aggregation.barCenter(
                        for: max(segmento.date, range.lowerBound), interval: barInterval,
                        range: range, width: Double(barInterval.seconds) * 0.85)),
                y: .value("Tokens", chartYValue(Int(segmento.end), log: true)),
                width: .fixed(barWidth)
            )
            .position(by: .value("Ferramenta", segmento.name))
            .foregroundStyle(by: .value("Ferramenta", segmento.name))
        } else {
            BarMark(
                x: .value(
                    "Quando",
                    Aggregation.barCenter(
                        for: max(segmento.date, range.lowerBound), interval: barInterval,
                        range: range, width: Double(barInterval.seconds) * 0.85)),
                yStart: .value("Base", segmento.start),
                yEnd: .value("Tokens", segmento.end),
                width: .fixed(barWidth)
            )
            .foregroundStyle(by: .value("Ferramenta", segmento.name))
        }
    }
}
