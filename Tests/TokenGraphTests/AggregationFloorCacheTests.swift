import Foundation
import Testing
@testable import TokenGraphCore

/// Piso de semana com cache por dia civil: mesmo resultado do calendario
/// completo (inclusive na troca de horario de verao) e rapido com muitos eventos.
struct AggregationFloorCacheTests {
    @Test(arguments: [SampleInterval.weeks1, .weeks2, .weeks4])
    func pisoDeSemanaComCacheIgualAoCalendario(intervalo: SampleInterval) throws {
        var calendario = Calendar(identifier: .gregorian)
        calendario.timeZone = try #require(TimeZone(identifier: "America/New_York"))
        var cache: [Double: Date] = [:]
        // 70 dias de hora em hora, passando pela troca de horario de 01/11/2026.
        let inicio = try #require(calendario.date(from: DateComponents(year: 2026, month: 9, day: 20)))
        for hora in 0..<(70 * 24) {
            let data = inicio.addingTimeInterval(Double(hora) * 3_600 + 1_234)
            let esperado = intervalo.floor(data, calendar: calendario)
            let comCache = Aggregation.blockFloor(for: data, interval: intervalo, calendar: calendario, cache: &cache)
            #expect(comCache == esperado)
        }
    }

    @Test func bucketsSemanaisDe265MilEventosSaoRapidos() {
        let fim = Date(timeIntervalSince1970: 1_792_600_000)
        let inicio = fim.addingTimeInterval(-183 * 86_400)
        let eventos = (0..<265_000).map { indice in
            TokenEvent(
                date: inicio.addingTimeInterval(Double(indice) * 59.7), tool: .codex, model: "modelo",
                input: 8, output: 2, cache: 0, total: 10)
        }
        let relogio = ContinuousClock()
        let tempo = relogio.measure {
            _ = Aggregation.buckets(events: eventos, range: inicio...fim, tools: [.codex], interval: .weeks1)
        }
        // Medido: 0,08 s com o cache por dia e 0,38 s sem ele.
        #expect(tempo < .milliseconds(250))
    }
}
