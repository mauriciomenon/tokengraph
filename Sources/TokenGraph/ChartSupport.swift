import Charts
import SwiftUI
import TokenGraphCore

func compact(_ value: Int) -> String {
    TokenFormat.people(value)
}

func nearestDate(to date: Date, in dates: [Date]) -> Date? {
    dates.min { abs($0.timeIntervalSince(date)) < abs($1.timeIntervalSince(date)) }
}

struct TimeHoverOverlay<Card: View>: ViewModifier {
    @Binding var hoverDate: Date?
    var dates: [Date]
    @ViewBuilder var card: (Date) -> Card
    @State private var cardHeight: CGFloat = 0

    func body(content: Content) -> some View {
        content.chartOverlay { proxy in
            GeometryReader { geo in
                let selectAt: (CGPoint) -> Void = { location in
                    guard let plotAnchor = proxy.plotFrame else {
                        hoverDate = nil
                        return
                    }
                    let frame = geo[plotAnchor]
                    guard frame.contains(location),
                          let date = proxy.value(atX: location.x - frame.minX, as: Date.self) else {
                        hoverDate = nil
                        return
                    }
                    let snapped = nearestDate(to: date, in: dates)
                    if snapped != hoverDate { hoverDate = snapped }
                }
                ZStack(alignment: .topLeading) {
                    Rectangle()
                        .fill(.clear)
                        .contentShape(Rectangle())
                        .onTapGesture(coordinateSpace: .local, perform: selectAt)
                    if let hoverDate, let plotAnchor = proxy.plotFrame, let xPos = proxy.position(forX: hoverDate) {
                        let frame = geo[plotAnchor]
                        let width = min(300, geo.size.width)
                        let height = min(cardHeight, geo.size.height)
                        // Card ao LADO da linha de hover (nunca sobre a barra):
                        // a direita por padrao; sem espaco, vira para a
                        // esquerda. Sempre dentro do plot, longe do eixo 0
                        // (base) e do fim do grafico.
                        let gap: CGFloat = 10
                        let lineX = frame.minX + xPos
                        let fitsRight = lineX + gap + width <= frame.maxX
                        // A direita da linha por padrao; sem espaco, a
                        // esquerda, sempre preso dentro do plot.
                        let xCenter = fitsRight
                            ? lineX + gap + width / 2
                            : max(lineX - gap - width / 2, frame.minX + width / 2)
                        let yCenter = min(
                            frame.minY + gap + height / 2,
                            geo.size.height - height / 2
                        )
                        ScrollView {
                            card(hoverDate)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { cardHeight = $0 }
                        }
                        .frame(width: width, height: height)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
                        .position(x: xCenter, y: yCenter)
                    }
                }
                .onContinuousHover { phase in
                    switch phase {
                    case .active(let location):
                        selectAt(location)
                    case .ended:
                        hoverDate = nil
                    }
                }
            }
        }
    }

}

struct ToolHoverCard: View {
    var date: Date
    var points: [TimeBucket]
    var tools: [ToolID]
    var colorMode: ColorMode
    var settings: AppSettings
    var showPercent: Bool
    var range: ClosedRange<Date>
    var scheme: ColorScheme

    /// Intervalo desenhado no painel: o rotulo do hover segue ele.
    var interval: SampleInterval? = nil

