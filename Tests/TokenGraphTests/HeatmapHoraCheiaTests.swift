import Foundation
import Testing
@testable import TokenGraphCore

extension AggregationTests {
    /// Regras do usuario (21/10): colunas sempre na hora cheia, o bloco atual (parcial) conta como coluna
    /// e nada de diagonal. Semana movel a partir de 14:55: coluna = dia (00h a 24h), um por dia tocado; o
    /// primeiro e o ultimo sao parciais, com as faixas fora do periodo vazias. 30 dias: o hoje e a ultima
    /// coluna, nao a de ontem. Nenhum evento sai da grade.
    @Test func colunasDoMapaNaHoraCheiaComOBlocoAtualParcial() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/Sao_Paulo"))
        let partes = DateComponents(year: 2026, month: 10, day: 21, hour: 14, minute: 55)
        let agora = try #require(calendar.date(from: partes))
        let semana = try #require(calendar.date(byAdding: .day, value: -7, to: agora))...agora
        let cedo = semana.lowerBound.addingTimeInterval(180)  // 14/10 14:58, primeiro dia parcial
        let grade = Aggregation.heatmapCells(
            events: [
                TokenEvent(date: cedo, tool: .codex, input: 5, output: 0, total: 5),
                TokenEvent(date: agora.addingTimeInterval(-60), tool: .codex, input: 7, output: 0, total: 7)
            ],
            range: semana, tools: [.codex], calendar: calendar, maxColumns: 52)
        #expect(grade.columns == 8)  // 14/10 a 21/10
        let inicios = Dictionary(grouping: grade.cells, by: \.weekIndex).compactMapValues { $0.first?.date }
        for (_, inicio) in inicios {
            #expect(inicio == calendar.startOfDay(for: inicio))
        }
        #expect(inicios[7] == calendar.startOfDay(for: agora))
        #expect(grade.cells.first { $0.tokens == 7 }?.weekIndex == 7)
        #expect(grade.cells.first { $0.tokens == 5 }?.weekIndex == 0)
        #expect(grade.cells.reduce(0) { $0 + max(0, $1.tokens) } == 12)
        // 14/10 antes de 14:55 e 21/10 depois de 14:55: vazias (fora do periodo), nao zeradas.
        #expect(grade.cells.first { $0.weekIndex == 0 && $0.rowIndex == 0 }?.tokens == -1)
        #expect(grade.cells.first { $0.weekIndex == 7 && $0.rowIndex == 5 }?.tokens == -1)

        let mes = try #require(calendar.date(byAdding: .day, value: -30, to: agora))...agora
        let hojeCedo = try #require(calendar.date(bySettingHour: 0, minute: 30, second: 0, of: agora))
        let ontem = try #require(calendar.date(byAdding: .hour, value: -2, to: hojeCedo))
        let grade30 = Aggregation.heatmapCells(
            events: [
                TokenEvent(date: hojeCedo, tool: .codex, input: 3, output: 0, total: 3),
                TokenEvent(date: ontem, tool: .codex, input: 2, output: 0, total: 2)
            ],
            range: mes, tools: [.codex], calendar: calendar, maxColumns: 52)
        let colunaHoje = try #require(grade30.cells.first { $0.tokens == 3 }?.weekIndex)
        let colunaOntem = try #require(grade30.cells.first { $0.tokens == 2 }?.weekIndex)
        #expect(colunaHoje == grade30.columns - 1)
        #expect(colunaOntem == colunaHoje - 1)

        // Ultimas 24 h (uma linha, coluna de 1 h): horas cheias, a atual parcial e a do inicio tambem.
        let dia = try #require(calendar.date(byAdding: .hour, value: -24, to: agora))...agora
        let grade24 = Aggregation.heatmapCells(
            events: [
                TokenEvent(date: dia.lowerBound.addingTimeInterval(180), tool: .codex, input: 1, output: 0, total: 1)
            ],
            range: dia, tools: [.codex], calendar: calendar, maxColumns: 52)
        #expect(grade24.rows == 1)
        #expect(grade24.columns == 25)  // 20/10 14h (parcial) a 21/10 14h (parcial)
        #expect(grade24.cells.allSatisfy { calendar.component(.minute, from: $0.date) == 0 })
        #expect(grade24.cells.first { $0.tokens == 1 }?.weekIndex == 0)
    }
}
