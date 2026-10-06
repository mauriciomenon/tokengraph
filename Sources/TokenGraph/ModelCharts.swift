import Charts
import SwiftUI
import TokenGraphCore

struct ModelBarChart: View {
    var store: UsageStore
    var panel: ChartPanel
    var range: ClosedRange<Date>
    var body: some View {
        let tools = store.plottedTools(in: panel, range: range)
        let rows = store.modelBars(
            range: range, tools: tools,
            limit: VisibleLimits.modelBars(store.settings),
            pinned: panel.pinnedModels
        )
        let total = store.totals(range: range, tools: tools).total
        let shown = rows.reduce(0) { $0 + $1.tokens }
        let others = max(0, total - shown)
        // Cores canonicas: o mesmo modelo tem a mesma cor em qualquer
        // superficie (graficos, sidebar, hover).
        let hexByModel = store.canonicalModelHexes()
        VStack(alignment: .leading, spacing: 10) {
            Text(
                """
                Modelos exibidos: \(TokenFormat.percent(shown, of: total)) do TOTAL | Outros: \
                \(compact(others)) (\(TokenFormat.percent(others, of: total)))
                """
            )
            .font(.caption)
            .foregroundStyle(.secondary)
            .help("Outros inclui modelos ocultos, fora do limite ou corte e tokens sem modelo identificado.")
            if rows.isEmpty {
                Text("Nenhum modelo identificado atingiu o corte de 1% neste periodo.")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(rows, id: \.name) { row in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 8) {
                            Text(row.name).lineLimit(1).truncationMode(.middle)
                            Spacer(minLength: 12)
                            Text("\(compact(row.tokens)) | \(TokenFormat.percent(row.tokens, of: total))")
                                .monospacedDigit()
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        .font(.caption)
                        GeometryReader { geo in
                            // Capsula relativa ao maior modelo do periodo: a
                            // linha do topo preenche a largura, sem sobrar
                            // mais da metade como acontecia com o TOTAL de
                            // denominador (o percentual do texto segue do TOTAL).
                            let reference = max(rows.first?.tokens ?? 0, 1)
                            let fraction =
                                panel.logScale
                                ? log1p(Double(row.tokens)) / log1p(Double(reference))
                                : Double(row.tokens) / Double(reference)
                            Capsule().fill(Color(hex: hexByModel[row.name] ?? Palette.fallbackModelHex).opacity(0.12))
                            // Degradê do tom escuro no zero para a cor pura na
                            // ponta do valor.
                            Capsule().fill(
                                Palette.modelGradient(
                                    hex: hexByModel[row.name] ?? Palette.fallbackModelHex,
                                    from: .trailing,
                                    to: .leading
                                )
                            )
                            .frame(width: geo.size.width * min(1, max(0, fraction)))
                        }
                        .frame(height: 7)
                    }
                    .help(
                        """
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
    /// Intervalo EFETIVO decidido pelo painel; nil decide aqui (escada FINA da
    /// linha: o passo por duracao desenhava reta entre poucos pontos diarios).
    var intervaloEfetivo: SampleInterval?
    @State private var hoverDate: Date?

    var body: some View {
        let tools = store.plottedTools(in: panel, range: range)
        let interval = intervaloEfetivo ?? panel.bucketInterval
            ?? SampleInterval.automaticoParaLinha(range: range, largura: 1_500)
        let points = store.denseModelBuckets(
            range: range, tools: tools, limit: VisibleLimits.modelSeries(store.settings),
            pinned: panel.pinnedModels,
            interval: interval
        )
        if points.isEmpty {
            Text("Nenhum modelo com tokens neste período.")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, minHeight: 160, alignment: .leading)
        } else {
            let dense = points
            let denseByModel = Dictionary(grouping: dense, by: \.model)
            // Legenda em ordem de uso, com a paleta deterministica por modelo
            // (mesma familia dos paineis de barras por modelo).
            let usageNames = store.modelBars(
                range: range, tools: tools, limit: VisibleLimits.modelSeries(store.settings), pinned: panel.pinnedModels
            ).map(\.name)
            let orderedNames =
                usageNames.filter { denseByModel[$0] != nil }
                + denseByModel.keys.filter { !usageNames.contains($0) }.sorted()
            // Cores canonicas: o mesmo modelo tem a mesma cor em qualquer
            // superficie (graficos, sidebar, hover).
            let hexByModel = store.canonicalModelHexes()
            let legendEntries: [(name: String, color: Color)] = orderedNames.map {
                ($0, Color(hex: hexByModel[$0] ?? Palette.fallbackModelHex))
            }
            let legendPlacement = ChartInlineLegendPlacement.forSeries(
                dense, date: { $0.date }, tokens: { $0.tokens }, range: range
            )
            Chart {
                ForEach(denseByModel.keys.sorted(), id: \.self) { model in
                    ForEach(denseByModel[model] ?? []) { point in
                        LineMark(
                            x: .value("Quando", point.date),
                            y: .value("Tokens", chartYValue(point.tokens, log: panel.logScale))
                        )
                        .foregroundStyle(by: .value("Modelo", model))
                        // Mesma curva do "Linha por ferramenta": reta entre
                        // amostras ficava retilinea e cheia de pontas; monotone
                        // passa pelos mesmos pontos sem inventar extremo.
                        .interpolationMethod(.monotone)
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
                domain: chartYDomain(
                    dense.map(\.tokens).max() ?? 0, log: panel.logScale,
                    inlineLegend: legendPlacement != .none),
                type: panel.logScale ? .log : .linear
            )
            .chartXScale(domain: range)
            .modifier(ChartTimeAxis(range: range))
            .chartYAxis {
                AxisMarks(position: .leading) { value in
                    AxisGridLine()
                    AxisTick()
                    AxisValueLabel(anchor: .trailing) { peopleAxisText(value) }
                }
            }
            .chartLegend(
                position: legendPlacement == .none ? .bottom : .overlay,
                alignment: legendPlacement.chartAlignment
            ) {
                if legendPlacement == .none {
                    // Mesmo respiro dos outros graficos de eixo temporal: sem ele
                    // a legenda de rodape encosta na faixa dos rotulos do eixo.
                    ChartZeroLegend(entries: legendEntries, theme: store.settings.theme)
                        .padding(.top, 16)
                } else {
                    ChartInlineLegend(entries: legendEntries, theme: store.settings.theme)
                }
            }
            .chartForegroundStyleScale(
                domain: orderedNames,
                range: orderedNames.map { Color(hex: hexByModel[$0] ?? Palette.fallbackModelHex) }
            )
            .chartPlotStyle { plot in
                plot.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .modifier(
                TimeHoverOverlay(hoverDate: $hoverDate, dates: Array(Set(dense.map(\.date))).sorted()) { date in
                    modelDayCard(date: date, points: dense, hexByModel: hexByModel, interval: interval)
                })
        }
    }

    private func modelDayCard(
        date: Date, points: [ModelPoint], hexByModel: [String: UInt32], interval: SampleInterval
    ) -> some View {
        let rows =
            points
            .filter { $0.date == date && $0.tokens > 0 }
            .sorted { lhs, rhs in
                lhs.tokens != rhs.tokens ? lhs.tokens > rhs.tokens : lhs.model < rhs.model
            }
        let dayTotal = rows.reduce(0) { $0 + $1.tokens }
        return VStack(alignment: .leading, spacing: 3) {
            Text(
                Aggregation.hoverLabel(date, range: range, interval: interval)
            )
            .font(.system(size: 11, weight: .semibold))
            ForEach(rows) { point in
                HStack(spacing: 6) {
                    SeriesDot(color: Color(hex: hexByModel[point.model] ?? Palette.fallbackModelHex))
                    Text(point.model)
                        .font(.system(size: 11))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .foregroundStyle(store.settings.theme.text)
                    Text(compact(point.tokens))
                        .font(.system(size: 11))
                    if dayTotal > 0 {
                        Text(TokenFormat.percent(point.tokens, of: dayTotal))
                            .font(.system(size: 11))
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

/// Barras empilhadas por dia, com um segmento por modelo de topo e "Outros"
/// para o resto do dia. Mesma forma do painel Tokens por ferramenta.
