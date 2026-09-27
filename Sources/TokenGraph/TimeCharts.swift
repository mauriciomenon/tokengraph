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
        let tools = Array(store.plottedTools(in: panel, range: range)).sorted { $0.title < $1.title }
        let points = mark == .line
            ? store.denseBuckets(range: range, tools: Set(tools))
            : store.buckets(range: range, tools: Set(tools))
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
                                x: .value("Quando", max(point.date, range.lowerBound)),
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
                scheme: colorScheme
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
        let tools = store.plottedTools(in: panel, range: range)
        let buckets = store.buckets(range: range, tools: tools)
        let points = store.denseCumulative(range: range, tools: tools)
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
                Text(Aggregation.hoverLabel(date, range: range))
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

    var body: some View {
        let tools = Array(store.plottedTools(in: panel, range: range)).sorted { $0.title < $1.title }
        // Segmentos dentro de cada dia em ordem de uso do dia, igual ao card
        // de hover e a legenda (criterio unico de utilizacao).
        let points = Aggregation.dayUsageOrder(
            store.buckets(range: range, tools: Set(tools)),
            date: \.date, tokens: \.tokens, name: { $0.tool.rawValue }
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
        let totals = store.totalsByTool(range: range)
        let usageTools = tools.sorted {
            let left = totals[$0]?.total ?? 0
            let right = totals[$1]?.total ?? 0
            return left != right ? left > right : $0.title < $1.title
        }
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
        Chart {
            ForEach(points) { point in
                if point.tokens > 0 {
                    if panel.logScale {
                        BarMark(
                            x: .value("Quando", max(point.date, range.lowerBound)),
                            yStart: .value("Base", 1.0),
                            yEnd: .value("Tokens", Double(point.tokens))
                        )
                        .position(by: .value("Ferramenta", point.tool.title))
                        .foregroundStyle(by: .value("Ferramenta", point.tool.title))
                    } else {
                        BarMark(
                            x: .value("Quando", max(point.date, range.lowerBound)),
                            y: .value("Tokens", point.tokens)
                        )
                        .foregroundStyle(by: .value("Ferramenta", point.tool.title))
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
            domain: chartYDomain(
                panel.logScale ? (points.map(\.tokens).max() ?? 0) : maxDailySum(points),
                log: panel.logScale
            ),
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
        .modifier(TimeHoverOverlay(hoverDate: $hoverDate, dates: points.map(\.date)) { date in
            ToolHoverCard(
                date: date,
                points: points,
                tools: tools,
                colorMode: panel.colorMode,
                settings: store.settings,
                showPercent: true,
                range: range,
                scheme: colorScheme
            )
        })
    }
}
