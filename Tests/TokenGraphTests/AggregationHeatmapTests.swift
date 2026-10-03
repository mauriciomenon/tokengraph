import Foundation
import Testing
@testable import TokenGraphCore

extension AggregationTests {
    @Test(arguments: ["UTC", "America/New_York"])
    func dailyHeatmapPreservesPartialFirstDay(timeZone: String) throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: timeZone))
        let start = try #require(calendar.date(from: DateComponents(year: 2026, month: 1, day: 2, hour: 10)))
        let nextDay = try #require(calendar.date(byAdding: .day, value: 1, to: start))
        let end = try #require(calendar.date(byAdding: .day, value: 100, to: start))
        let events = [
            TokenEvent(date: start.addingTimeInterval(60), tool: .codex, input: 10, output: 0, total: 10),
            TokenEvent(date: nextDay, tool: .codex, input: 20, output: 0, total: 20),
            TokenEvent(date: start.addingTimeInterval(-60), tool: .codex, input: 100, output: 0, total: 100),
            TokenEvent(date: end.addingTimeInterval(60), tool: .codex, input: 200, output: 0, total: 200),
            TokenEvent(date: start, tool: .claude, input: 400, output: 0, total: 400)
        ]
        let range = start...end
        let grid = Aggregation.heatmapCells(events: events, range: range, tools: [.codex], calendar: calendar)
        let total = Aggregation.totals(events: events, range: range, tools: [.codex]).total
        let firstDate = calendar.startOfDay(for: start)
        let nextDate = calendar.startOfDay(for: nextDay)
        #expect(grid.rows == 7)
        #expect(grid.cells.first { $0.date == firstDate }?.tokens == 10)
        #expect(grid.cells.first { $0.date == nextDate }?.tokens == 20)
        #expect(grid.max == 20)
        #expect(total == 30)
        #expect(grid.cells.reduce(0) { $0 + max(0, $1.tokens) } == total)
        let buckets = Aggregation.buckets(events: events, range: range, tools: [.codex], calendar: calendar)
        #expect(buckets.first?.date == start)
    }
}

extension AggregationTests {
    /// Periodo longo usa grade de DIAS (7 linhas). O bloco precisa ser de um
    /// dia: com `automatic` (que vira semana acima de 120 dias) o heatmap
    /// colapsava tudo numa linha so.
    @Test func heatmapDePeriodoLongoMantemGradeDiaria() throws {
        let calendar = calendarioUTC
        let inicio = try #require(calendar.date(from: DateComponents(year: 2026, month: 1, day: 5)))
        let range = inicio...inicio.addingTimeInterval(200 * 86400)
        // Um evento em cada um de 20 dias espalhados pelo periodo.
        var events: [TokenEvent] = []
        for dia in stride(from: 0, to: 200, by: 10) {
            events.append(TokenEvent(
                date: inicio.addingTimeInterval(Double(dia) * 86400 + 3600),
                tool: .codex, input: 10, output: 2, total: 12))
        }
        let grade = Aggregation.heatmapCells(
            events: events, range: range, tools: [.codex], calendar: calendar)
        let comUso = grade.cells.filter { $0.tokens > 0 }
        #expect(comUso.count == 20)
        // Cada dia com uso cai numa celula unica e em LINHAS diferentes (nao
        // colapsadas no mesmo dia do inicio da semana).
        #expect(Set(comUso.map(\.date)).count == 20)
        #expect(Set(comUso.map(\.rowIndex)).count > 1)
        // O pico e do dia, nao da semana: 12 tokens por evento.
        #expect(grade.max == 12)
    }

    @Test func heatmapCellsStretchHorizontallyUpToALimit() {
        let wide = HeatmapLayout.cell(availableWidth: 1800, availableHeight: 320, columns: 53, rows: 7)
        // Retangulo: mais larga que alta, com a altura de sempre.
        #expect(wide.width > wide.height)
        #expect(wide.width <= HeatmapLayout.maxCellWidth)
        #expect(wide.height == HeatmapLayout.maxCell)
        #expect(wide.width <= 1800 / 53)
        // Painel apertado: volta a ser quadrada, encolhendo como antes.
        let tight = HeatmapLayout.cell(availableWidth: 400, availableHeight: 800, columns: 53, rows: 7)
        #expect(tight.width == tight.height)
        #expect(tight.width < wide.width)
        #expect(tight.width >= HeatmapLayout.minCell)
    }