    var body: some View {
        // Card de hover na ordem de uso do dia: maior consumo primeiro, com
        // desempate pelo nome da ferramenta.
        let rows = points
            .filter { $0.date == date && $0.tokens > 0 }
            .sorted { lhs, rhs in
                lhs.tokens != rhs.tokens ? lhs.tokens > rhs.tokens : lhs.tool.rawValue < rhs.tool.rawValue
            }
        let dayTotal = rows.reduce(0) { $0 + $1.tokens }
        // Mesma resolucao de cores do grafico: o circulo acompanha a
        // variante de luminosidade quando ha desempate de vizinhanca.
        let resolvedColors = Palette.distinctSeriesColors(
            for: tools, mode: colorMode, settings: settings, scheme: scheme
        )
        VStack(alignment: .leading, spacing: 3) {
            Text(Aggregation.hoverLabel(date, range: range, interval: interval))
                .font(.system(size: 11, weight: .semibold))
            ForEach(rows) { point in
                let color = resolvedColors[
                    tools.firstIndex(of: point.tool).map { min($0, resolvedColors.count - 1) }
                        ?? max(0, resolvedColors.count - 1)
                ] ?? Palette.seriesColor(
                    for: point.tool,
                    index: 0,
                    mode: colorMode,
                    settings: settings,
                    scheme: scheme
                )
                HStack(spacing: 6) {
                    SeriesDot(color: color)
                    Text(point.tool.title)
                        .font(.system(size: 11))
                        .foregroundStyle(settings.theme.text)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                    Text(compact(point.tokens))
                        .font(.system(size: 11))
                    if showPercent, dayTotal > 0 {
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

/// Bolinha da cor da serie. E ela que carrega a cor nas legendas e nos cartoes
/// de hover, sempre ao lado do nome no texto do TEMA: nome colorido ficava com
/// contraste baixo nos tons escuros sobre cartao escuro (e o usuario lia como
/// fonte menor) e sumia nos tons claros.
struct SeriesDot: View {
    let color: Color
    var diameter: CGFloat = 9

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: diameter, height: diameter)
    }
}

func peopleAxisText(_ value: AxisValue) -> Text {
    if let number = value.as(Int.self) {
        return Text(TokenFormat.people(number))
    }
    if let number = value.as(Double.self) {
        return Text(TokenFormat.people(Int(number.rounded())))
    }
    return Text("")
}

/// Domínio Y com 10% de folga acima do maior valor; log começa em 1. Com a
/// legenda flutuando dentro da area de plotagem, o teto ganha tambem a folga da
/// altura dela: sem isso a barra mais alta encosta na caixa da legenda.
func chartYDomain(_ maxValue: Int, log: Bool, inlineLegend: Bool = false) -> ClosedRange<Double> {
    let top = Aggregation.chartTop(
        maxValue, log: log, legendGuard: inlineLegend ? ChartInlineLegend.guardFraction : 0)
    return log ? 1...top : 0...top
}

/// Em escala log, 0 vira 1 (chão do domínio); em linear permanece 0.

/// Dominio Y do grafico vertical por modelo com guarda para o chip de valor:
/// a maior barra ocupa no maximo ~87% da altura em linear e em log (na
/// escala log a folga e resolvida no espaco dos logaritmos, nao
/// multiplicando o teto).
func verticalValueDomain(_ maxValue: Int, log isLog: Bool) -> ClosedRange<Double> {
    let peak = Double(max(maxValue, 1))
    if isLog {
        let upper = max(exp(log(peak) / 0.87), peak * 2, 10)
        return 1...upper
    }
    return 0...(peak * 1.15)
}
func chartYValue(_ tokens: Int, log: Bool) -> Double {
    log ? Double(max(tokens, 1)) : Double(tokens)
}

/// Linha de rotulos do eixo X de barras, desenhada POR NOS: o texto fica
/// centrado no pixel exato do centro da barra — o AxisValueLabel do Charts

struct ChartTimeAxis: ViewModifier {
    var range: ClosedRange<Date>
    /// Intervalo das BARRAS: rotulos no CENTRO de cada barra em STRIDE (todos
    /// os blocos com grade pontilhada menor; rotulos com tick, cobrindo o
    /// fim). Nil = grafico de linha: ticks por escala, no instante real.
    var interval: SampleInterval? = nil
    /// Largura do plot para o stride de rotulos (default para export/lote).
    var larguraRotulos: Double = 1_200

    /// Respiro reservado ABAIXO do plot para a faixa dos rotulos do eixo. O
    /// `Text` fica centrado a 9 pt da borda inferior do plot e ocupa ate ~14 pt
    /// (medido no app, captura 2x: rotulos em 5,5..14,0 pt). O Charts nao
    /// reserva essa faixa (nao ha `AxisValueLabel`), entao o item SEGUINTE do
    /// VStack do painel — o rodape "Periodo:" — cai dentro dela (medido: topo do
    /// rodape a ~10 pt, sobreposto aos rotulos). 8 pt de folga somam ao
    /// espacamento do VStack e poem o rodape abaixo da faixa.
    static let respiroDosRotulos: CGFloat = 8

    /// Meia largura de rotulo assumida para o texto nao passar da area de
    /// plotagem: 38 pt e a mesma largura de rotulo do stride do eixo de barra.
    /// So aperta as PONTAS (o eixo de linha tem tick na propria borda do
    /// dominio; o de barra ja ganha o recuo de meio rotulo).
    static let meiaLarguraRotulo: CGFloat = 19

    /// Centro do rotulo no pixel do tick, preso dentro da area de plotagem.
    private func centroDoRotulo(_ x: CGFloat, plot: CGRect) -> CGFloat {
        min(max(x, plot.minX + Self.meiaLarguraRotulo + 2), plot.maxX - Self.meiaLarguraRotulo - 2)
    }

    func body(content: Content) -> some View {
        content
            .chartXAxis {
            if let interval {
                // Grade menor: TODOS os blocos, pontilhada e sutil.
                AxisMarks(values: Aggregation.barMinorGrid(for: range, interval: interval)) { _ in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [2, 4]))
                        .foregroundStyle(.secondary.opacity(0.30))
                }
                // Ticks destacados SEM rotulo: o rotulo vem pelo chartOverlay
                // abaixo, no pixel exato do centro da barra (o AxisValueLabel
                // do Charts ancora pela ESQUERDA no tick, nunca centra).
                AxisMarks(
                    values: Aggregation.barAxisTicks(
                        for: range, interval: interval, larguraRotulos: larguraRotulos)
                ) { _ in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.7, dash: [3, 3]))
                        .foregroundStyle(.secondary.opacity(0.55))
                    AxisTick().foregroundStyle(.secondary)
                }
            } else {
                // Ticks por ESCALA e tambem SEM rotulo: o mesmo `AxisValueLabel`
                // do Charts ancora o texto pela ESQUERDA no tick (medido no app:
                // rotulo deslocado meia largura para a direita em relacao a
                // grade), entao o eixo de LINHA usa o MESMO caminho da barra.
                AxisMarks(values: Aggregation.axisTicks(for: range)) { _ in
                    AxisGridLine()
                    AxisTick()
                }
            }
        }
        // A faixa dos rotulos NAO e reservada pelo Charts (nao ha
        // AxisValueLabel): reserva propria, senao o item seguinte do VStack do
        // painel (rodape "Periodo:") cai dentro dela.
        .padding(.bottom, Self.respiroDosRotulos)
        .chartOverlay { proxy in
            GeometryReader { geo in
                // position(forX:) e relativo a AREA DE PLOTAGEM, nao a view
                // inteira — a mesma convencao que o hover usa em
                // `value(atX: location.x - frame.minX)`. Sem somar a origem do
                // plot o rotulo saia inteiro para a esquerda pela largura do
                // eixo Y: medido no app, 48 pt de deslocamento em barras de
                // 160 pt (96,5 px em captura 2x) e o MESMO em painel estreito e
                // largo — logo geometrico, nao de dominio.
                let plot = proxy.plotFrame.map { geo[$0] }
                let baseY = plot?.maxY ?? geo.size.height
                let origemX = plot?.minX ?? 0
                // Barra: centro de cada BLOCO (barAxisTicks), rotulo pelo dia do
                // bloco. Linha: ticks por ESCALA em stride pela largura, rotulo
                // pelo instante real.
                let ticks: [(data: Date, texto: String)] = interval.map { intervalo in
                    Aggregation.barAxisTicks(
                        for: range, interval: intervalo, larguraRotulos: larguraRotulos
                    ).map { ($0, Aggregation.barAxisLabel($0, interval: intervalo, range: range)) }
                } ?? Aggregation.labelsInStride(
                    Aggregation.axisTicks(for: range), larguraRotulos: larguraRotulos
                ).map { ($0, Aggregation.axisLabel($0, range: range)) }
                ZStack(alignment: .topLeading) {
                    ForEach(Array(ticks.enumerated()), id: \.offset) { _, tick in
                        if let x = proxy.position(forX: tick.data) {
                            Text(tick.texto)
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                                .fixedSize()
                                .position(
                                    x: plot.map { centroDoRotulo(origemX + x, plot: $0) }
                                        ?? origemX + x,
                                    y: baseY + 9)
                        }
                    }
                }
                .allowsHitTesting(false)
            }
        }
    }
}

