import Foundation
import Testing
@testable import TokenGraphCore

/// Pedido do usuario (21/10): a barra do bloco parcial fica como esta; so ganha `*` no eixo, a nota
/// "* semana parcial" ao lado da legenda e a mesma nota no mouse over.
struct BlocoParcialTests {
    private var calendario: Calendar {
        var calendario = Calendar(identifier: .gregorian)
        calendario.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendario
    }

    private func dia(_ mes: Int, _ dia: Int, _ hora: Int = 0) -> Date {
        calendario.date(from: DateComponents(year: 2026, month: mes, day: dia, hour: hora))!
    }

    @Test func semanaQueComecaAntesDoPeriodoEASemanaAtualSaoParciais() {
        // Quinta 24/09 ate quarta 21/10 15h: a semana de 21/09 e a de 19/10 nao cabem inteiras.
        let periodo = dia(9, 24)...dia(10, 21, 15)
        #expect(Aggregation.isPartialBlock(dia(9, 25), interval: .weeks1, period: periodo, calendar: calendario))
        #expect(!Aggregation.isPartialBlock(dia(10, 1), interval: .weeks1, period: periodo, calendar: calendario))
        #expect(Aggregation.isPartialBlock(dia(10, 20), interval: .weeks1, period: periodo, calendar: calendario))
        #expect(Aggregation.hasPartialBlock(interval: .weeks1, period: periodo, calendar: calendario))
        #expect(Aggregation.barAxisLabel(dia(9, 25), interval: .weeks1, calendar: calendario, period: periodo)
            == "21/09*")
        #expect(Aggregation.barAxisLabel(dia(10, 1), interval: .weeks1, calendar: calendario, period: periodo)
            == "28/09")
        // O mouse over recebe a data do bloco; a do primeiro e presa ao inicio do periodo (24/09).
        #expect(Aggregation.barHoverLabel(dia(9, 24), period: periodo, interval: .weeks1, calendar: calendario)
            == "24/09 * semana parcial")
        #expect(Aggregation.barHoverLabel(dia(9, 28), period: periodo, interval: .weeks1, calendar: calendario)
            == "28/09")
    }

    @Test func periodoQueFechaNosBlocosNaoTemNota() {
        // Segunda 21/09 00h ate segunda 19/10 00h: quatro semanas inteiras.
        let periodo = dia(9, 21)...dia(10, 19)
        #expect(!Aggregation.hasPartialBlock(interval: .weeks1, period: periodo, calendar: calendario))
        #expect(Aggregation.barAxisLabel(dia(10, 12), interval: .weeks1, calendar: calendario, period: periodo)
            == "12/10")
    }

    @Test func notaDizONomeDoBloco() {
        #expect(Aggregation.partialNote(.weeks1) == "* semana parcial")
        #expect(Aggregation.partialNote(.days1) == "* dia parcial")
        #expect(Aggregation.partialNote(.months3) == "* trimestre parcial")
        #expect(Aggregation.partialNote(.hours4) == "* bloco parcial")
    }
}