    @Test func heatmapCellHeightIsTheSameInEveryPeriod() {
        // A altura nao muda entre semana, mes e ano; so a largura estica.
        let week = HeatmapLayout.cell(availableWidth: 1400, availableHeight: 0, columns: 7, rows: 6)
        #expect(week.height == HeatmapLayout.maxCell)
        #expect(week.width > week.height) // esticada, nao quadrada
        #expect(week.width <= HeatmapLayout.maxCellWidth)
        let yearWide = HeatmapLayout.cell(availableWidth: 2000, availableHeight: 0, columns: 53, rows: 7)
        #expect(yearWide.height == HeatmapLayout.maxCell)
        #expect(yearWide.width >= HeatmapLayout.maxCell)
        #expect(yearWide.width <= HeatmapLayout.maxCellWidth)
        let yearTight = HeatmapLayout.cell(availableWidth: 1400, availableHeight: 0, columns: 53, rows: 7)
        #expect(yearTight.width < HeatmapLayout.maxCell)
        #expect(yearTight.width == yearTight.height)
    }

    @Test func brandHeatmapStepsFollowTheme() {
        let tools: Set<ToolID> = [.codex, .piCLI]
        let dracula = Palette.heatmapSteps(
            for: tools, mode: .brand, settings: AppSettings(theme: .dracula), scheme: .dark)
        let nord = Palette.heatmapSteps(for: tools, mode: .brand, settings: AppSettings(theme: .nord), scheme: .dark)
        let system = Palette.heatmapSteps(for: tools, mode: .brand, settings: AppSettings(), scheme: .dark)
        #expect(String(describing: dracula) != String(describing: nord))
        #expect(String(describing: dracula) != String(describing: system))
    }