func maxDailySum(_ points: [TimeBucket]) -> Int {
    var byDate: [Date: Int] = [:]
    for point in points {
        byDate[point.date, default: 0] += point.tokens
    }
    return byDate.values.max() ?? 0
}

/// Controle "Visivel: N" com o mesmo formato do rodape dos seletores da sidebar:
/// define quantos itens o grafico desenha, de 0 ao total disponivel. Fica no fim
/// da linha de itens, alinhado a direita, para nao mexer no que ja existe.
struct VisibleCountControl: View {
    @Binding var count: Int
    let help: String
    /// Piso do seletor. Os paineis de modelo que desenham a partir do ajuste de
    /// Settings ("Modelos visiveis") comecam em 5, o mesmo piso do ajuste.
    var minimum: Int = 0
    /// Teto do seletor. O padrao e o teto global; as skills passam um teto maior
    /// quando o botao de exibir mais ja somou paginas, para o controle nao
    /// reportar 12 com 24 linhas na tela.
    var maximum: Int = VisibleCountControl.maxVisible

    /// Teto de itens exibidos nos graficos, igual para todo painel.
    static let maxVisible = VisibleLimits.maximum

    var body: some View {
        HStack(spacing: 4) {
            Text("Visível:")
                .font(.caption)
                .foregroundStyle(.secondary)
            Picker("Exibir", selection: Binding(
                get: { min(max(count, minimum), max(minimum, maximum)) },
                set: { count = min(max($0, minimum), max(minimum, maximum)) }
            )) {
                ForEach(minimum...max(minimum, maximum), id: \.self) { Text("\($0)").tag($0) }
            }
            .labelsHidden()
            .frame(width: 56)
        }
        .help(help)
    }
}

