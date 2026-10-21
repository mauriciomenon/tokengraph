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

    private func cardPosition(xPosition: CGFloat, frame: CGRect, size: CGSize) -> CGPoint {
        let width = min(300, size.width)
        let height = min(cardHeight, size.height)
        let gap: CGFloat = 10
        let lineX = frame.minX + xPosition
        let fitsRight = lineX + gap + width <= frame.maxX
        let centerX =
            fitsRight
            ? lineX + gap + width / 2
            : max(lineX - gap - width / 2, frame.minX + width / 2)
        let centerY = min(frame.minY + gap + height / 2, size.height - height / 2)
        return CGPoint(x: centerX, y: centerY)
    }

    private func selectedDate(at location: CGPoint, proxy: ChartProxy, geometry: GeometryProxy) -> Date? {
        guard let plotAnchor = proxy.plotFrame else { return nil }
        let frame = geometry[plotAnchor]
        guard frame.contains(location),
            let date = proxy.value(atX: location.x - frame.minX, as: Date.self)
        else { return nil }
        return nearestDate(to: date, in: dates)
    }

    func body(content: Content) -> some View {
        content.chartOverlay { proxy in
            GeometryReader { geo in
                let selectAt: (CGPoint) -> Void = { location in
                    let snapped = selectedDate(at: location, proxy: proxy, geometry: geo)
                    guard snapped != hoverDate else { return }
                    hoverDate = snapped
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
                        let position = cardPosition(xPosition: xPos, frame: frame, size: geo.size)
                        ScrollView {
                            card(hoverDate)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .onGeometryChange(for: CGFloat.self) {
                                    $0.size.height
                                } action: {
                                    cardHeight = $0
                                }
                        }
                        .frame(width: width, height: height)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
                        .position(position)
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

/// Linha de um cartao de hover: uma serie (ferramenta ou modelo) no instante.
struct SeriesHoverRow: Identifiable {
    var name: String
    var color: Color
    var tokens: Int
    var id: String { name }
}

/// Cartao de hover UNICO dos graficos de serie (ferramenta e modelo, linha e
/// barra): maior consumo primeiro com desempate pelo nome, % do instante e
/// TOTAL quando ha mais de uma serie. Antes eram tres cartoes com ordem,
/// porcentagem e total diferentes.
struct SeriesHoverCard: View {
    var label: String
    var rows: [SeriesHoverRow]
    var theme: AppTheme

    var body: some View {
        let ordered = rows.filter { $0.tokens > 0 }.sorted { lhs, rhs in
            if lhs.tokens != rhs.tokens { return lhs.tokens > rhs.tokens }
            return lhs.name.localizedCompare(rhs.name) == .orderedAscending
        }
        let total = ordered.reduce(0) { $0 + $1.tokens }
        VStack(alignment: .leading, spacing: 3) {
            Text(label).font(.system(size: 11, weight: .semibold))
            ForEach(ordered) { row in
                HStack(spacing: 6) {
                    SeriesDot(color: row.color)
                    Text(row.name)
                        .font(.system(size: 11))
                        .foregroundStyle(theme.text)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                    Spacer(minLength: 4)
                    Text(compact(row.tokens)).font(.system(size: 11))
                    if ordered.count > 1, total > 0 {
                        Text(TokenFormat.percent(row.tokens, of: total))
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                }
            }
            if ordered.count > 1 {
                Text("TOTAL \(compact(total))").font(.system(size: 11, weight: .semibold))
            }
        }
        .padding(8)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
        .shadow(radius: 2)
    }
}

/// Cartao de hover por ferramenta: cores pela regra unica (Palette.toolColors)
/// sobre as ferramentas do painel.
struct ToolHoverCard: View {
    var date: Date
    var points: [TimeBucket]
    var tools: [ToolID]
    var colorMode: ColorMode
    var settings: AppSettings
    @Environment(\.temaDoGrafico) private var temaDoGrafico
    var range: ClosedRange<Date>
    var scheme: ColorScheme
    /// Intervalo desenhado no painel: o rotulo do hover segue ele.
    var interval: SampleInterval?
    /// Grafico de barras: bloco parcial ganha a nota ("* semana parcial") no rotulo.
    var barras = false

    var body: some View {
        let cores = Palette.toolColors(for: tools, mode: colorMode, settings: settings, scheme: scheme)
        SeriesHoverCard(
            label: barras && interval != nil
                ? Aggregation.barHoverLabel(date, period: range, interval: interval ?? .days1)
                : Aggregation.hoverLabel(date, range: range, interval: interval),
            rows: points.filter { $0.date == date }.map {
                SeriesHoverRow(name: $0.tool.title, color: cores[$0.tool] ?? .accentColor, tokens: $0.tokens)
            },
            theme: temaDoGrafico ?? settings.theme)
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
    if let number = value.as(Double.self) {
        // Formato unico (TokenFormat.people), inclusive o B: o eixo usava copia propria.
        return Text(TokenFormat.people(Int(number.rounded())))
    }
    if let number = value.as(Int.self) {
        return Text(TokenFormat.people(number))
    }
    return Text("")
}

/// Domínio Y com 10% de folga acima do maior valor; log começa em 1.
func chartYDomain(_ maxValue: Int, log: Bool) -> ClosedRange<Double> {
    let top = Aggregation.chartTop(maxValue, log: log)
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
    /// Itens desenhados de fato (fixados mudam o numero). Nil
    /// quando o painel desenha exatamente o ajuste.
    var drawn: Int?

    /// Teto de itens exibidos nos graficos, igual para todo painel.
    static let maxVisible = VisibleLimits.maximum

    var body: some View {
        HStack(spacing: 4) {
            Text("Visível:")
                .font(.caption)
                .foregroundStyle(.secondary)
                // Nunca espremer o rotulo: sem isto ele virava uma letra por linha.
                .lineLimit(1)
                .fixedSize()
            Picker(
                "Exibir",
                selection: Binding(
                    get: { min(max(count, minimum), max(minimum, maximum)) },
                    set: { count = min(max($0, minimum), max(minimum, maximum)) }
                )
            ) {
                ForEach(minimum...max(minimum, maximum), id: \.self) { Text("\($0)").tag($0) }
            }
            .labelsHidden()
            .frame(width: 56)
            if let drawn, drawn != count {
                Text("\(drawn) no gráfico")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .fixedSize()
            }
        }
        .help(help)
    }
}

/// Legenda inferior alinhada com o zero do eixo Y: os rotulos comecam depois
/// da calha dos valores (o recuo onde o zero do eixo fica) em vez de colar no
/// canto esquerdo do quadro.
/// Medidas compartilhadas das legendas desenhadas pelo app.