    @Test func heatmapGroupsHoursInTwoHourRows() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let start = calendar.date(from: DateComponents(year: 2026, month: 8, day: 21, hour: 10))!
        let events = [
            TokenEvent(date: start, tool: .codex, input: 10, output: 0, total: 10),
            TokenEvent(date: start.addingTimeInterval(3600), tool: .codex, input: 5, output: 0, total: 5)
        ]
        // Intervalo de ~1 mês: grade clássica dia × 2h.
        let range = start.addingTimeInterval(-86400 * 20)...start.addingTimeInterval(86400 * 10)
        let grid = Aggregation.heatmapCells(events: events, range: range, tools: [.codex], calendar: calendar)
        #expect(grid.rows == 12)
        #expect(grid.rowLabels == (0..<12).map { String(format: "%02dh", $0 * 2) })
        let filled = grid.cells.filter { $0.tokens > 0 }
        #expect(filled.count == 1)
        #expect(filled.first?.tokens == 15)
        #expect(filled.first?.rowIndex == 5)
    }

    @Test func heatmapWeekUsesFourHourBandsAndDayColumns() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Sao_Paulo")!
        let end = calendar.date(from: DateComponents(year: 2026, month: 9, day: 6, hour: 19, minute: 7))!
        let start = calendar.date(byAdding: .day, value: -7, to: end)!
        #expect(Aggregation.heatmapContentDays(for: start...end) == 7)
        #expect(Aggregation.heatmapColumnHours(for: start...end) == 4)
        #expect(Aggregation.heatmapRowHours(for: start...end) == 4)
        let plan = Aggregation.heatmapPlan(for: start...end)
        #expect(plan.slotsPerDay == 6) // X: colunas de 4h
        #expect(plan.rowHours == 4) // Y: faixas 00h…20h
        let eventHour = calendar.date(from: DateComponents(year: 2026, month: 9, day: 1, hour: 10))!
        let events = [TokenEvent(date: eventHour, tool: .codex, input: 10, output: 0, total: 10)]
        let grid = Aggregation.heatmapCells(events: events, range: start...end, tools: [.codex], calendar: calendar)
        #expect(grid.columns == 42)
        #expect(grid.rows == 6) // NÃO uma linha
        #expect(grid.rowLabels == (0..<6).map { String(format: "%02dh", $0 * 4) })
        #expect(Aggregation.heatmapColumnCaption(columns: grid.columns, range: start...end) == "7 dias · 4h")
        let cell = HeatmapLayout.cell(availableWidth: 1400, availableHeight: 0, columns: grid.columns, rows: grid.rows)
        #expect(cell.height == HeatmapLayout.maxCell)
        let filled = grid.cells.filter { $0.tokens > 0 }
        #expect(filled.count == 1)
        #expect(filled.first?.rowIndex == 2) // 08h–12h
        #expect(filled.first?.weekIndex == 9)
    }

    @Test func heatmapWeekHeadingsUseDayMonthNotMonthName() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let start = calendar.date(from: DateComponents(year: 2026, month: 8, day: 30, hour: 19))!
        let end = calendar.date(from: DateComponents(year: 2026, month: 9, day: 6, hour: 19))!
        let grid = Aggregation.heatmapCells(events: [], range: start...end, tools: [.codex], calendar: calendar)
        #expect(grid.columns == 42)
        let marks = Aggregation.headingMarks(
            cells: grid.cells,
            columns: grid.columns,
            rows: grid.rows,
            calendar: calendar,
            maxLabels: 8
        )
        #expect(!marks.isEmpty)
        #expect(marks.allSatisfy { !$0.text.lowercased().hasPrefix("ago") })
        #expect(marks.contains { $0.text.contains("/") })
    }

    @Test func heatmapDayUsesHourColumns() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let start = calendar.date(from: DateComponents(year: 2026, month: 9, day: 1, hour: 0))!
        let end = calendar.date(from: DateComponents(year: 2026, month: 9, day: 1, hour: 23, minute: 59))!
        #expect(Aggregation.heatmapColumnHours(for: start...end) == 1)
        #expect(Aggregation.heatmapRowHours(for: start...end) == 24)
        let plan = Aggregation.heatmapPlan(for: start...end)
        #expect(plan.slotsPerDay == 24)
        #expect(plan.rowHours == 24)
        let grid = Aggregation.heatmapCells(events: [], range: start...end, tools: [.codex], calendar: calendar)
        #expect(grid.columns == 24) // dia NÃO é 1 coluna
        #expect(grid.rows == 1)
    }

    @Test func hourlyHeatmapFillsHourColumnsForPartialDay() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let start = calendar.date(from: DateComponents(year: 2026, month: 8, day: 21, hour: 10))!
        let events = [TokenEvent(date: start, tool: .codex, input: 10, output: 0, total: 10)]
        let range = start...start.addingTimeInterval(3600 * 5)
        let grid = Aggregation.heatmapCells(events: events, range: range, tools: [.codex], calendar: calendar)
        // Dia curto: 24 colunas de 1h (preenche largura), 1 linha.
        #expect(grid.rows == 1)
        #expect(grid.columns == 24)
        #expect(grid.cells.count == 24)
        #expect(grid.cells.filter { $0.tokens > 0 }.count == 1)
    }

    @Test func heatmapColumnCaptionUsesDaysWhenHourly() {
        let now = Date()
        #expect(
            Aggregation.heatmapColumnCaption(columns: 15, range: now.addingTimeInterval(-86400 * 15)...now)
                == "15 dias · 8h")
        // Coluna de dia: diz a coluna, nao a faixa de linha.
        #expect(
            Aggregation.heatmapColumnCaption(columns: 30, range: now.addingTimeInterval(-86400 * 30)...now)
                == "30 dias · coluna por dia"
        )
        #expect(
            Aggregation.heatmapColumnCaption(columns: 16, range: now.addingTimeInterval(-86400 * 183)...now)
                == "16 semanas")
    }

    @Test func heatmapDoesNotDoubleCountRepeatedDSTHour() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        let iso = ISO8601DateFormatter()
        let start = iso.date(from: "2026-11-01T04:00:00Z")!
        let end = iso.date(from: "2026-11-01T08:00:00Z")!
        let first = iso.date(from: "2026-11-01T05:30:00Z")!
        let second = iso.date(from: "2026-11-01T06:30:00Z")!
        let events = [
            TokenEvent(date: first, tool: .codex, input: 10, output: 0, total: 10),
            TokenEvent(date: second, tool: .codex, input: 20, output: 0, total: 20)
        ]
        let grid = Aggregation.heatmapCells(events: events, range: start...end, tools: [.codex], calendar: calendar)
        let buckets = Aggregation.buckets(events: events, range: start...end, tools: [.codex], calendar: calendar)
        #expect(buckets.reduce(0) { $0 + $1.tokens } == 30)
        #expect(Set(buckets.map(\.date)).count >= 1)
        let filled = grid.cells.filter { $0.tokens > 0 }
        #expect(filled.count == 1)
        #expect(filled.first?.tokens == 30)
        #expect(filled.first?.rowIndex == 0)
        #expect(grid.cells.reduce(0) { $0 + max($1.tokens, 0) } == 30)
        #expect(grid.max == 30)
    }

    @Test func heatmapKeepsOddHourAfterDSTSpringForward() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        let start = calendar.date(from: DateComponents(year: 2026, month: 3, day: 29, hour: 0))!
        let odd = calendar.date(from: DateComponents(year: 2026, month: 3, day: 29, hour: 3, minute: 30))!
        let events = [
            TokenEvent(date: odd, tool: .codex, input: 123, output: 0, total: 123)
        ]
        // +1 dia civil (não +86400s: no DST de primavera o dia tem 23h).
        let end = calendar.date(byAdding: .day, value: 1, to: start)!
        let range = start...end
        let grid = Aggregation.heatmapCells(events: events, range: range, tools: [.codex], calendar: calendar)
        #expect(grid.cells.reduce(0) { $0 + max($1.tokens, 0) } == 123)
    }

    @Test func heatmapHeadingMarksStaySparseForManyDayColumns() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let start = calendar.date(from: DateComponents(year: 2026, month: 8, day: 6))!
        let end = calendar.date(from: DateComponents(year: 2026, month: 9, day: 6, hour: 23))!
        var cells: [HeatmapCell] = []
        for column in 0..<32 {
            let day = calendar.date(byAdding: .day, value: column, to: start)!
            cells.append(HeatmapCell(date: day, tokens: column == 0 ? 1 : 0, weekIndex: column, rowIndex: 0))
        }
        let marks = Aggregation.headingMarks(cells: cells, columns: 32, rows: 12, calendar: calendar, maxLabels: 8)
        #expect(marks.count <= 9)
        #expect(marks.first?.column == 0)
        #expect(marks.count >= 2)
        // Colunas consecutivas não podem todas receber rótulo.
        let gaps = zip(marks, marks.dropFirst()).map { $1.column - $0.column }
        #expect(gaps.allSatisfy { $0 >= 2 })
        _ = end
    }
}

