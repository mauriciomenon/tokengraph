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
    /// Intervalo decidido pelo painel (escada aplicada); nil decide aqui.
    var intervaloEfetivo: SampleInterval?
    @Environment(\.colorScheme) private var colorScheme
    @State private var hoverDate: Date?
    /// Largura real da area de plotagem: converte o recuo visual do eixo em
    /// unidade de tempo, sem depender do tamanho do painel.
    @State private var plotWidth: CGFloat = 0

    var body: some View {
        let tools = store.visibleTools(
            range: range, panel: panel,
            limit: VisibleLimits.tools(store.settings)
        ).sorted { $0.title < $1.title }
        // Intervalo decidido pelo PANEL (mesma conta da legenda "Cada barra
        // cobre X"). Fallback so quando chamado direto: linha usa a escada FINA
        // (o passo por duracao desenhava reta entre poucos pontos diarios),
        // barra usa a escada de largura de barra.
        let intervalo =
            intervaloEfetivo
            ?? {
                guard mark == .bar else {
                    if let escolhido = panel.bucketInterval { return escolhido }
                    return SampleInterval.automaticoParaLinha(
                        range: range, largura: plotWidth > 0 ? Double(plotWidth) : 1_500)
                }
                return SampleInterval.legivelParaBarras(
                    escolhido: panel.bucketInterval ?? SampleInterval.automatic(for: range),
                    janela: range.upperBound.timeIntervalSince(range.lowerBound),
                    ferramentas: max(1, tools.count),
                    largura: plotWidth > 0 ? Double(plotWidth) : 900, piso: 3.3)
            }()
        let points =
            mark == .line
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
        // (ou o fim) do periodo tem folga; senao fica embaixo, como sempre. So no
        // modo BARRA o pico vale pela posicao desenhada (centro do bloco); no modo
        // linha o ponto esta na data real e deslocar mudaria o lado escolhido.
        let peaks: [(date: Date, tokens: Int)] =
            mark == .bar
            ? Aggregation.drawnPeaks(
                points, date: \.date, tokens: \.tokens, interval: intervalo, combine: max)
            : Dictionary(grouping: points, by: \.date).map {
                (date: $0.key, tokens: $0.value.map(\.tokens).max() ?? 0)
            }
        // No modo barra o eixo acompanha a barra do primeiro e do ultimo bloco,
        // que sao desenhados inteiros mesmo caindo em parte fora do periodo.
        let dominioX =
            mark == .bar
            ? Aggregation.xDomainWithPadding(
                Aggregation.drawnRange(
                    buckets: Array(Set(points.map(\.date))), interval: intervalo, range: range),
                points: 8, plotWidth: plotWidth)
            : range
        let legendPlacement = ChartInlineLegendPlacement.forSeries(
            peaks, date: { $0.date }, tokens: { $0.tokens }, range: range
        )
        // Layout do grupo de barras: vao pequeno DENTRO do grupo e separacao
        // clara ENTRE grupos (a sobra da faixa do calendario). O desenho e
        // manual (offset por ferramenta): o `position(by:)` do Charts espremia
        // os grupos na faixa e grupos vizinhos se sobrepunham.
        let faixas = max(
            1.0,
            dominioX.upperBound.timeIntervalSince(dominioX.lowerBound)
                / Double(intervalo.seconds))
        let fatiaBloco = (plotWidth > 0 ? Double(plotWidth) : 900) / faixas
        let layoutAgrupado = Aggregation.groupedBarLayout(
            ferramentas: tools.count, fatia: fatiaBloco)
        let segundosPorPonto = Double(intervalo.seconds) / fatiaBloco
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
                        // Curva MONOTONE: reta entre amostras deixava o grafico
                        // retilineo e cheio de pontas (pedido do usuario). A
                        // curva passa pelos MESMOS pontos reais e o metodo
                        // monotone nao cria extremo nenhum (nada de pico falso
                        // acima do maior valor ou abaixo do zero).
                        .interpolationMethod(.monotone)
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
                            // Barra do grupo: centro do bloco deslocado pela
                            // posicao da ferramenta (ordem alfabetica, igual a
                            // legenda) — grupo centrado, vao pequeno entre
                            // barras, separacao grande entre grupos.
                            let centro = Aggregation.barSpan(
                                for: point.date, interval: intervalo
                            ).center
                            let posicaoNoGrupo =
                                Double(tools.firstIndex(of: tool) ?? 0)
                                - Double(tools.count - 1) / 2
                            let deslocamento = posicaoNoGrupo * layoutAgrupado.passo * segundosPorPonto
                            let cor = colorByTitle[tool.title] ?? Color.accentColor
                            let degrade = Palette.serieGradient(
                                cor: cor, from: .leading, to: .trailing)
                            BarMark(
                                x: .value("Quando", centro.addingTimeInterval(deslocamento)),
                                yStart: .value("Base", panel.logScale ? 1.0 : 0.0),
                                yEnd: .value("Tokens", Double(point.tokens)),
                                width: .fixed(layoutAgrupado.largura)
                            )
                            .foregroundStyle(degrade)
                        }
                    }
                }
            }
            if let hoverDate {
                // No modo barra a regua acompanha a barra (centro do bloco); no
                // modo linha fica no proprio ponto.
                RuleMark(
                    x: .value(
                        "Quando",
                        mark == .bar
                            ? Aggregation.barSpan(for: hoverDate, interval: intervalo).center
                            : hoverDate)
                )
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
                (points.map(\.tokens).max() ?? 0), log: panel.logScale,
                inlineLegend: legendPlacement != .none),
            type: panel.logScale ? .log : .linear
        )
        .chartXScale(domain: dominioX)
        // Empilhado por ferramenta segue o dominio ESTENDIDO nas duas pontas
        // (bloco parcial): com o periodo puro, a barra da extremidade ficava
        // cortada ao meio.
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
                ChartZeroLegend(entries: legendEntries, theme: store.settings.theme)
                    .padding(.top, 16)
            } else {
                ChartInlineLegend(entries: legendEntries, theme: store.settings.theme)
            }
        }
        .chartPlotStyle { plot in
            plot.frame(maxWidth: .infinity, maxHeight: .infinity)
                .onGeometryChange(for: CGFloat.self) {
                    $0.size.width
                } action: { largura in
                    plotWidth = largura
                }
        }
        .modifier(
            TimeHoverOverlay(hoverDate: $hoverDate, dates: Array(Set(points.map(\.date))).sorted()) { date in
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
            }
        )
        .modifier(
            ChartTimeAxis(
                range: dominioX, interval: mark == .bar ? intervalo : nil,
                larguraRotulos: plotWidth > 0 ? Double(plotWidth) : 1_200))
    }

}

