import Foundation
import Testing
@testable import TokenGraphCore

/// Legenda flutuante: o pico que decide o lado livre do grafico e o das barras
/// DESENHADAS. O item carrega o inicio do bloco, e a barra aparece no centro
/// dele: usar a data do item media os quartos do periodo deslocados de meio
/// intervalo e a legenda caia justamente sobre a barra mais alta.
extension AggregationTests {
    @Test func picoDaBarraUsaOCentroDesenhadoDoBloco() {
        let calendar = calendarioUTC
        // Periodo de quatro semanas comecando dois dias depois da grade do
        // bloco, como o preset do mes corrente com barra semanal.
        let grade = SampleInterval.weeks1.floor(
            calendar.date(from: DateComponents(year: 2026, month: 9, day: 3))!, calendar: calendar)
        let inicioDoPeriodo = grade.addingTimeInterval(2 * 86400)
        let range = inicioDoPeriodo...inicioDoPeriodo.addingTimeInterval(28 * 86400)
        let itens = (0..<4).map { indice -> (date: Date, tokens: Int) in
            (date: grade.addingTimeInterval(Double(indice) * 7 * 86400), tokens: 1000 + indice)
        }
        let picos = Aggregation.drawnPeaks(
            itens, date: { $0.date }, tokens: { $0.tokens }, interval: .weeks1,
            calendar: calendar, combine: +)
        #expect(picos.count == 4)
        // O primeiro pico e o centro do trecho visivel (dois dias de 7 ja
        // passaram), nao o inicio do bloco.
        #expect(picos[0].date > inicioDoPeriodo)
        // O ultimo pico cai no ULTIMO quarto do periodo: era o que a regra da
        // legenda precisava saber para nao mandar a legenda para cima dele.
        let quarto = range.upperBound.timeIntervalSince(range.lowerBound) / 4
        let inicioDoUltimoQuarto = range.upperBound.addingTimeInterval(-quarto)
        #expect(picos[3].tokens == 1003)
        #expect(picos[3].date >= inicioDoUltimoQuarto)
        // E o inicio do bloco, cru, ficava FORA desse quarto (era o defeito).
        #expect(itens[3].date < inicioDoUltimoQuarto)
    }

    @Test func picoSomaOsItensDoMesmoBloco() {
        let calendar = calendarioUTC
        let inicio = calendar.date(from: DateComponents(year: 2026, month: 9, day: 1))!
        let range = inicio...calendar.date(byAdding: .day, value: 28, to: inicio)!
        let grade = SampleInterval.weeks1.floor(inicio, calendar: calendar)
        let itens = [
            (date: grade, tokens: 10),
            (date: grade, tokens: 5),
            (date: grade.addingTimeInterval(7 * 86400), tokens: 3),
        ]
        let picos = Aggregation.drawnPeaks(
            itens, date: { $0.date }, tokens: { $0.tokens }, interval: .weeks1,
            calendar: calendar, combine: +)
        #expect(picos.count == 2)
        #expect(picos.map(\.tokens) == [15, 3])
    }

    /// Teto do eixo: 10% de respiro e, com a legenda dentro do plot, a folga da
    /// altura dela. A barra mais alta fica em ~85% da altura nas duas escalas.
    @Test func tetoDoEixoReservaFolgaParaALegenda() {
        let folga = 24.0 / 320.0
        // Sem legenda flutuante o teto e o de sempre, nas duas escalas.
        #expect(abs(Aggregation.chartTop(100, log: false) - 110) < 0.0001)
        #expect(abs(Aggregation.chartTop(100, log: true) - 110) < 0.0001)
        // Com a legenda dentro do plot a maior barra nao passa de ~85% da altura.
        let linear = Aggregation.chartTop(100, log: false, legendGuard: folga)
        let logaritmico = Aggregation.chartTop(100, log: true, legendGuard: folga)
        #expect(linear > 110)
        #expect(logaritmico > 110)
        #expect(100.0 / linear < 0.86)
        #expect(log(100) / log(logaritmico) < 0.86)
        // Folga minima nao derruba o respiro padrao do topo.
        #expect(abs(Aggregation.chartTop(100, log: false, legendGuard: 0.001) - 110) < 0.0001)
    }
}
