import AppKit
import Charts
import SwiftUI
import TokenGraphCore

struct StackedModelChart: View {
    var store: UsageStore
    var panel: ChartPanel
    var range: ClosedRange<Date>
    /// Intervalo decidido pelo painel; nil decide aqui.
    var intervaloEfetivo: SampleInterval?
    @Environment(\.colorScheme) private var colorScheme
    @State private var hoverDate: Date?
    /// Altura real da area de plotagem: e o que converte o fio de separacao de
    /// pontos para unidade do eixo, sem depender do tamanho do painel.
    @State private var plotHeight: CGFloat = 0
    /// Largura real da area de plotagem: define a largura da barra em pontos.
    @State private var plotWidth: CGFloat = 0

    var body: some View {
        let tools = store.plottedTools(in: panel, range: range)
        let limit = VisibleLimits.modelSeries(store.settings)
        let rawPoints = stackedPoints(tools: tools, limit: limit)
        // Legenda em ordem de uso; "Outros" fecha a fila. Paleta
        // deterministica por modelo, a mesma dos paineis de barras.
        let present = Set(rawPoints.map(\.model))
        let topNames = store.modelBars(
            range: range, tools: tools, limit: limit, pinned: panel.pinnedModels
        ).map(\.name)
        let orderedNames =
            topNames.filter { present.contains($0) }
            + present.subtracting(topNames).subtracting(["Outros"]).sorted()
            + (present.contains("Outros") ? ["Outros"] : [])
        // Uma UNICA ordem de empilhamento para o grafico inteiro: assim a mesma
        // serie ocupa sempre a mesma faixa de altura e as cores formam bandas.
        // Ordenar por uso DE CADA DIA fazia a cor pular de altura a cada barra e
        // o grafico parecia dado sobreposto com so uma parte visivel. O card de
        // hover continua listando os modelos por uso do dia.
        let points = Aggregation.stackedOrder(
            rawPoints, name: \.model, order: orderedNames, date: \.date)
        // Cores canonicas para os modelos; "Outros" (que nao e um modelo)
        // conserva a cor derivada da propria fila da legenda.
        let hexByModel = store.canonicalModelHexes()
            .merging(outrosColor(orderedNames: orderedNames)) { current, _ in current }
        let legendEntries: [(name: String, color: Color)] = orderedNames.map {
            ($0, Color(hex: hexByModel[$0] ?? Palette.fallbackModelHex))
        }
        // Pico por barra DESENHADA: a legenda flutua no lado livre do plot, e o
        // lado livre e onde as barras aparecem, nao onde o bloco comeca.
        let peaks = Aggregation.drawnPeaks(
            points, date: \.date, tokens: \.tokens, interval: barInterval, combine: +)
        // O eixo acompanha a barra do primeiro e do ultimo bloco: os dois sao
        // desenhados inteiros, mesmo caindo em parte fora do periodo.
        let dominioX = Aggregation.xDomainWithPadding(
            Aggregation.drawnRange(
                buckets: Array(Set(points.map(\.date))), interval: barInterval, range: range),
            points: 8, plotWidth: plotWidth)
        // Quartos medidos no dominio DESENHADO: dominioX pode ser mais largo que o
        // periodo (bloco parcial inteiro), e os quartos do periodo nao seriam os do
        // grafico.
        let legendPlacement = ChartInlineLegendPlacement.forSeries(
            peaks, date: { $0.date }, tokens: { $0.tokens }, range: dominioX
        )
        // Empilhamento desenhado por nos: o BarMark nao tem contorno, entao a
        // separacao de 0,75 pt entre as series vem do vao reservado em cada
        // fronteira interna (aparece o fundo do cartao).
        let dominio = chartYDomain(
            maxDailyModelSum(points), log: panel.logScale, inlineLegend: legendPlacement != .none)
        let alturaBase = plotHeight > 0 ? plotHeight : 320
        let vao = 1.0 * (dominio.upperBound - dominio.lowerBound) / Double(alturaBase)
        let segmentos = panel.logScale ? [] : Aggregation.stackedSegments(
            points, date: \.date, name: \.model, tokens: \.tokens,
            gap: vao)
        Chart {
            if panel.logScale {
                ForEach(points) { point in
                    if point.tokens > 0 {
                        let largura = barWidth(in: dominioX)
                        BarMark(
                            x: .value("Quando", Aggregation.barSpan(for: point.date, interval: barInterval).center),
                            yStart: .value("Base", 1.0),
                            yEnd: .value("Tokens", Double(point.tokens)),
                            width: .fixed(largura / Double(max(1, orderedNames.count)))
                        )
                        .position(
                            by: .value("Modelo", point.model), axis: .horizontal,
                            span: .fixed(largura))
                        .foregroundStyle(
                            Palette.modelGradient(hex: hexByModel[point.model] ?? Palette.fallbackModelHex))
                    }
                }
            } else {
                ForEach(segmentos, id: \.self) { segmento in
                    segmentMark(segmento, largura: barWidth(in: dominioX), hexes: hexByModel)
                }
            }
            if let hoverDate {
                // A barra e desenhada no CENTRO do bloco: a regua tem de cair na
                // barra, nao no inicio do bloco (que fica no vao entre barras).
                RuleMark(
                    x: .value(
                        "Quando", Aggregation.barSpan(for: hoverDate, interval: barInterval).center)
                )
                .foregroundStyle(.secondary)
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
            }
        }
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
                .onGeometryChange(for: CGSize.self) {
                    $0.size
                } action: { tamanho in
                    plotHeight = tamanho.height
                    plotWidth = tamanho.width
                }
        }
        .modifier(
            TimeHoverOverlay(hoverDate: $hoverDate, dates: Array(Set(points.map(\.date))).sorted()) { date in
                modelDayCard(date: date, points: points, hexByModel: hexByModel)
            }
        )
        // Eixo no dominio estendido: o tick do primeiro bloco parcial cai no
        // CENTRO da barra, que pode ser anterior ao periodo mas esta dentro do
        // dominio desenhado (a barra e desenhada inteira). O CHARTOVERSHIP
        // deste modifier e o ULTIMO do encadeamento — dois chartOverlay no
        // mesmo chart se sobrescrevem.
        .modifier(
            ChartTimeAxis(
                range: dominioX, interval: barInterval,
                larguraRotulos: plotWidth > 0 ? Double(plotWidth) : 1_200))
    }

    /// Serie por dia: modelos de topo mais o resto do dia como "Outros", para
    /// a barra fechar com o TOTAL do periodo.
    /// Marca de um segmento: largura um pouco menor que a faixa e, no modo log,
    /// barras lado a lado (somar no log nao faz sentido).
    /// Intervalo de cada barra: o escolhido no painel ou o automatico.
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

    @ChartContentBuilder
    private func segmentMark(
        _ segmento: Aggregation.StackedSegment, largura: Double, hexes: [String: UInt32]
    ) -> some ChartContent {
        // Barra natural do bloco, sempre com a mesma largura: o eixo X e que se
        // estende para a do primeiro e do ultimo bloco caberem inteiras.
        let centro = Aggregation.barSpan(for: segmento.date, interval: barInterval).center
        // Mesmo degrade dos verticais por modelo: escuro na base do segmento,
        // cor pura na ponta.
        let degrade = Palette.modelGradient(hex: hexes[segmento.name] ?? Palette.fallbackModelHex)
        BarMark(
            x: .value("Quando", centro),
            yStart: .value("Base", segmento.start),
            yEnd: .value("Tokens", segmento.end),
            width: .fixed(largura)
        )
        .foregroundStyle(degrade)
    }

    private func stackedPoints(tools: Set<ToolID>, limit: Int) -> [ModelPoint] {
        let top = store.modelBuckets(
            range: range, tools: tools, limit: limit, pinned: panel.pinnedModels,
            interval: barInterval)
        return top + otherPoints(tools: tools, topPoints: top)
    }

    private func otherPoints(tools: Set<ToolID>, topPoints: [ModelPoint]) -> [ModelPoint] {
        var shownByDate = [Date: Int]()
        for point in topPoints {
            shownByDate[point.date, default: 0] += point.tokens
        }
        var totalByDate = [Date: Int]()
        for bucket in store.buckets(
            range: range, tools: tools, interval: barInterval) {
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

    /// Cor para a serie "Outros" (que nao e um modelo): mantem a cor derivada
    /// da propria fila da legenda; vazio quando Outros nao esta presente.
    private func outrosColor(orderedNames: [String]) -> [String: UInt32] {
        guard orderedNames.contains("Outros") else { return [:] }
        return ["Outros": Palette.distinctHexes(for: orderedNames)["Outros"] ?? Palette.fallbackModelHex]
    }

    private func modelDayCard(date: Date, points: [ModelPoint], hexByModel: [String: UInt32]) -> some View {
        let rows = points.filter { $0.date == date && $0.tokens > 0 }.sorted { $0.tokens > $1.tokens }
        let dayTotal = rows.reduce(0) { $0 + $1.tokens }
        return VStack(alignment: .leading, spacing: 3) {
            Text(Aggregation.hoverLabel(date, range: range, interval: barInterval))
                .font(.system(size: 11, weight: .semibold))
            ForEach(rows) { point in
                HStack(spacing: 6) {
                    // Tamanho fixo e igual em toda linha: a fonte do rotulo nunca
                    // muda de tamanho nem e comprimida pelo nome do modelo. A cor
                    // vai na bolinha; o nome fica no texto do tema.
                    SeriesDot(color: Color(hex: hexByModel[point.model] ?? Palette.fallbackModelHex))
                    Text(point.model)
                        .font(.system(size: 11))
                        .foregroundStyle(store.settings.theme.text)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .truncationMode(.middle)
                    Spacer(minLength: 4)
                    Text(compact(point.tokens))
                        .font(.system(size: 11))
                }
            }
            if rows.count > 1 {
                Text("TOTAL \(compact(dayTotal))")
                    .font(.system(size: 11, weight: .semibold))
            }
        }
        .padding(8)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
        .shadow(radius: 2)
    }
}