/// Legenda inferior alinhada com o zero do eixo Y: os rotulos comecam depois
/// da calha dos valores (o recuo onde o zero do eixo fica) em vez de colar no
/// canto esquerdo do quadro.
/// Medidas compartilhadas das legendas desenhadas pelo app.
enum ChartLegendMetrics {
    /// Recuo para os rotulos comecarem depois da calha do eixo Y (o recuo onde
    /// o zero do eixo fica). Era um 48 solto em tres arquivos.
    static let axisInset: CGFloat = 48
}

struct ChartZeroLegend: View {
    let entries: [(name: String, color: Color)]
    var theme: AppTheme = .dark

    var body: some View {
        HStack(spacing: 14) {
            ForEach(Array(entries.enumerated()), id: \.offset) { _, entry in
                HStack(spacing: 5) {
                    SeriesDot(color: entry.color)
                    Text(entry.name)
                        .font(.caption)
                        // Cor CONCRETA do tema, nunca `.secondary`: estilo
                        // hierarquico dentro de `chartLegend` herda a cor de
                        // destaque do proprio Charts e o texto sai azul
                        // apagado, ilegivel, em todos os temas escuros.
                        .foregroundStyle(theme.text)
                        .lineLimit(1)
                }
            }
        }
        .padding(.leading, ChartLegendMetrics.axisInset)
    }
}

/// Layout de legenda que quebra em linhas quando os itens nao cabem na largura.
/// Sem ele a legenda flutuante passava da area do grafico e as ultimas entradas
/// apareciam cortadas nas duas pontas.
struct WrapLayout: Layout {
    var spacing: CGFloat = 10
    var lineSpacing: CGFloat = 5

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let larguraMaxima = proposal.width ?? .infinity
        var linha: CGFloat = 0
        var altura: CGFloat = 0
        var largura: CGFloat = 0
        var alturaLinha: CGFloat = 0
        for sub in subviews {
            let tamanho = sub.sizeThatFits(.unspecified)
            if linha > 0, linha + spacing + tamanho.width > larguraMaxima {
                largura = max(largura, linha)
                altura += alturaLinha + lineSpacing
                linha = 0
                alturaLinha = 0
            }
            linha += (linha > 0 ? spacing : 0) + tamanho.width
            alturaLinha = max(alturaLinha, tamanho.height)
        }
        largura = max(largura, linha)
        altura += alturaLinha
        return CGSize(width: min(larguraMaxima, largura), height: altura)
    }

    func placeSubviews(
        in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
    ) {
        var x = bounds.minX
        var y = bounds.minY
        var alturaLinha: CGFloat = 0
        for sub in subviews {
            let tamanho = sub.sizeThatFits(.unspecified)
            if x > bounds.minX, x + tamanho.width > bounds.maxX {
                x = bounds.minX
                y += alturaLinha + lineSpacing
                alturaLinha = 0
            }
            sub.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(tamanho))
            x += tamanho.width + spacing
            alturaLinha = max(alturaLinha, tamanho.height)
        }
    }
}