extension AggregationTests {
    @Test func heatmapPreservesEntireRollingRange() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let start = calendar.date(from: DateComponents(year: 2026, month: 8, day: 30, hour: 12, minute: 15))!
        for days in [1, 7, 30] {
            let end = calendar.date(byAdding: .day, value: days, to: start)!
            let events = [start, start.addingTimeInterval(3600), end].map {
                TokenEvent(date: $0, tool: .codex, model: "boundary", input: 100, output: 0, total: 100)
            }
            let grid = Aggregation.heatmapCells(events: events, range: start...end, tools: [.codex], calendar: calendar)
            #expect(grid.cells.reduce(0) { $0 + max(0, $1.tokens) } == 300)
            #expect(grid.cells.allSatisfy { $0.weekIndex < grid.columns && $0.rowIndex < grid.rows })
            let insights = Aggregation.insights(
                events: events, range: start...end, tools: [.codex], now: end, calendar: calendar)
            #expect(insights.recentModels.first?.tokens == 300)
        }
    }

    @Test func heatmapRecentRedundantQuandoJanelaCobreOPeriodo() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let start = calendar.date(from: DateComponents(year: 2026, month: 8, day: 30, hour: 12, minute: 15))!

        // Semana: janela recente (7 dias) igual ao periodo inteiro; listas iguais.
        let weekEnd = calendar.date(byAdding: .day, value: 7, to: start)!
        let weekEvents = [
            TokenEvent(date: start, tool: .codex, model: "alpha", input: 100, output: 0, total: 100),
            TokenEvent(date: weekEnd, tool: .codex, model: "beta", input: 50, output: 0, total: 50),
        ]
        let weekInsights = Aggregation.insights(
            events: weekEvents, range: start...weekEnd, tools: [.codex], now: weekEnd, calendar: calendar)
        #expect(weekInsights.recentIsRedundant)

        // Periodo longo: janela de 30 dias menor que o periodo; listas divergem.
        let longEnd = calendar.date(byAdding: .day, value: 60, to: start)!
        let longEvents = [
            TokenEvent(date: start, tool: .codex, model: "antigo", input: 1000, output: 0, total: 1000),
            TokenEvent(
                date: calendar.date(byAdding: .day, value: 59, to: start)!,
                tool: .codex, model: "novo", input: 100, output: 0, total: 100),
        ]
        let longInsights = Aggregation.insights(
            events: longEvents, range: start...longEnd, tools: [.codex], now: longEnd, calendar: calendar)
        #expect(!longInsights.recentIsRedundant)
        #expect(longInsights.topModels.first?.name == "antigo")
        #expect(longInsights.recentModels.first?.name == "novo")
    }

    @Test func heatmapCivilColumnDatesStayAlignedAcrossDST() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        let start = calendar.date(from: DateComponents(year: 2026, month: 11, day: 1))!
        let end = calendar.date(byAdding: .day, value: 1, to: start)!
        let event = calendar.date(from: DateComponents(year: 2026, month: 11, day: 1, hour: 3, minute: 30))!
        let grid = Aggregation.heatmapCells(
            events: [TokenEvent(date: event, tool: .codex, input: 10, output: 0, total: 10)], range: start...end,
            tools: [.codex], calendar: calendar)
        let filled = grid.cells.first { $0.tokens > 0 }
        #expect(filled?.weekIndex == 3)
        #expect(filled.map { calendar.component(.hour, from: $0.date) } == 3)
    }

    @Test func heatmapMarksHoursOutsidePartialDay() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let start = calendar.date(from: DateComponents(year: 2026, month: 9, day: 1, hour: 10))!
        let grid = Aggregation.heatmapCells(
            events: [], range: start...start.addingTimeInterval(5 * 3600), tools: [.codex], calendar: calendar)
        #expect(grid.cells.prefix(10).allSatisfy { $0.tokens == -1 })
        #expect(grid.cells[10].tokens == 0)
        #expect(grid.cells[15].tokens == 0)
        #expect(grid.cells.suffix(8).allSatisfy { $0.tokens == -1 })
    }

    @Test func partialMultiDayRangeKeepsFinalColumnAndMultipleRows() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let start = Date(timeIntervalSince1970: 1_780_000_000)
        let end = start.addingTimeInterval(33 * 3600)
        let event = TokenEvent(date: end.addingTimeInterval(-60), tool: .codex, input: 5, output: 0, total: 5)
        let grid = Aggregation.heatmapCells(events: [event], range: start...end, tools: [.codex], calendar: calendar)
        #expect(grid.rows == 6)
        #expect(grid.columns == 33)
        #expect(grid.cells.first { $0.tokens > 0 }?.weekIndex == 32)
        #expect(grid.cells.reduce(0) { $0 + max(0, $1.tokens) } == 5)
    }

    @Test func partialFirstDayHeadingDoesNotCollideWithNextDay() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let start = calendar.date(from: DateComponents(year: 2026, month: 9, day: 1, hour: 22))!
        let grid = Aggregation.heatmapCells(
            events: [], range: start...start.addingTimeInterval(7 * 86400), tools: [.codex], calendar: calendar)
        let marks = Aggregation.headingMarks(
            cells: grid.cells, columns: grid.columns, rows: grid.rows, calendar: calendar,
            maxLabels: Int(Double(grid.columns) * 27 / 40))
        #expect(marks.count > 1)
        #expect(zip(marks, marks.dropFirst()).allSatisfy { $1.column - $0.column >= 2 })
    }
    @Test func longHeatmapHeadingsKeepDayMonth() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(secondsFromGMT: 0))
        let start = try #require(calendar.date(from: DateComponents(year: 2026, month: 6, day: 1)))
        let grid = Aggregation.heatmapCells(
            events: [], range: start...start.addingTimeInterval(120 * 86400), tools: [.codex], calendar: calendar)
        #expect(grid.rows == 7)
        let marks = Aggregation.headingMarks(
            cells: grid.cells, columns: grid.columns, rows: grid.rows, calendar: calendar)
        #expect(!marks.isEmpty)
        #expect(marks.allSatisfy { $0.text.count == 5 && $0.text.contains("/") })
    }

}