struct CumulativeChart: View {
    var store: UsageStore
    var panel: ChartPanel
    var range: ClosedRange<Date>
    /// Intervalo decidido pelo painel; nil decide aqui.
    var intervaloEfetivo: SampleInterval?
    @Environment(\.colorScheme) private var colorScheme
    @State private var hoverDate: Date?

    var body: some View {
        let tools = Set(
            store.visibleTools(
                range: range, panel: panel,
                limit: VisibleLimits.tools(store.settings)))
        let intervalo =
            intervaloEfetivo
            ?? panel.bucketInterval
            ?? SampleInterval.automaticoParaLinha(range: range, largura: 1_500)
        let buckets = store.buckets(range: range, tools: tools, interval: intervalo)
        let points = store.denseCumulative(range: range, tools: tools, interval: intervalo)
        let orderedTools = tools.sorted { $0.title < $1.title }
        let colorTool =
            orderedTools.first { tool in
                buckets.contains { $0.tool == tool && $0.tokens > 0 }
            } ?? orderedTools.first ?? .cursor
        // Cor da tabela CANONICA (variante de colisao incluida): o hex cru
        // fazia a linha do qwen sair identica a do devin.
        let color = Palette.distinctSeriesColors(
            for: orderedTools, mode: panel.colorMode,
            settings: store.settings, scheme: colorScheme
        )[orderedTools.firstIndex(of: colorTool) ?? 0]
        Chart {
            ForEach(points, id: \.date) { point in
                AreaMark(
                    x: .value("Quando", point.date),
                    yStart: .value("Base", panel.logScale ? 1.0 : 0.0),
                    yEnd: .value("Acumulado", chartYValue(point.tokens, log: panel.logScale))
                )
                .foregroundStyle(color.opacity(0.07))
                .interpolationMethod(.monotone)
                LineMark(
                    x: .value("Quando", point.date),
                    y: .value("Acumulado", chartYValue(point.tokens, log: panel.logScale))
                )
                .foregroundStyle(color.opacity(0.65))
                .interpolationMethod(.monotone)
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
                AxisValueLabel(anchor: .trailing) { peopleAxisText(value) }
            }
        }
        .chartPlotStyle { plot in
            plot.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .modifier(
            TimeHoverOverlay(hoverDate: $hoverDate, dates: points.map(\.date)) { date in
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
