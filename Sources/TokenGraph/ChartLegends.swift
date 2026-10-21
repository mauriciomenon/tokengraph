import AppKit
import Charts
import SwiftUI
import TokenGraphCore

enum ChartLegendMetrics {
    /// Recuo para os rotulos comecarem depois da calha do eixo Y (o recuo onde
    /// o zero do eixo fica). Era um 48 solto em tres arquivos.
    static let axisInset: CGFloat = 48
}

/// Legenda de rodape de todos os graficos de serie: centralizada, sem recuo
/// lateral. Tenta sempre UMA linha (espacamento normal, depois mais justo, depois
/// fonte menor); quebrar em duas linhas, centradas, e o ultimo recurso.
struct ChartZeroLegend: View {
    let entries: [(name: String, color: Color)]
    var theme: AppTheme = .dark
    var nota: String?

    var body: some View {
        FittingLegendRow { font in
            ForEach(Array(entries.enumerated()), id: \.offset) { _, entry in
                HStack(spacing: 5) {
                    SeriesDot(color: entry.color)
                    Text(entry.name)
                        .font(font)
                        // Cor CONCRETA do tema, nunca `.secondary`: estilo
                        // hierarquico dentro de `chartLegend` herda a cor de
                        // destaque do proprio Charts e o texto sai azul
                        // apagado, ilegivel, em todos os temas escuros.
                        .foregroundStyle(theme.text)
                        .lineLimit(1)
                        .help(entry.name)
                }
            }
            // Texto simples no fim da legenda (ex.: "* semana parcial"), sem bolinha.
            if let nota {
                Text(nota).font(font).foregroundStyle(theme.text.opacity(0.7)).lineLimit(1)
            }
        }
    }
}

/// Uma linha centralizada sempre que couber; quebra so como ultimo recurso.
/// Ordem: espacamento 14, espacamento 8, fonte de 9 pt e de 8 pt com
/// espacamento curto e, por fim, linhas quebradas e centradas. No macOS
/// `.caption2` tem o mesmo corpo de `.caption` (10 pt), por isso os tamanhos
/// explicitos. As linhas inteiras tem tamanho fixo (nome nunca corta numa linha
/// que coube); so no ultimo recurso um nome maior que o painel corta com reticencias.
struct FittingLegendRow<Items: View>: View {
    @ViewBuilder var items: (Font) -> Items

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 14) { items(.caption) }.fixedSize()
            HStack(spacing: 8) { items(.caption) }.fixedSize()
            HStack(spacing: 6) { items(.system(size: 9)) }.fixedSize()
            HStack(spacing: 4) { items(.system(size: 8)) }.fixedSize()
            WrapLayout(spacing: 6, lineSpacing: 4, centered: true) { items(.system(size: 9)) }
        }
        .frame(maxWidth: .infinity)
    }
}

/// Layout de legenda que quebra em linhas quando os itens nao cabem na largura.
/// `centered` centraliza cada linha (legenda de rodape).
struct WrapLayout: Layout {
    var spacing: CGFloat = 10
    var lineSpacing: CGFloat = 5
    var centered = false

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let larguraMaxima = proposal.width ?? .infinity
        var linha: CGFloat = 0
        var altura: CGFloat = 0
        var largura: CGFloat = 0
        var alturaLinha: CGFloat = 0
        for sub in subviews {
            let tamanho = Self.limitado(sub.sizeThatFits(.unspecified), largura: larguraMaxima)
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
        // Monta as linhas primeiro para poder centralizar cada uma.
        var linhas: [[(LayoutSubview, CGSize)]] = [[]]
        var larguraLinha: CGFloat = 0
        for sub in subviews {
            let tamanho = Self.limitado(sub.sizeThatFits(.unspecified), largura: bounds.width)
            if !linhas[linhas.count - 1].isEmpty, larguraLinha + spacing + tamanho.width > bounds.width {
                linhas.append([])
                larguraLinha = 0
            }
            larguraLinha += (linhas[linhas.count - 1].isEmpty ? 0 : spacing) + tamanho.width
            linhas[linhas.count - 1].append((sub, tamanho))
        }
        var positionY = bounds.minY
        for linha in linhas where !linha.isEmpty {
            let largura = linha.map(\.1.width).reduce(0, +) + spacing * CGFloat(linha.count - 1)
            var positionX = centered ? bounds.minX + max(0, (bounds.width - largura) / 2) : bounds.minX
            let altura = linha.map(\.1.height).max() ?? 0
            for (sub, tamanho) in linha {
                sub.place(at: CGPoint(x: positionX, y: positionY), proposal: ProposedViewSize(tamanho))
                positionX += tamanho.width + spacing
            }
            positionY += altura + lineSpacing
        }
    }

    /// Item mais largo que a linha inteira fica com a largura da linha: o texto
    /// (de uma linha so) corta com reticencias em vez de vazar do painel.
    static func limitado(_ tamanho: CGSize, largura: CGFloat) -> CGSize {
        CGSize(width: min(tamanho.width, max(0, largura)), height: tamanho.height)
    }
}

/// Legenda dos graficos de serie: sempre no rodape, centralizada. O respiro de
/// 16 pt reserva a faixa dos rotulos do eixo X; sem ele o Charts puxa a legenda
/// para cima deles.
struct PanelChartLegend: ViewModifier {
    let entries: [(name: String, color: Color)]
    let theme: AppTheme
    /// Texto simples ao lado da legenda (ex.: "* semana parcial" nos graficos de barras).
    var nota: String?

    func body(content: Content) -> some View {
        content.chartLegend(position: .bottom, alignment: .center) {
            ChartZeroLegend(entries: entries, theme: theme, nota: nota)
                .padding(.top, 16)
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
