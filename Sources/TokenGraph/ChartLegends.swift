import AppKit
import Charts
import SwiftUI
import TokenGraphCore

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
        var positionX = bounds.minX
        var positionY = bounds.minY
        var alturaLinha: CGFloat = 0
        for sub in subviews {
            let tamanho = sub.sizeThatFits(.unspecified)
            if positionX > bounds.minX, positionX + tamanho.width > bounds.maxX {
                positionX = bounds.minX
                positionY += alturaLinha + lineSpacing
                alturaLinha = 0
            }
            sub.place(at: CGPoint(x: positionX, y: positionY), proposal: ProposedViewSize(tamanho))
            positionX += tamanho.width + spacing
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
    nonisolated static let guardHeight: CGFloat = 24
    nonisolated static let referencePlotHeight: CGFloat = 320
    nonisolated static var guardFraction: Double { Double(guardHeight / referencePlotHeight) }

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

/// Legenda dos graficos de serie: rodape quando nao ha lado livre no plot,
/// sobreposta no canto livre quando ha. O respiro de 16 pt reserva a faixa
/// dos rotulos do eixo X; sem ele o Charts puxa a legenda para cima deles.
struct PanelChartLegend: ViewModifier {
    let placement: ChartInlineLegendPlacement
    let entries: [(name: String, color: Color)]
    let theme: AppTheme

    func body(content: Content) -> some View {
        content.chartLegend(
            position: placement == .none ? .bottom : .overlay,
            alignment: placement.chartAlignment
        ) {
            if placement == .none {
                ChartZeroLegend(entries: entries, theme: theme)
                    .padding(.top, 16)
            } else {
                ChartInlineLegend(entries: entries, theme: theme)
            }
        }
    }
}

/// Eixo Y de tokens a esquerda com rotulos legiveis. `discreto` e o estilo dos
/// graficos de barras verticais: grade tracejada sutil e ~6 marcas.
struct PeopleYAxis: ViewModifier {
    var discreto = false

    func body(content: Content) -> some View {
        if discreto {
            content.chartYAxis {
                AxisMarks(position: .leading, values: .automatic(desiredCount: 6)) { value in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [3, 3]))
                        .foregroundStyle(.secondary.opacity(0.35))
                    AxisTick().foregroundStyle(.secondary.opacity(0.6))
                    AxisValueLabel(anchor: .trailing) { peopleAxisText(value) }
                }
            }
        } else {
            content.chartYAxis {
                AxisMarks(position: .leading) { value in
                    AxisGridLine()
                    AxisTick()
                    AxisValueLabel(anchor: .trailing) { peopleAxisText(value) }
                }
            }
        }
    }
}
