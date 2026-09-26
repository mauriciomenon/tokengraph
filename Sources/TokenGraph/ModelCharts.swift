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
            range: range, tools: tools, limit: store.settings.modelBarLimit, pinned: panel.pinnedModels
        )
        let total = store.totals(range: range, tools: tools).total
        let shown = rows.reduce(0) { $0 + $1.tokens }
        let others = max(0, total - shown)
        let hexByModel = Palette.distinctHexes(for: rows.map(\.name))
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
                            let fraction = panel.logScale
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
        let points = store.denseModelBuckets(
            range: range, tools: tools, limit: store.settings.modelBarLimit, pinned: panel.pinnedModels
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
                range: range, tools: tools, limit: store.settings.modelBarLimit, pinned: panel.pinnedModels
            ).map(\.name)
            let orderedNames = usageNames.filter { denseByModel[$0] != nil }
                + denseByModel.keys.filter { !usageNames.contains($0) }.sorted()
            let hexByModel = Palette.distinctHexes(for: orderedNames)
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
            .chartForegroundStyleScale(
                domain: orderedNames,
                range: orderedNames.map { Color(hex: hexByModel[$0] ?? Palette.fallbackModelHex) }
            )
            .chartPlotStyle { plot in
                plot.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .modifier(TimeHoverOverlay(hoverDate: $hoverDate, dates: Array(Set(dense.map(\.date))).sorted()) { date in
                modelDayCard(date: date, points: dense, hexByModel: hexByModel)
            })
        }
    }

    private func modelDayCard(date: Date, points: [ModelPoint], hexByModel: [String: UInt32]) -> some View {
        let rows = points
            .filter { $0.date == date && $0.tokens > 0 }
            .sorted { lhs, rhs in
                lhs.tokens != rhs.tokens ? lhs.tokens > rhs.tokens : lhs.model < rhs.model
            }
        let dayTotal = rows.reduce(0) { $0 + $1.tokens }
        return VStack(alignment: .leading, spacing: 3) {
            Text(Aggregation.hoverLabel(date, range: range))
                .font(.caption2.weight(.semibold))
            ForEach(rows) { point in
                HStack(spacing: 6) {
                    Text(point.model)
                        .font(.caption2)
                        .foregroundStyle(Color(hex: hexByModel[point.model] ?? Palette.fallbackModelHex))
                    Text(compact(point.tokens))
                        .font(.caption2)
                    if dayTotal > 0 {
                        Text(TokenFormat.percent(point.tokens, of: dayTotal))
                            .font(.caption2)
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
struct StackedModelChart: View {
    var store: UsageStore
    var panel: ChartPanel
    var range: ClosedRange<Date>
    @Environment(\.colorScheme) private var colorScheme
    @State private var hoverDate: Date?

    var body: some View {
        let tools = store.plottedTools(in: panel, range: range)
        let limit = store.settings.modelBarLimit
        // Segmentos dentro de cada dia em ordem de uso do dia (Outros entra
        // pela propria size, como no card de hover), igual a legenda.
        let points = Aggregation.dayUsageOrder(
            stackedPoints(tools: tools, limit: limit),
            date: \.date, tokens: \.tokens, name: \.model
        )
        // Legenda em ordem de uso; "Outros" fecha a fila. Paleta
        // deterministica por modelo, a mesma dos paineis de barras.
        let present = Set(points.map(\.model))
        let topNames = store.modelBars(
            range: range, tools: tools, limit: limit, pinned: panel.pinnedModels
        ).map(\.name)
        let orderedNames = topNames.filter { present.contains($0) }
            + present.subtracting(topNames).subtracting(["Outros"]).sorted()
            + (present.contains("Outros") ? ["Outros"] : [])
        let hexByModel = Palette.distinctHexes(for: orderedNames)
        Chart {
            ForEach(points) { point in
                if point.tokens > 0 {
                    if panel.logScale {
                        BarMark(
                            x: .value("Quando", max(point.date, range.lowerBound)),
                            yStart: .value("Base", 1.0),
                            yEnd: .value("Tokens", Double(point.tokens))
                        )
                        .foregroundStyle(by: .value("Modelo", point.model))
                    } else {
                        BarMark(
                            x: .value("Quando", max(point.date, range.lowerBound)),
                            y: .value("Tokens", point.tokens)
                        )
                        .foregroundStyle(by: .value("Modelo", point.model))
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
            domain: chartYDomain(maxDailyModelSum(points), log: panel.logScale),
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
        .chartForegroundStyleScale(
            domain: orderedNames,
            range: orderedNames.map { Color(hex: hexByModel[$0] ?? Palette.fallbackModelHex) }
        )
        .chartPlotStyle { plot in
            plot.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .modifier(TimeHoverOverlay(hoverDate: $hoverDate, dates: Array(Set(points.map(\.date))).sorted()) { date in
            modelDayCard(date: date, points: points, hexByModel: hexByModel)
        })
    }

    /// Serie por dia: modelos de topo mais o resto do dia como "Outros", para
    /// a barra fechar com o TOTAL do periodo.
    private func stackedPoints(tools: Set<ToolID>, limit: Int) -> [ModelPoint] {
        let top = store.modelBuckets(range: range, tools: tools, limit: limit, pinned: panel.pinnedModels)
        return top + otherPoints(tools: tools, topPoints: top)
    }

    private func otherPoints(tools: Set<ToolID>, topPoints: [ModelPoint]) -> [ModelPoint] {
        var shownByDate = [Date: Int]()
        for point in topPoints {
            shownByDate[point.date, default: 0] += point.tokens
        }
        var totalByDate = [Date: Int]()
        for bucket in store.buckets(range: range, tools: tools) {
            totalByDate[bucket.date, default: 0] += bucket.tokens
        }
        var others: [ModelPoint] = []
        for (date, total) in totalByDate {
            let rest = total - (shownByDate[date] ?? 0)
            if rest > 0 { others.append(ModelPoint(date: date, model: "Outros", tokens: rest)) }
        }
        return others
    }

    private func maxDailyModelSum(_ points: [ModelPoint]) -> Int {
        var byDate = [Date: Int]()
        for point in points {
            byDate[point.date, default: 0] += point.tokens
        }
        return byDate.values.max() ?? 0
    }

    private func modelDayCard(date: Date, points: [ModelPoint], hexByModel: [String: UInt32]) -> some View {
        let rows = points.filter { $0.date == date && $0.tokens > 0 }.sorted { $0.tokens > $1.tokens }
        let dayTotal = rows.reduce(0) { $0 + $1.tokens }
        return VStack(alignment: .leading, spacing: 3) {
            Text(Aggregation.hoverLabel(date, range: range))
                .font(.caption2.weight(.semibold))
            ForEach(rows) { point in
                HStack(spacing: 6) {
                    Text(point.model)
                        .font(.caption2)
                        .foregroundStyle(Color(hex: hexByModel[point.model] ?? Palette.fallbackModelHex))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer(minLength: 4)
                    Text(compact(point.tokens))
                        .font(.caption2)
                }
            }
            if rows.count > 1 {
                Text("TOTAL \(compact(dayTotal))")
                    .font(.caption2.weight(.semibold))
            }
        }
        .padding(8)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
        .shadow(radius: 2)
    }
}

/// Barras verticais por modelo: uma coluna por modelo do periodo, com a mesma
/// agregacao do painel horizontal (variantes do mesmo nome somadas, familias
/// distintas como flash mantidas separadas) e os modelos fixados incluidos.
struct VerticalModelBarChart: View {
    var store: UsageStore
    var panel: ChartPanel
    var range: ClosedRange<Date>

    var body: some View {
        let tools = store.plottedTools(in: panel, range: range)
        let rows = store.modelBars(
            range: range, tools: tools, limit: store.settings.modelBarLimit, pinned: panel.pinnedModels
        )
        // Dominio explicito na ordem de USO dos dados: sem ele o Swift Charts
        // ordena eixo categorico alfabeticamente, ignorando a de utilizacao.
        if rows.isEmpty {
            Text("Nenhum modelo identificado atingiu o corte de 1% neste período.")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, minHeight: 240, alignment: .leading)
        } else {
            let maxValue = rows.map(\.tokens).max() ?? 0
            let hexByModel = Palette.distinctHexes(for: rows.map(\.name))
            VStack(alignment: .leading, spacing: 14) {
                Chart(rows, id: \.name) { row in
                    // Degrade do tom base no topo para a versao escurecida em
                    // baixo; valor do modelo em branco sobre o topo da barra.
                    if panel.logScale {
                        BarMark(
                            x: .value("Modelo", row.name),
                            yStart: .value("Base", 1.0),
                            yEnd: .value("Tokens", chartYValue(row.tokens, log: true))
                        )
                        .foregroundStyle(
                            Palette.modelGradient(hex: hexByModel[row.name] ?? Palette.fallbackModelHex)
                        )
                        .annotation(position: .top, alignment: .center) {
                            valueLabel(row.tokens, hex: hexByModel[row.name] ?? Palette.fallbackModelHex)
                        }
                        .cornerRadius(3)
                    } else {
                        BarMark(
                            x: .value("Modelo", row.name),
                            y: .value("Tokens", row.tokens)
                        )
                        .foregroundStyle(
                            Palette.modelGradient(hex: hexByModel[row.name] ?? Palette.fallbackModelHex)
                        )
                        .annotation(position: .top, alignment: .center) {
                            valueLabel(row.tokens, hex: hexByModel[row.name] ?? Palette.fallbackModelHex)
                        }
                        .cornerRadius(3)
                    }
                }
                .chartLegend(.hidden)
                .chartYScale(
                    domain: verticalValueDomain(maxValue, log: panel.logScale),
                    type: panel.logScale ? .log : .linear
                )
                .chartXScale(domain: rows.map(\.name))
                .chartYAxis {
                    AxisMarks(position: .leading) { value in
                        AxisGridLine()
                        AxisTick()
                        AxisValueLabel { peopleAxisText(value) }
                    }
                }
                .chartXAxis {
                    AxisMarks { _ in
                        AxisValueLabel()
                    }
                }
                .chartPlotStyle { plot in
                    plot.frame(maxWidth: .infinity, minHeight: 260, maxHeight: .infinity)
                }
                // Linha de respiro entre os rotulos do eixo e a legenda; a
                // legenda manual usa as mesmas cores por modelo das barras.
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 14) {
                        ForEach(rows, id: \.name) { row in
                            HStack(spacing: 5) {
                                Circle()
                                    .fill(Color(hex: hexByModel[row.name] ?? Palette.fallbackModelHex))
                                    .frame(width: 9, height: 9)
                                Text(row.name)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
    }

    /// Valor acima do topo da barra, em chip na cor do modelo: texto branco
    /// legivel fora da barra, em qualquer tema, sem encostar no eixo quando a
    /// barra e baixa.
    private func valueLabel(_ tokens: Int, hex: UInt32) -> some View {
        Text(compact(tokens))
            .font(.caption2.monospacedDigit().weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(
                Capsule().fill(Color(hex: hex).opacity(0.9))
            )
            .help("\(tokens.formatted()) tokens")
    }
}
