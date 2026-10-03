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
    var intervaloEfetivo: SampleInterval? = nil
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
        // cobre X"). Fallback so quando chamado direto: linha NUNCA engrossa
        // (nao ha largura de barra), barra usa a escada.
        let intervalo = intervaloEfetivo ?? {
            let escolhido = panel.bucketInterval ?? SampleInterval.automatic(for: range)
            guard mark == .bar else { return escolhido }
            return SampleInterval.legivelParaBarras(
                escolhido: escolhido,
                janela: range.upperBound.timeIntervalSince(range.lowerBound),
                ferramentas: max(1, tools.count),
                largura: plotWidth > 0 ? Double(plotWidth) : 900, piso: 3.3)
        }()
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
        // (ou o fim) do periodo tem folga; senao fica embaixo, como sempre. So no
        // modo BARRA o pico vale pela posicao desenhada (centro do bloco); no modo
        // linha o ponto esta na data real e deslocar mudaria o lado escolhido.
        let peaks: [(date: Date, tokens: Int)] = mark == .bar
            ? Aggregation.drawnPeaks(
                points, date: \.date, tokens: \.tokens, interval: intervalo, combine: max)
            : Dictionary(grouping: points, by: \.date).map {
                (date: $0.key, tokens: $0.value.map(\.tokens).max() ?? 0)
            }
        // No modo barra o eixo acompanha a barra do primeiro e do ultimo bloco,
        // que sao desenhados inteiros mesmo caindo em parte fora do periodo.
        let dominioX = mark == .bar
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
        let faixas = max(1.0, dominioX.upperBound.timeIntervalSince(dominioX.lowerBound)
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
                            // Barra do grupo: centro do bloco deslocado pela
                            // posicao da ferramenta (ordem alfabetica, igual a
                            // legenda) — grupo centrado, vao pequeno entre
                            // barras, separacao grande entre grupos.
                            let centro = Aggregation.barSpan(
                                for: point.date, interval: intervalo).center
                            let posicaoNoGrupo = Double(tools.firstIndex(of: tool) ?? 0)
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
                RuleMark(x: .value(
                    "Quando",
                    mark == .bar
                        ? Aggregation.barSpan(for: hoverDate, interval: intervalo).center
                        : hoverDate))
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
        .modifier(ChartTimeAxis(
            range: dominioX, interval: mark == .bar ? intervalo : nil,
            larguraRotulos: plotWidth > 0 ? Double(plotWidth) : 1_200))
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
                ChartZeroLegend(entries: legendEntries, theme: store.settings.theme)
            } else {
                ChartInlineLegend(entries: legendEntries, theme: store.settings.theme)
            }
        }
        .chartPlotStyle { plot in
            plot.frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay(alignment: .bottom) {
                    // Rotulos do eixo DENTRO do plot: fracao x largura REAL do
                    // plot, origem zero — sem calha para estimar.
                    if mark == .bar {
                        BarLabelRow(
                            ticks: Aggregation.barAxisTicks(
                                for: dominioX, interval: intervalo,
                                larguraRotulos: plotWidth > 0 ? Double(plotWidth) : 1_200),
                            domain: dominioX, interval: intervalo)
                            .frame(maxWidth: .infinity)
                            .background(store.settings.theme.card)
                    }
                }
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { largura in
                    plotWidth = largura
                }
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
    /// Intervalo decidido pelo painel; nil decide aqui.
    var intervaloEfetivo: SampleInterval? = nil
    @Environment(\.colorScheme) private var colorScheme
    @State private var hoverDate: Date?

    var body: some View {
        let tools = Set(store.visibleTools(
            range: range, panel: panel,
            limit: VisibleLimits.tools(store.settings)))
        let intervalo = intervaloEfetivo ?? (panel.bucketInterval ?? SampleInterval.automatic(for: range))
        let buckets = store.buckets(range: range, tools: tools, interval: intervalo)
        let points = store.denseCumulative(range: range, tools: tools, interval: intervalo)
        let orderedTools = tools.sorted { $0.title < $1.title }
        let colorTool = orderedTools.first { tool in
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
    /// Intervalo decidido pelo painel; nil decide aqui.
    var intervaloEfetivo: SampleInterval? = nil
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
            limit: VisibleLimits.tools(store.settings)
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
        // Intervalo: o do PAINEL (barInterval honra intervaloEfetivo).
        let intervalo = barInterval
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
        // Legenda flutuante no topo quando ha folga; senao embaixo. O pico vale
        // pela posicao DESENHADA da barra (bloco parcial fica sobre a parte
        // visivel), nao pelo inicio do bloco.
        let peaks = Aggregation.drawnPeaks(
            points, date: \.date, tokens: \.tokens, interval: intervalo, combine: +)
        let dominioX = Aggregation.xDomainWithPadding(
            Aggregation.drawnRange(
                buckets: Array(Set(points.map(\.date))), interval: intervalo, range: range),
            points: 8, plotWidth: plotWidth)
        let legendPlacement = ChartInlineLegendPlacement.forSeries(
            peaks, date: { $0.date }, tokens: { $0.tokens }, range: dominioX
        )
        // Mesma separacao do empilhamento por modelo: o BarMark nao tem
        // contorno, entao o fio de 0,75 pt vem do vao entre os segmentos.
        // Segmento empilhado acumula: o teto e o total do dia (maxDailySum) nas
        // duas escalas. Com o maior ponto isolado no modo log, a barra mais alta
        // era cortada pelo eixo.
        let dominio = chartYDomain(
            maxDailySum(points),
            log: panel.logScale, inlineLegend: legendPlacement != .none
        )
        let alturaBase = plotHeight > 0 ? plotHeight : 320
        let vao = 1.0 * (dominio.upperBound - dominio.lowerBound) / Double(alturaBase)
        let segmentos = Aggregation.stackedSegments(
            points, date: \.date, name: { $0.tool.title }, tokens: \.tokens, gap: vao)
        Chart {
            ForEach(segmentos, id: \.self) { segmento in
                segmentMark(segmento, largura: barWidth(in: dominioX), cores: colorByTitle)
            }
            if let hoverDate {
                // Barra desenhada no centro do bloco: a regua cai na barra.
                RuleMark(x: .value(
                    "Quando",
                    Aggregation.barSpan(for: hoverDate, interval: barInterval).center))
                    .foregroundStyle(.secondary)
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
            }
        }
        .chartForegroundStyleScale(
            domain: usageTools.map(\.title),
            range: usageTools.map { colorByTitle[$0.title]! }
        )
        .chartYScale(domain: dominio, type: panel.logScale ? .log : .linear)
        .chartXScale(domain: dominioX)
        .modifier(ChartTimeAxis(
            range: dominioX, interval: barInterval,
            larguraRotulos: plotWidth > 0 ? Double(plotWidth) : 1_200))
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
                ChartZeroLegend(entries: legendEntries, theme: store.settings.theme)
            } else {
                ChartInlineLegend(entries: legendEntries, theme: store.settings.theme)
            }
        }
        .chartPlotStyle { plot in
            plot.frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay(alignment: .bottom) {
                    BarLabelRow(
                        ticks: Aggregation.barAxisTicks(
                            for: dominioX, interval: barInterval,
                            larguraRotulos: plotWidth > 0 ? Double(plotWidth) : 1_200),
                        domain: dominioX, interval: barInterval)
                        .frame(maxWidth: .infinity)
                        .background(store.settings.theme.card)
                }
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
    /// Largura da barra em pontos: 85% da faixa, tirada da area de plotagem real
    /// e do MESMO intervalo X que o grafico desenha (o eixo pode ser um pouco
    /// maior que o periodo, para a barra do primeiro e do ultimo bloco caberem
    /// inteiras; medir pelo periodo encolheria o vao entre as barras). No eixo de
    /// data o `ratio` do Swift Charts colapsa a barra, por isso a medida vai fixa
    /// em pontos.
    private func barWidth(in dominioX: ClosedRange<Date>) -> Double {
        let passo = Double(barInterval.seconds)
        let faixas = max(1.0, dominioX.upperBound.timeIntervalSince(dominioX.lowerBound) / passo)
        let base = plotWidth > 0 ? Double(plotWidth) : 900
        // Piso: nunca um fio de cabelo; respiro: 70% da faixa, para os dias
        // nao colarem (o 0.85 deixava os empilhados grudados).
        return max(3, base / faixas * 0.70)
    }

    /// Intervalo de cada barra: o escolhido no painel ou o automatico do periodo.
    private var barInterval: SampleInterval {
        // Intervalo decidido pelo PAINEL (mesma conta da legenda). O fallback
        // local so vale para chamadas diretas sem o intervalo do painel.
        if let intervaloEfetivo { return intervaloEfetivo }
        // Escada local: barra abaixo do piso engrossa (70% da faixa => 4,3).
        return SampleInterval.legivelParaBarras(
            escolhido: panel.bucketInterval ?? SampleInterval.automatic(for: range),
            janela: range.upperBound.timeIntervalSince(range.lowerBound),
            ferramentas: 1,
            largura: plotWidth > 0 ? Double(plotWidth) : 900,
            piso: 4.3)
    }

    @ChartContentBuilder
    private func segmentMark(
        _ segmento: Aggregation.StackedSegment, largura: Double, cores: [String: Color]
    ) -> some ChartContent {
        // Barra natural do bloco, sempre com a mesma largura: o eixo X e que se
        // estende para a do primeiro e do ultimo bloco caberem inteiras.
        let centro = Aggregation.barSpan(for: segmento.date, interval: barInterval).center
        // Mesmo degrade dos verticais por modelo: escuro na base do segmento,
        // cor pura na ponta.
        let degrade = Palette.serieGradient(cor: cores[segmento.name] ?? Color.accentColor)
        if panel.logScale {
            BarMark(
                x: .value("Quando", centro),
                y: .value("Tokens", chartYValue(Int(segmento.end), log: true)),
                width: .fixed(largura)
            )
            .position(by: .value("Ferramenta", segmento.name))
            .foregroundStyle(degrade)
        } else {
            BarMark(
                x: .value("Quando", centro),
                yStart: .value("Base", segmento.start),
                yEnd: .value("Tokens", segmento.end),
                width: .fixed(largura)
            )
            .foregroundStyle(degrade)
        }
    }
}