/// Legenda em linha flutuando DENTRO do grafico, no topo: economiza a linha
/// inferior. So entra quando ha espaco razoavel (criterio do chamador, que
/// conhece os dados). Vidro conforme o tema (degradue translucido cartao ->
/// fundo, seguro no export: material nao renderiza no ImageRenderer) e
/// contorno ultrafino no texto pela cor de contraste do tema.
struct ChartInlineLegend: View {
    let entries: [(name: String, color: Color)]
    let theme: AppTheme

    /// Altura da caixa da legenda (texto .footnote mais o padding) e altura de
    /// referencia da area de plotagem. A razao entre as duas e a folga que o
    /// teto do eixo reserva enquanto a legenda flutua dentro do grafico: a barra
    /// mais alta fica em ~85% da altura e a legenda cabe acima dela.
    static let guardHeight: CGFloat = 24
    static let referencePlotHeight: CGFloat = 320
    static var guardFraction: Double { Double(guardHeight / referencePlotHeight) }

    /// Esquema em uso: o tema `.system` nao define um, e sem isto o contorno
    /// saia branco tambem no escuro (o halo sumia sobre as linhas).
    @Environment(\.colorScheme) private var esquema

    private var textOutline: Color {
        let escuro = (theme.colorScheme ?? esquema) == .dark
        return escuro ? Color.black.opacity(0.55) : Color.white.opacity(0.9)
    }

    var body: some View {
        WrapLayout(spacing: 12, lineSpacing: 5) {
            ForEach(Array(entries.enumerated()), id: \.offset) { _, entry in
                HStack(spacing: 5) {
                    SeriesDot(color: entry.color)
                    Text(entry.name)
                        .font(.footnote)
                        .foregroundStyle(theme.text)
                        .lineLimit(1)
                        .fixedSize()
                        .shadow(color: textOutline, radius: 0.4, x: 0.6, y: 0)
                        .shadow(color: textOutline, radius: 0.4, x: -0.6, y: 0)
                        .shadow(color: textOutline, radius: 0.4, x: 0, y: 0.6)
                        .shadow(color: textOutline, radius: 0.4, x: 0, y: -0.6)
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(
            LinearGradient(
                colors: [theme.card.opacity(0.5), theme.background.opacity(0.78)],
                startPoint: .top, endPoint: .bottom
            ),
            in: RoundedRectangle(cornerRadius: 6)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .strokeBorder(theme.cardBorder, lineWidth: 0.5)
        )
    }
}

/// Onde a legenda interna cabe sem cobrir picos das series.
enum ChartInlineLegendPlacement {
    case topLeading
    case topTrailing
    case none

    /// Criterio: a legenda ocupa o topo de um dos lados. Ela so entra se, na
    /// quarta inicial (ou final) do periodo, o pico das series fica abaixo de
    /// 60% do maximo global — o espaco de respiracao do dominio (max*1.1)
    /// nao e suficiente para garantir leitura livre de sobreposicao.
    static func forSeries<POINT>(
        _ points: [POINT], date: (POINT) -> Date, tokens: (POINT) -> Int, range: ClosedRange<Date>
    ) -> ChartInlineLegendPlacement {
        guard let maxTokens = points.map(tokens).max(), maxTokens > 0 else { return .none }
        let start = range.lowerBound.timeIntervalSince1970
        let end = range.upperBound.timeIntervalSince1970
        guard end > start else { return .none }
        let quarter = (end - start) / 4
        func peak(_ from: Double, _ until: Double) -> Int {
            points
                .filter { point in
                    let stamp = date(point).timeIntervalSince1970
                    return stamp >= from && stamp <= until
                }
                .map(tokens)
                .max() ?? 0
        }
        let threshold = Double(maxTokens) * 0.6
        if Double(peak(start, start + quarter)) <= threshold { return .topLeading }
        if Double(peak(end - quarter, end)) <= threshold { return .topTrailing }
        return .none
    }
}

extension ChartInlineLegendPlacement {
    /// Alinhamento correspondente para o modificador chartLegend.
    var chartAlignment: Alignment {
        switch self {
        case .topLeading: .topLeading
        case .topTrailing: .topTrailing
        case .none: .leading
        }
    }
}
