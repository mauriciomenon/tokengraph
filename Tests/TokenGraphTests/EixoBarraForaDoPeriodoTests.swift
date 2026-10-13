import Foundation
import Testing

@testable import TokenGraphCore

/// O eixo das barras rotula so blocos da faixa desenhada. Com a folga das pontas (que so serve para a escala) o
/// eixo enxergava o bloco do dia anterior e o do dia seguinte: "Hoje" com barra de 6 h mostrava "18:00" e "13/10".
struct EixoBarraForaDoPeriodoTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Sao_Paulo") ?? .current
        return calendar
    }

    @Test func hojeComBarraDeSeisHorasRotulaSoOsQuatroBlocosDoDia() throws {
        let calendar = calendar
        let inicio = try #require(calendar.date(from: DateComponents(year: 2026, month: 10, day: 12)))
        let fim = try #require(
            calendar.date(from: DateComponents(year: 2026, month: 10, day: 12, hour: 23, minute: 44)))
        let blocos = (0..<4).compactMap { calendar.date(byAdding: .hour, value: $0 * 6, to: inicio) }
        let desenhada = Aggregation.drawnRange(buckets: blocos, interval: .hours6, range: inicio...fim)
        let comFolga = Aggregation.xDomainWithPadding(desenhada, points: 8, plotWidth: 1_500)

        let ticks = Aggregation.barAxisTicks(for: desenhada, interval: .hours6, calendar: calendar)
        let rotulos = ticks.map {
            Aggregation.barAxisLabel($0, interval: .hours6, calendar: calendar, range: desenhada)
        }
        #expect(rotulos == ["12/10", "06:00", "12:00", "18:00"])
        #expect(ticks.allSatisfy { desenhada.contains($0) })

        // Documenta o defeito: com a folga o eixo ganha blocos de fora do dia.
        let defeituoso = Aggregation.barAxisTicks(for: comFolga, interval: .hours6, calendar: calendar)
        #expect(defeituoso.count > ticks.count)
    }
}
