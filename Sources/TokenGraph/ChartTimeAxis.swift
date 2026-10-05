import AppKit
import Charts
import SwiftUI
import TokenGraphCore

struct ChartTimeAxis: ViewModifier {
    var range: ClosedRange<Date>
    /// Intervalo das BARRAS: rotulos no CENTRO de cada barra em STRIDE (todos
    /// os blocos com grade pontilhada menor; rotulos com tick, cobrindo o
    /// fim). Nil = grafico de linha: ticks por escala, no instante real.
    var interval: SampleInterval?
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
    private func centroDoRotulo(_ positionX: CGFloat, plot: CGRect) -> CGFloat {
        min(max(positionX, plot.minX + Self.meiaLarguraRotulo + 2), plot.maxX - Self.meiaLarguraRotulo - 2)
    }

    private var ticks: [(data: Date, texto: String)] {
        interval.map { intervalo in
            Aggregation.barAxisTicks(
                for: range, interval: intervalo, larguraRotulos: larguraRotulos
            ).map { ($0, Aggregation.barAxisLabel($0, interval: intervalo, range: range)) }
        }
            ?? Aggregation.labelsInStride(
                Aggregation.axisTicks(for: range), larguraRotulos: larguraRotulos
            ).map { ($0, Aggregation.axisLabel($0, range: range)) }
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
                    ZStack(alignment: .topLeading) {
                        ForEach(ticks, id: \.data) { tick in
                            if let positionX = proxy.position(forX: tick.data) {
                                Text(tick.texto)
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.secondary)
                                    .fixedSize()
                                    .position(
                                        x: plot.map { centroDoRotulo(origemX + positionX, plot: $0) }
                                            ?? origemX + positionX,
                                        y: baseY + 9)
                            }
                        }
                    }
                    .allowsHitTesting(false)
                }
            }
    }
}