/// O mouse over da celula tem de falar do bloco DA CELULA: os numeros do cartao
/// (modelos e ferramentas) somam exatamente os tokens daquela celula, e a janela
/// guardada (span) contem os eventos contados. Refazer a janela por fora da grade
/// (dia + faixa) mostrava os modelos da hora ao lado.
struct HeatmapHoverTests {
    private var calendario: Calendar {
        var calendario = Calendar(identifier: .gregorian)
        calendario.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendario
    }

    private func data(_ mes: Int, _ dia: Int, hora: Int) -> Date {
        calendario.date(from: DateComponents(year: 2026, month: mes, day: dia, hour: hora))!
    }

    private func evento(_ data: Date, modelo: String, tokens: Int, tool: ToolID = .claude) -> TokenEvent {
        TokenEvent(date: data, tool: tool, model: modelo, input: tokens, output: 0, total: tokens)
    }

    @Test func hoverSomaOsTokensDaPropriaCelula() {
        let eventos = [
            evento(data(3, 4, hora: 1), modelo: "alfa", tokens: 10),
            evento(data(3, 4, hora: 13), modelo: "beta", tokens: 20),
            evento(data(3, 5, hora: 7), modelo: "gama", tokens: 30, tool: .codex),
        ]
        let resultado = Aggregation.heatmapCells(
            events: eventos, range: data(3, 4, hora: 0)...data(3, 9, hora: 0),
            tools: [.claude, .codex], calendar: calendario, maxColumns: 52)

        for celula in resultado.cells where celula.tokens > 0 {
            let modelos = celula.hover.models.reduce(0) { $0 + $1.tokens }
            let tools = celula.hover.tools.reduce(0) { $0 + $1.tokens }
            #expect(modelos == celula.tokens, "modelos do cartao nao fecham com a celula")
            #expect(tools == celula.tokens, "ferramentas do cartao nao fecham com a celula")
            #expect(!celula.hover.isEmpty)
        }
        // Todo evento caiu numa celula cujo span o contem.
        for evento in eventos {
            let contem = resultado.cells.filter { celula in
                guard let inicio = celula.spanStart, let fim = celula.spanEnd else { return false }
                return evento.date >= inicio && evento.date < fim && celula.tokens > 0
            }
            #expect(!contem.isEmpty, "nenhuma celula com uso cobre a data do evento")
            #expect(contem.allSatisfy { celula in celula.hover.models.contains { $0.name == evento.model } })
        }
    }

