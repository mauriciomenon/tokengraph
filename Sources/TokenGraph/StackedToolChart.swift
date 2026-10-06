import AppKit
import Charts
import SwiftUI
import TokenGraphCore

struct StackedToolChart: View {
    var store: UsageStore
    var panel: ChartPanel
    var range: ClosedRange<Date>
    /// Intervalo decidido pelo painel; nil decide aqui.
    var intervaloEfetivo: SampleInterval?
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
        // O dominio conserva o teto pelo total do bloco nas duas escalas.
        // Linear acumula segmentos; log desenha os valores individuais lado a
        // lado, sem somar as series nem aplicar o vao do empilhamento.
        let dominio = chartYDomain(
            maxDailySum(points),
            log: panel.logScale, inlineLegend: legendPlacement != .none
        )
        let alturaBase = plotHeight > 0 ? plotHeight : 320
        let vao = 1.0 * (dominio.upperBound - dominio.lowerBound) / Double(alturaBase)
        let segmentos = panel.logScale ? [] : Aggregation.stackedSegments(
            points, date: \.date, name: { $0.tool.title }, tokens: \.tokens,
            gap: vao)
        Chart {
            if panel.logScale {
                ForEach(points) { point in
                    if point.tokens > 0 {
                        let largura = barWidth(in: dominioX)
                        BarMark(
                            x: .value("Quando", Aggregation.barSpan(for: point.date, interval: intervalo).center),
                            yStart: .value("Base", 1.0),
                            yEnd: .value("Tokens", Double(point.tokens)),
                            width: .fixed(largura / Double(max(1, tools.count)))
                        )
                        .position(
                            by: .value("Ferramenta", point.tool.title), axis: .horizontal,
                            span: .fixed(largura))
                        .foregroundStyle(Palette.serieGradient(cor: colorByTitle[point.tool.title] ?? .accentColor))
                    }
                }
            } else {
                ForEach(segmentos, id: \.self) { segmento in
                    segmentMark(segmento, largura: barWidth(in: dominioX), cores: colorByTitle)
                }
            }
            if let hoverDate {
                // Barra desenhada no centro do bloco: a regua cai na barra.
                RuleMark(
                    x: .value(
                        "Quando",
                        Aggregation.barSpan(for: hoverDate, interval: barInterval).center)
                )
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
                // Reserva a faixa do eixo (rotulos do proxy + tick) acima da
                // legenda: sem isso o Charts puxa a legenda para a MESMA faixa
                // do eixo X e os rotulos dos dias ficam atras dela.
                ChartZeroLegend(entries: legendEntries, theme: store.settings.theme)
                    .padding(.top, 16)
            } else {
                ChartInlineLegend(entries: legendEntries, theme: store.settings.theme)
            }
        }
        .chartPlotStyle { plot in
            plot.frame(maxWidth: .infinity, maxHeight: .infinity)
                .onGeometryChange(for: CGSize.self) {
                    $0.size
                } action: { tamanho in
                    plotHeight = tamanho.height
                    plotWidth = tamanho.width
                }
        }
        .modifier(
            ChartTimeAxis(
                range: dominioX, interval: barInterval,
                larguraRotulos: plotWidth > 0 ? Double(plotWidth) : 1_200)
        )
        .modifier(
            TimeHoverOverlay(hoverDate: $hoverDate, dates: points.map(\.date)) { date in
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

    /// Marca de um segmento linear, com largura um pouco menor que a faixa.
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
        BarMark(
            x: .value("Quando", centro),
            yStart: .value("Base", segmento.start),
            yEnd: .value("Tokens", segmento.end),
            width: .fixed(largura)
        )
        .foregroundStyle(degrade)
    }
}
