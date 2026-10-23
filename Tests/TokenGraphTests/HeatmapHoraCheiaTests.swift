import Foundation
import Testing
@testable import TokenGraphCore

extension AggregationTests {
    /// Regra do usuario (21/10): colunas sempre na hora cheia e o bloco atual, parcial, conta como uma
    /// coluna. Semana movel a partir de 14:55: 42 colunas de 4 h em 00/04/08/12/16/20; o trecho antes da
    /// primeira hora cheia entra na primeira coluna. 30 dias: o hoje e a ultima coluna, nao a de ontem.
    @Test func colunasDoMapaNaHoraCheiaComOBlocoAtualParcial() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/Sao_Paulo"))
        let partes = DateComponents(year: 2026, month: 10, day: 21, hour: 14, minute: 55)
        let agora = try #require(calendar.date(from: partes))
        let semana = try #require(calendar.date(byAdding: .day, value: -7, to: agora))...agora
        let cedo = semana.lowerBound.addingTimeInterval(180)  // 14:58, antes da primeira hora cheia (16:00)
        let grade = Aggregation.heatmapCells(
            events: [
                TokenEvent(date: cedo, tool: .codex, input: 5, output: 0, total: 5),
                TokenEvent(date: agora.addingTimeInterval(-60), tool: .codex, input: 7, output: 0, total: 7)
            ],
            range: semana, tools: [.codex], calendar: calendar, maxColumns: 52)
        #expect(grade.columns == 42)
        let inicios = Dictionary(grouping: grade.cells, by: \.weekIndex).compactMapValues { $0.first?.date }
        for (_, inicio) in inicios {
            #expect(calendar.component(.minute, from: inicio) == 0)
            #expect(calendar.component(.hour, from: inicio) % 4 == 0)
        }
        let ultima = try #require(inicios[41])
        #expect(ultima <= agora && agora < ultima.addingTimeInterval(4 * 3600))
        #expect(grade.cells.first { $0.tokens == 7 }?.weekIndex == 41)
        let primeira = try #require(grade.cells.first { $0.tokens == 5 })
        #expect(primeira.weekIndex == 0)
        #expect(primeira.spanStart == semana.lowerBound)
        #expect(grade.cells.reduce(0) { $0 + max(0, $1.tokens) } == 12)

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
    }

    /// Mouse over da grade de horas: o periodo real da coluna, sem arredondar para 6 h (a coluna das
    /// 04h aparecia como 00:00). Fim na meia-noite seguinte sai como 24:00.
    @Test func rotuloDoMouseOverMostraOPeriodoRealDaColuna() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/Sao_Paulo"))
        let quatro = try #require(calendar.date(from: DateComponents(year: 2026, month: 10, day: 16, hour: 4)))
        let oito = try #require(calendar.date(from: DateComponents(year: 2026, month: 10, day: 16, hour: 8)))
        let vinte = try #require(calendar.date(from: DateComponents(year: 2026, month: 10, day: 16, hour: 20)))
        let meiaNoite = try #require(calendar.date(from: DateComponents(year: 2026, month: 10, day: 17)))
        #expect(Aggregation.heatmapSpanLabel(start: quatro, end: oito, calendar: calendar) == "16/10 04:00 → 08:00")
        #expect(Aggregation.heatmapSpanLabel(start: vinte, end: meiaNoite, calendar: calendar) == "16/10 20:00 → 24:00")
    }
}