    @Test func hoverDoDiaNaoMisturaDiasVizinhos() {
        let quarto = evento(data(3, 4, hora: 9), modelo: "alfa", tokens: 10)
        let quinto = evento(data(3, 5, hora: 9), modelo: "beta", tokens: 20)
        let resultado = Aggregation.heatmapCells(
            events: [quarto, quinto], range: data(3, 4, hora: 0)...data(7, 15, hora: 0),
            tools: [.claude], calendar: calendario)

        let celulaQuarto = resultado.cells.first { calendario.isDate($0.date, inSameDayAs: quarto.date) }
        let celulaQuinto = resultado.cells.first { calendario.isDate($0.date, inSameDayAs: quinto.date) }
        #expect(celulaQuarto?.hover.models.map(\.name) == ["alfa"])
        #expect(celulaQuinto?.hover.models.map(\.name) == ["beta"])
        #expect(celulaQuarto?.hover.tools.first?.name == ToolID.claude.rawValue)
    }

    @Test func hoverForaDoPeriodoVemVazio() {
        let resultado = Aggregation.heatmapCells(
            events: [evento(data(3, 4, hora: 9), modelo: "alfa", tokens: 10)],
            range: data(3, 4, hora: 0)...data(7, 15, hora: 0),
            tools: [.claude], calendar: calendario)
        for celula in resultado.cells where celula.tokens < 0 {
            #expect(celula.hover.isEmpty, "celula fora do periodo carregou conteudo de cartao")
        }
    }

    @Test func hoverRespeitaOTetoGuardadoEOrdemDeUso() {
        let eventos = (0..<10).map { indice in
            evento(data(3, 4, hora: 9), modelo: "modelo\(indice)", tokens: 10 * (indice + 1))
        }
        let resultado = Aggregation.heatmapCells(
            events: eventos, range: data(3, 4, hora: 0)...data(7, 15, hora: 0),
            tools: [.claude], calendar: calendario, maxColumns: 52)
        let celula = resultado.cells.first { calendario.isDate($0.date, inSameDayAs: data(3, 4, hora: 0)) }
        #expect(celula?.hover.models.count == HeatmapHover.maximumEntries)
        #expect(celula?.hover.models.first?.name == "modelo9")
        #expect(celula?.hover.models.map(\.tokens) == [100, 90, 80, 70, 60, 50, 40, 30])
    }
}

