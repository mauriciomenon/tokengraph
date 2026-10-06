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

    private struct Rotulo {
        var data: Date
        var texto: String
        var centro: CGFloat
        var largura: CGFloat
    }

    private func rotulos(proxy: ChartProxy, plot: CGRect) -> [Rotulo] {
        let fonte = NSFont.monospacedDigitSystemFont(
            ofSize: NSFont.preferredFont(forTextStyle: .caption1).pointSize, weight: .regular)
        let candidatos = ticks.compactMap { tick -> Rotulo? in
            guard let posicao = proxy.position(forX: tick.data) else { return nil }
            let largura = (tick.texto as NSString).size(withAttributes: [.font: fonte]).width
            let centro = min(
                max(plot.minX + posicao, plot.minX + largura / 2 + 2),
                plot.maxX - largura / 2 - 2)
            return Rotulo(data: tick.data, texto: tick.texto, centro: centro, largura: largura)
        }
        guard let primeiro = candidatos.first, let ultimo = candidatos.last,
            candidatos.count > 1
        else { return candidatos }
        guard primeiro.centro + primeiro.largura / 2 + 4 <= ultimo.centro - ultimo.largura / 2
        else { return [ultimo] }
        var resultado = [primeiro]
        for candidato in candidatos.dropFirst().dropLast() {
            let anterior = resultado[resultado.count - 1]
            if candidato.centro - candidato.largura / 2 >= anterior.centro + anterior.largura / 2 + 4,
                candidato.centro + candidato.largura / 2 + 4 <= ultimo.centro - ultimo.largura / 2 {
                resultado.append(candidato)
            }
        }
        resultado.append(ultimo)
        return resultado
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
                    let plot = proxy.plotFrame.map { geo[$0] } ?? CGRect(origin: .zero, size: geo.size)
                    let baseY = plot.maxY
                    // Barra: centro de cada BLOCO (barAxisTicks), rotulo pelo dia do
                    // bloco. Linha: ticks por ESCALA em stride pela largura, rotulo
                    // pelo instante real.
                    ZStack(alignment: .topLeading) {
                        ForEach(rotulos(proxy: proxy, plot: plot), id: \.data) { rotulo in
                            Text(rotulo.texto)
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                                .fixedSize()
                                .position(x: rotulo.centro, y: baseY + 9)
                        }
                    }
                    .allowsHitTesting(false)
                }
            }
    }
}
