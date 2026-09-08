import Charts
import SwiftUI
import TokenGraphCore

struct ModelBarChart: View {
    var store: UsageStore
    var panel: ChartPanel
    var range: ClosedRange<Date>
    var body: some View {
        let tools = store.plottedTools(in: panel, range: range)
        let rows = store.modelBars(range: range, tools: tools, limit: store.settings.modelBarLimit)
        let total = store.totals(range: range, tools: tools).total
        let shown = rows.reduce(0) { $0 + $1.tokens }
        let others = max(0, total - shown)
        VStack(alignment: .leading, spacing: 10) {
            Text("""
                Modelos exibidos: \(TokenFormat.percent(shown, of: total)) do TOTAL | Outros: \
                \(compact(others)) (\(TokenFormat.percent(others, of: total)))
                """)
                .font(.caption)
                .foregroundStyle(.secondary)
                .help("Outros inclui modelos fora do limite ou corte e tokens sem modelo identificado.")
            if rows.isEmpty {
                Text("Nenhum modelo identificado atingiu o corte de 1% neste periodo.")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(rows, id: \.name) { row in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(row.name).lineLimit(1).truncationMode(.middle)
                            Spacer(minLength: 8)
                            Text("\(compact(row.tokens)) | \(TokenFormat.percent(row.tokens, of: total))")
                                .monospacedDigit()
                        }
                        .font(.caption)
                        GeometryReader { geo in
                            let fraction = panel.logScale
                                ? log1p(Double(row.tokens)) / log1p(Double(max(total, 1)))
                                : Double(row.tokens) / Double(max(total, 1))
                            Capsule().fill(store.settings.theme.accent.opacity(0.1))
                            Capsule().fill(store.settings.theme.accent)
                                .frame(width: geo.size.width * min(1, max(0, fraction)))
                        }
                        .frame(height: 7)
                    }
                    .help("""
                        \(row.name): \(row.tokens.formatted()) tokens, \
                        \(TokenFormat.percent(row.tokens, of: total)) do TOTAL
                        """)
                }
            }
        }
        .padding(.vertical, 4)
    }
}

struct ModelLineChart: View {
    var store: UsageStore
    var panel: ChartPanel
    var range: ClosedRange<Date>
    @State private var hoverDate: Date?

    var body: some View {
        let tools = store.plottedTools(in: panel, range: range)
        let points = store.denseModelBuckets(range: range, tools: tools, limit: store.settings.modelBarLimit)
        if points.isEmpty {
            Text("Nenhum modelo com tokens neste período.")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, minHeight: 160, alignment: .leading)
        } else {
            let dense = points
            let denseByModel = Dictionary(grouping: dense, by: \.model)
            Chart {
                ForEach(denseByModel.keys.sorted(), id: \.self) { model in
                    ForEach(denseByModel[model] ?? []) { point in
                        LineMark(
                            x: .value("Quando", point.date),
                            y: .value("Tokens", chartYValue(point.tokens, log: panel.logScale))
                        )
                        .foregroundStyle(by: .value("Modelo", model))
                        .interpolationMethod(.linear)
                        if point.tokens > 0 {
                            PointMark(
                                x: .value("Quando", point.date),
                                y: .value("Tokens", chartYValue(point.tokens, log: panel.logScale))
                            )
                            .foregroundStyle(by: .value("Modelo", model))
                            .symbolSize(12)
                        }
                    }
                }
                if let hoverDate {
                    RuleMark(x: .value("Quando", hoverDate))
                        .foregroundStyle(.secondary)
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                }
            }
            .chartYScale(
                domain: chartYDomain(dense.map(\.tokens).max() ?? 0, log: panel.logScale),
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
            .chartLegend(position: .bottom, alignment: .leading)
            .chartPlotStyle { plot in
                plot.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .modifier(TimeHoverOverlay(hoverDate: $hoverDate, dates: Array(Set(dense.map(\.date))).sorted()) { date in
                modelDayCard(date: date, points: dense)
            })
        }
    }

    private func modelDayCard(date: Date, points: [ModelPoint]) -> some View {
        let rows = points.filter { $0.date == date && $0.tokens > 0 }
        let dayTotal = rows.reduce(0) { $0 + $1.tokens }
        return VStack(alignment: .leading, spacing: 3) {
            Text(Aggregation.hoverLabel(date, range: range))
                .font(.caption2.weight(.semibold))
            ForEach(rows) { point in
                HStack(spacing: 6) {
                    Text(point.model)
                        .font(.caption2)
                    Text(compact(point.tokens))
                        .font(.caption2.monospacedDigit())
                    if dayTotal > 0 {
                        Text(TokenFormat.percent(point.tokens, of: dayTotal))
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .padding(8)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
        .shadow(radius: 2)
    }
}