/// Composicao do heatmap no export: grade + coluna de rotulos + coluna
/// RESERVADA do cartao de insights tem de caber na largura do PNG. Sem a reserva
/// o cartao ficava numa tira de poucos pontos e a grade passava da moldura (as
/// duas pontas saiam cortadas no PNG).
struct HeatmapExportLayoutTests {
    @Test func composicaoDoExportCabeNaLarguraDoPng() {
        let largura = ExportCanvas.width - ExportCanvas.padding * 2
        let reservada = 250.0
        for colunas in [8, 12, 21, 30, 45] {
            for linhas in [1, 6, 7] {
                let disponivel = largura - HeatmapLayout.labelWidth - 6 - reservada
                let celula = HeatmapLayout.cell(
                    availableWidth: Double(disponivel), availableHeight: 0,
                    columns: colunas, rows: linhas)
                let ocupado = HeatmapLayout.labelWidth + 6
                    + Double(colunas) * (celula.width + HeatmapLayout.gap) + reservada
                #expect(ocupado <= largura + 0.5, "\(colunas)x\(linhas): ocupado \(ocupado) > \(largura)")
                #expect(celula.width >= HeatmapLayout.minCell, "celula abaixo do minimo em \(colunas)x\(linhas)")
            }
        }
    }
}

/// Uma coisa define a grade do mapa de calor: o seletor Intervalo do painel.
/// O escolhido vale quando cabe na largura; quando nao caberia, engrossa na
/// MESMA escada (1, 2, 4, 6, 8, 12, 24 h) ate caber. Nil = automatico pela
/// largura (comportamento anterior).
extension AggregationTests {
    @Test func colunaDoHeatmapSegueOIntervaloEscolhido() {
        let calendario = Calendar(identifier: .gregorian)
        let tz = TimeZone(secondsFromGMT: 0)!
        var cal = calendario; cal.timeZone = tz
        func intervalo(_ dias: Int) -> ClosedRange<Date> {
            let fim = cal.date(from: DateComponents(year: 2026, month: 10, day: 2, hour: 12))!
            let inicio = cal.date(byAdding: .day, value: -dias, to: fim)!
            return inicio...fim
        }

        // 1 dia x 1 hora: 24 colunas cabem em 52 — o escolhido vale.
        #expect(Aggregation.heatmapColumnHours(for: intervalo(1), maxColumns: 52, calendar: cal, escolhido: .hours1) == 1)
        // 9 dias x 1 hora = 216 colunas: nao cabe; engrossa ate caber (6 h).
        #expect(Aggregation.heatmapColumnHours(for: intervalo(9), maxColumns: 52, calendar: cal, escolhido: .hours1) == 6)
        // 9 dias x 6 horas = 36 colunas: cabe, fica 6.
        #expect(Aggregation.heatmapColumnHours(for: intervalo(9), maxColumns: 52, calendar: cal, escolhido: .hours6) == 6)
        // 30 dias x 12 h = 60 > 52: engrossa para 24 (30 colunas).
        #expect(Aggregation.heatmapColumnHours(for: intervalo(30), maxColumns: 52, calendar: cal, escolhido: .hours12) == 24)
        // 1 dia escolhido (coluna de 24 h): 30 dias = 30 colunas, cabe.
        #expect(Aggregation.heatmapColumnHours(for: intervalo(30), maxColumns: 52, calendar: cal, escolhido: .days1) == 24)
        // Sem escolha: automatico pela largura (9 dias -> 6 h no cap 52).
        #expect(Aggregation.heatmapColumnHours(for: intervalo(9), maxColumns: 52, calendar: cal, escolhido: nil) == 6)

        // A grade e o caption usam a MESMA resolucao (nao podem divergir).
        let resultado = Aggregation.heatmapCells(
            events: [], range: intervalo(9), tools: [.claude],
            calendar: cal, maxColumns: 52, intervalo: .hours1)
        let caption = Aggregation.heatmapColumnCaption(
            columns: resultado.columns, range: intervalo(9), maxColumns: 52, escolhido: .hours1)
        #expect(caption.contains("6h") || caption.contains("6 h") || caption.contains("· 6"))
    }
}
