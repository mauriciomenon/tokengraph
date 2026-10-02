import Foundation
import Testing
@testable import TokenGraphCore

/// Horario de verao que vira a MEIA-NOITE (Santiago, Havana, Cairo, Beirute,
/// Acores; o Brasil ja usou essa regra): o dia da virada nao tem 00:00, entao
/// somar um dia a partir da meia-noite devolve 01:00 e, alimentando o proximo
/// passo, todos os dias seguintes deixavam de casar com a chave do dia. Estes
/// testes fixam a classe: grade do heatmap, piso semanal, proximo bloco e
/// sequencia de dias.
struct FusoHorarioTests {
    private func calendarioSantiago() -> Calendar {
        var calendario = Calendar(identifier: .gregorian)
        calendario.timeZone = TimeZone(identifier: "America/Santiago") ?? .gmt
        return calendario
    }

    private func data(_ calendario: Calendar, _ mes: Int, _ dia: Int, hora: Int = 0) -> Date {
        calendario.date(from: DateComponents(year: 2026, month: mes, day: dia, hour: hora))!
    }

    /// A virada de Santiago em 2026 e 06/09 as 00:00 (hora que nao existe).
    @Test func gradeDiariaNaoPerdeDiaDepoisDaViradaDeMeiaNoite() {
        let calendario = calendarioSantiago()
        let inicio = data(calendario, 8, 1)
        let fim = data(calendario, 12, 1)
        var eventos: [TokenEvent] = []
        var dia = inicio
        while dia <= fim {
            eventos.append(TokenEvent(date: dia, tool: .claude, model: "m", input: 10, output: 0, total: 10))
            let seguinte = calendario.date(byAdding: .day, value: 1, to: dia)!
            dia = calendario.startOfDay(for: seguinte)
        }
        let resultado = Aggregation.heatmapCells(
            events: eventos, range: inicio...fim, tools: [.claude], calendar: calendario)
        let soma = resultado.cells.filter { $0.tokens > 0 }.reduce(0) { $0 + $1.tokens }
        let total = eventos.count * 10
        #expect(soma == total, "grade diaria perdeu \(total - soma) tokens depois da virada")

        // E a ancora da semana continua sendo meia-noite.
        let domingo = data(calendario, 9, 6)
        #expect(calendario.mondayStart(of: domingo) == data(calendario, 8, 31, hora: 0))
    }

    @Test func blocoSemanalNaoDivideUmaSemanaEmDuas() {
        let calendario = calendarioSantiago()
        let inicio = data(calendario, 8, 31)
        let fim = data(calendario, 9, 8)
        let eventos = (0..<8).map { indice in
            TokenEvent(
                date: calendario.startOfDay(for: calendario.date(byAdding: .day, value: indice, to: inicio)!),
                tool: .claude, model: "m", input: 10, output: 0, total: 10)
        }
        let porSemana = Aggregation.buckets(
            events: eventos, range: inicio...fim, tools: [.claude], calendar: calendario, interval: .weeks1)
        #expect(porSemana.count == 2, "uma semana virou \(porSemana.count) blocos")
        #expect(porSemana.map(\.tokens) == [70, 10])
    }

    @Test func proximoBlocoDiarioVoltaParaAMeiaNoite() {
        let calendario = calendarioSantiago()
        let virada = data(calendario, 9, 6)
        let seguinte = SampleInterval.days1.next(after: virada, calendar: calendario)
        #expect(seguinte == data(calendario, 9, 7))
        #expect(calendario.component(.hour, from: seguinte!) == 0)
    }

    @Test func sequenciaDeDiasAtravessaAVirada() {
        let calendario = calendarioSantiago()
        let dias = (0..<7).map { indice in
            calendario.startOfDay(for: calendario.date(byAdding: .day, value: indice, to: data(calendario, 9, 4))!)
        }
        let eventos = dias.map { dia in
            TokenEvent(date: dia, tool: .claude, model: "m", input: 5, output: 0, total: 5)
        }
        let fim = calendario.date(byAdding: .day, value: 1, to: dias[6])!
        let insights = Aggregation.insights(
            events: eventos, range: dias[0]...fim, tools: [.claude],
            now: dias[6], calendar: calendario)
        #expect(insights.longestStreak == 7, "sequencia quebrada na virada de horario de verao")
        #expect(insights.currentStreak == 7)
    }
}
