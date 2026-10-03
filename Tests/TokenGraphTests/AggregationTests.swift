import Foundation
import Testing
@testable import TokenGraphCore

struct AggregationTests {
    @Test func stackedOrderMantemAMesmaSerieNaMesmaAlturaEmTodasAsBarras() {
        let day0 = Date(timeIntervalSince1970: 1_700_000_000)
        let day1 = day0.addingTimeInterval(86400)
        struct Item { let date: Date; let tokens: Int; let name: String }
        // Na segunda barra o "z" e o maior: com a ordem por uso do dia ele subiria
        // para a base e a cor mudaria de altura. A ordem da legenda manda.
        let items = [
            Item(date: day1, tokens: 99, name: "z"),
            Item(date: day0, tokens: 1, name: "z"),
            Item(date: day1, tokens: 5, name: "a"),
            Item(date: day0, tokens: 20, name: "a"),
            Item(date: day1, tokens: 7, name: "fora"),
        ]
        let ordered = Aggregation.stackedOrder(items, name: \.name, order: ["a", "z"], date: \.date)
        // Serie por posicao fixa na legenda; fora da lista vai para o fim da pilha;
        // dentro da serie, ordem de data.
        #expect(ordered.map(\.name) == ["a", "a", "z", "z", "fora"])
        #expect(ordered.map(\.date) == [day0, day1, day0, day1, day1])
    }

    @Test(arguments: [0, 1, 2]) func aggregationFiltersKeepInclusiveBounds(count: Int) {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let end = start.addingTimeInterval(3600)
        let range = start...end
        let included = Array([
            TokenEvent(date: start, tool: .codex, model: "openai/gpt", input: 3, output: 2, total: 9),
            TokenEvent(date: end, tool: .codex, model: "gpt", input: 7, output: 4, total: 15)
        ].prefix(count))
        let excluded = [
            TokenEvent(
                date: start.addingTimeInterval(-1), tool: .codex, model: "other", input: 100, output: 100, total: 200),
            TokenEvent(
                date: end.addingTimeInterval(1), tool: .codex, model: "other", input: 100, output: 100, total: 200),
            TokenEvent(date: start, tool: .claude, model: "other", input: 100, output: 100, total: 200)
        ]
        let events = excluded + included.reversed()
        let expected = [0, 9, 24][count]
        let totals = Aggregation.totals(events: events, range: range, tools: [.codex])
        #expect(totals.input == [0, 3, 10][count])
        #expect(totals.output == [0, 2, 6][count])
        #expect(totals.total == expected)
        #expect(totals.eventCount == count)
        #expect(Aggregation.totals(events: events, range: range, tools: []).total == 0)
        #expect(Aggregation.filtered(events, range: range, tools: [.codex]) == Array(included.reversed()))
        #expect(
            Aggregation.buckets(events: events, range: range, tools: [.codex]).reduce(0) { $0 + $1.tokens } == expected)
        #expect(Aggregation.modelGrandTotal(events: events, range: range, tools: [.codex]) == expected)
        #expect(
            Aggregation.modelBars(events: events, range: range, tools: [.codex]).reduce(0) { $0 + $1.tokens }
                == expected)
        #expect(
            Aggregation.modelBuckets(events: events, range: range, tools: [.codex], topModels: ["gpt"]).reduce(0) {
                $0 + $1.tokens
            } == expected)
        let insights = Aggregation.insights(events: events, range: range, tools: [.codex], now: end)
        #expect(insights.topModels.reduce(0) { $0 + $1.tokens } == expected)
        #expect(insights.recentModels.reduce(0) { $0 + $1.tokens } == expected)
    }

    @Test(arguments: [0, 1, 2]) func trimCountsOnlySelectedEventsWithoutOrdering(count: Int) {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let range = start...start.addingTimeInterval(3600)
        let first = start.addingTimeInterval(60)
        let included = Array([
            TokenEvent(date: range.upperBound, tool: .codex, input: 0, output: 0, total: 0),
            TokenEvent(date: first, tool: .codex, input: 0, output: 0, total: 0)
        ].prefix(count))
        let events = included + [
            TokenEvent(date: start, tool: .claude, input: 1, output: 0, total: 1),
            TokenEvent(date: start.addingTimeInterval(-1), tool: .codex, input: 1, output: 0, total: 1)
        ]
        #expect(
            Aggregation.trimLeadingEmpty(events: events, range: range, tools: [.codex])
                == (count == 2 ? first...range.upperBound : range))
        #expect(Aggregation.trimLeadingEmpty(events: events, range: range, tools: []) == range)
        if let event = included.first {
            #expect(
                Aggregation.trimLeadingEmpty(events: [event, event], range: range, tools: [.codex]) == event
                    .date...range.upperBound)
            let boundary = TokenEvent(date: start, tool: .codex, input: 0, output: 0, total: 0)
            #expect(Aggregation.trimLeadingEmpty(events: [event, boundary], range: range, tools: [.codex]) == range)
        }
    }

    @Test func customRangeKeepsDateAndTime() {
        let from = Date(timeIntervalSince1970: 1_700_000_000)
        let end = Date(timeIntervalSince1970: 1_700_086_400)
        let range = Aggregation.range(preset: .custom, from: from, to: end)
        #expect(range.lowerBound == from)
        #expect(range.upperBound == end)
    }

    @Test func hourGranularityForShortWindows() {
        let now = Date(timeIntervalSince1970: 1_783_209_600)
        let range = now.addingTimeInterval(-3600 * 12)...now
        #expect(Aggregation.granularity(for: range) == .hour)
    }

    @Test func granularityAdaptsToRangeLength() {
        let now = Date(timeIntervalSince1970: 1_783_209_600)
        #expect(Aggregation.granularity(for: now.addingTimeInterval(-86400)...now) == .hour)
        #expect(Aggregation.granularity(for: now.addingTimeInterval(-86400 * 15)...now) == .hour)
        #expect(Aggregation.granularity(for: now.addingTimeInterval(-86400 * 31)...now) == .hour)
        #expect(Aggregation.granularity(for: now.addingTimeInterval(-86400 * 92)...now) == .hour)
        #expect(Aggregation.granularity(for: now.addingTimeInterval(-86400 * 183)...now) == .day)
        #expect(Aggregation.granularity(for: now.addingTimeInterval(-86400 * 365)...now) == .day)
    }

    @Test func cumulativeSumsAllTools() {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let events = [
            TokenEvent(date: start, tool: .cursor, input: 10, output: 5, total: 15),
            TokenEvent(date: start.addingTimeInterval(3600), tool: .claude, input: 20, output: 5, total: 25)
        ]
        let range = start...start.addingTimeInterval(7200)
        let buckets = Aggregation.buckets(events: events, range: range, tools: [.cursor, .claude])
        let cumulative = Aggregation.cumulative(from: buckets)
        #expect(cumulative.last?.tokens == 40)
    }

    @Test func last365DaysPresetCovers365Days() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let range = Aggregation.range(preset: .last365d, from: now, to: now, now: now)
        #expect(range.upperBound == now)
        let days = range.upperBound.timeIntervalSince(range.lowerBound) / 86400
        #expect(days > 360 && days < 370)
    }

    @Test func bestFitTrimsLeadingEmptyWhenThereAreTwoPoints() {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let events = [
            TokenEvent(date: start.addingTimeInterval(86400 * 120), tool: .cursor, input: 10, output: 1, total: 11),
            TokenEvent(date: start.addingTimeInterval(86400 * 150), tool: .cursor, input: 10, output: 1, total: 11)
        ]
        let range = start...start.addingTimeInterval(86400 * 180)
        let trimmed = Aggregation.trimLeadingEmpty(events: events, range: range, tools: [.cursor])
        #expect(trimmed.lowerBound > range.lowerBound)
        #expect(trimmed.upperBound == range.upperBound)
    }

    @Test func bucketsRespectLocalDayBoundaries() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Sao_Paulo") ?? .current
        let day1 = calendar.date(from: DateComponents(year: 2026, month: 9, day: 4, hour: 23, minute: 30))!
        let day2 = calendar.date(from: DateComponents(year: 2026, month: 9, day: 5, hour: 0, minute: 30))!
        let events = [
            TokenEvent(date: day1, tool: .codex, input: 10, output: 1, total: 11),
            TokenEvent(date: day2, tool: .codex, input: 20, output: 2, total: 22)
        ]
        let start = calendar.startOfDay(for: day1)
        let range = start...start.addingTimeInterval(86400 * 100)
        let buckets = Aggregation.buckets(events: events, range: range, tools: [.codex], calendar: calendar)
        let midnight1 = calendar.startOfDay(for: day1)
        let midnight2 = calendar.startOfDay(for: day2)
        #expect(Aggregation.granularity(for: range) == .day)
        #expect(buckets.count == 2)
        #expect(buckets.map(\.date) == [midnight1, midnight2])
        #expect(buckets.first?.tokens == 11)
        #expect(buckets.last?.tokens == 22)
    }

    @Test func bucketsWithFloorCacheIsFastWithRealVolume() {
        let base = Date(timeIntervalSince1970: 1_783_209_600)
        var events: [TokenEvent] = []
        events.reserveCapacity(413_000)
        for index in 0..<413_000 {
            events.append(TokenEvent(
                date: base.addingTimeInterval(Double(-index * 60)),
                tool: ToolID.allCases[index % ToolID.allCases.count],
                model: "modelo-\(index % 50)",
                input: 10,
                output: 5,
                total: 15
            ))
        }
        let range = base.addingTimeInterval(-413_000 * 60)...base
        let buckets = Aggregation.buckets(events: events, range: range, tools: Set(ToolID.allCases))
        #expect(buckets.reduce(0) { $0 + $1.tokens } == 413_000 * 15)
    }

    @Test func totalsByToolIsSinglePassAndFastWithRealVolume() {
        let base = Date(timeIntervalSince1970: 1_783_209_600)
        var events: [TokenEvent] = []
        events.reserveCapacity(413_000)
        for index in 0..<413_000 {
            events.append(TokenEvent(
                date: base.addingTimeInterval(Double(-index)),
                tool: ToolID.allCases[index % ToolID.allCases.count],
                model: "modelo-\(index % 50)",
                input: 10,
                output: 5,
                total: 15
            ))
        }
        let range = base.addingTimeInterval(-500_000)...base
        let totals = Aggregation.totalsByTool(events: events, range: range)
        #expect(totals.values.reduce(0) { $0 + $1.total } == 413_000 * 15)
        #expect(totals[.codex]?.total ?? 0 > 0)
    }

    @Test func hoverLabelUsesDayMonthAndHour() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let start = calendar.date(from: DateComponents(year: 2026, month: 9, day: 5, hour: 14))!
        let hourRange = start.addingTimeInterval(-3600)...start.addingTimeInterval(3600)
        #expect(Aggregation.hoverLabel(start, range: hourRange, calendar: calendar) == "05/09 14:00")
        let dayRange = start.addingTimeInterval(-86400 * 120)...start
        #expect(Aggregation.hoverLabel(start, range: dayRange, calendar: calendar) == "05/09")
    }

    @Test func granularityKeepsHourAcrossDSTExtraHour() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        let end = calendar.date(from: DateComponents(year: 2026, month: 11, day: 2, hour: 12))!
        let within = end.addingTimeInterval(-(92 * 86400 + 3600))...end
        let over = end.addingTimeInterval(-(92 * 86400 + 3601))...end
        #expect(Aggregation.granularity(for: within) == .hour)
        #expect(Aggregation.granularity(for: over) == .day)
    }

    @Test func bestFitKeepsRangeWhenThereIsASinglePoint() {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let events = [
            TokenEvent(date: start, tool: .cursor, input: 10, output: 1, total: 11)
        ]
        let range = start...start.addingTimeInterval(86400 * 120)
        let trimmed = Aggregation.trimLeadingEmpty(events: events, range: range, tools: [.cursor])
        #expect(trimmed == range)
    }
    @Test @MainActor func inventoryCountsPeriodEventsIncludingDisabledToolsAndZeroTokens() {
        let store = UsageStore(settings: AppSettings(), installedTools: [.codex, .claude])
        let start = store.range.lowerBound
        store.events = [
            TokenEvent(date: start, tool: .codex, input: 10, output: 0, total: 10),
            TokenEvent(date: store.range.upperBound, tool: .codex, input: 0, output: 0, total: 0),
            TokenEvent(date: start.addingTimeInterval(-1), tool: .codex, input: 99, output: 0, total: 99),
            TokenEvent(date: start, tool: .claude, input: 20, output: 0, total: 20)
        ]
        store.setToolEnabled(.codex, enabled: false)
        #expect(store.periodInventoryByTool[.codex]?.eventCount == 2)
        #expect(store.periodInventoryByTool[.codex]?.total == 10)
        #expect(store.periodTotals.eventCount == 1)
        #expect(store.inventoryByTool(range: start...start)[.codex]?.eventCount == 1)
        store.events.append(TokenEvent(date: start, tool: .codex, input: 0, output: 0, total: 0))
        #expect(store.periodInventoryByTool[.codex]?.eventCount == 3)
    }

}

/// Vao de separacao entre os segmentos empilhados: o BarMark nao tem contorno,
/// entao a fronteira interna e descontada do desenho.
extension AggregationTests {
    @Test func stackedSegmentsReservamVaoSoNasFronteirasInternas() {
        let dia = Date(timeIntervalSince1970: 1_700_000_000)
        struct Item { let date: Date; let tokens: Int; let name: String }
        let items = [
            Item(date: dia, tokens: 100, name: "a"),
            Item(date: dia, tokens: 50, name: "b"),
            Item(date: dia, tokens: 10, name: "c"),
        ]
        let segmentos = Aggregation.stackedSegments(
            items, date: \.date, name: \.name, tokens: \.tokens, gap: 2)
        #expect(segmentos.map(\.name) == ["a", "b", "c"])
        // Base no zero e topo no total: so as fronteiras internas perdem o vao.
        #expect(segmentos[0].start == 0)
        #expect(segmentos[0].end == 99)
        #expect(segmentos[1].start == 101)
        #expect(segmentos[1].end == 149)
        #expect(segmentos[2].start == 151)
        #expect(segmentos[2].end == 160)
    }

    @Test func stackedSegmentsDeUmaSerieNaoTemVao() {
        let dia = Date(timeIntervalSince1970: 1_700_000_000)
        struct Item { let date: Date; let tokens: Int; let name: String }
        let segmentos = Aggregation.stackedSegments(
            [Item(date: dia, tokens: 42, name: "a")], date: \.date, name: \.name, tokens: \.tokens, gap: 3)
        #expect(segmentos.count == 1)
        #expect(segmentos[0].start == 0)
        #expect(segmentos[0].end == 42)
    }
}

/// Intervalo proprio dos graficos empilhados: janela curta usa hora, o resto usa
/// dia, para o empilhamento nao virar centenas de barras finas.
extension AggregationTests {
    @Test func intervaloAutomaticoUsaHoraSoEmJanelasCurtas() {
        let base = Date(timeIntervalSince1970: 1_700_000_000)
        #expect(SampleInterval.automatic(for: base...base.addingTimeInterval(86400)) == .hours1)
        #expect(SampleInterval.automatic(for: base...base.addingTimeInterval(2 * 86400)) == .hours1)
        #expect(SampleInterval.automatic(for: base...base.addingTimeInterval(3 * 86400)) == .days1)
        #expect(SampleInterval.automatic(for: base...base.addingTimeInterval(28 * 86400)) == .days1)
    }

    @Test func bucketsComIntervaloExplicitoNaoSeguemORegraGeral() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let inicio = calendar.date(from: DateComponents(year: 2026, month: 9, day: 1))!
        let fim = calendar.date(byAdding: .day, value: 28, to: inicio)!
        // A regra geral daria hora nesta janela; o empilhamento pede dia.
        #expect(Aggregation.granularity(for: inicio...fim) == .hour)
        let eventos = (0..<3).map { dia in
            TokenEvent(
                date: calendar.date(byAdding: .day, value: dia, to: inicio)!.addingTimeInterval(3600 * 7),
                tool: .codex, model: "glm-5.3", input: 10, output: 0, total: 10)
        }
        let porDia = Aggregation.buckets(
            events: eventos, range: inicio...fim, tools: [.codex], calendar: calendar, interval: .days1)
        #expect(porDia.count == 3)
        let porHora = Aggregation.buckets(
            events: eventos, range: inicio...fim, tools: [.codex], calendar: calendar, interval: .hours1)
        #expect(porHora.count == 3)
        #expect(porDia.map(\.date).sorted() != porHora.map(\.date).sorted())
    }
}

extension AggregationTests {
    /// Layout do grupo de barras agrupadas: vao pequeno DENTRO do grupo,
    /// separacao clara ENTRE grupos (o grupo ocupa so parte da faixa) e a
    /// barra nunca e fio de cabelo. Era o `position(by:)` do Charts espremendo
    /// grupos vizinhos um sobre o outro.
    @Test func layoutDoGrupoDeBarrasAgrupadas() {
        // Faixa de 60 pt com 4 ferramentas: grupo ocupa 75% (45 pt), cada
        // barra (45 - 3*1,5)/4 = 10,1 pt, passo 11,6 pt.
        let layout = Aggregation.groupedBarLayout(ferramentas: 4, fatia: 60)
        #expect(abs(layout.largura - 10.125) < 0.01)
        #expect(abs(layout.passo - 11.625) < 0.01)
        #expect(layout.passo > layout.largura, "sem vao entre barras do grupo")
        let larguraGrupo = 4 * layout.passo - 1.5
        #expect(larguraGrupo <= 60 * 0.75 + 0.01, "grupo invade a separacao entre grupos")

        // Piso: faixa minima ainda da barra decente (nao fio).
        let apertado = Aggregation.groupedBarLayout(ferramentas: 6, fatia: 20)
        #expect(apertado.largura >= 2.5)
        // E a decisao do intervalo do painel engrossa antes disso (piso 3,3):
        // fatia necessaria = (3,3*6 + 5*1,5)/0,75 = 37,4 pt.
        let minimo = Aggregation.groupedBarLayout(ferramentas: 6, fatia: 37.4)
        #expect(minimo.largura >= 3.29)
    }

    @Test func intervaloAutomaticoUsaSemanaEmPeriodoLongo() {
        let base = Date(timeIntervalSince1970: 1_700_000_000)
        #expect(SampleInterval.automatic(for: base...base.addingTimeInterval(120 * 86400)) == .days1)
        #expect(SampleInterval.automatic(for: base...base.addingTimeInterval(200 * 86400)) == .weeks1)
    }

    @Test func bucketSemanalAgrupaPorSemana() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let inicio = calendar.date(from: DateComponents(year: 2026, month: 9, day: 1))!
        let fim = calendar.date(byAdding: .day, value: 28, to: inicio)!
        let eventos = (0..<21).map { dia in
            TokenEvent(
                date: calendar.date(byAdding: .day, value: dia, to: inicio)!,
                tool: .codex, model: "glm-5.3", input: 10, output: 0, total: 10)
        }
        let porSemana = Aggregation.buckets(
            events: eventos, range: inicio...fim, tools: [.codex], calendar: calendar, interval: .weeks1)
        // 21 dias a partir de uma terca: segunda a domingo da semana de 31/08 cai
        // no bloco do inicio (limitado ao periodo), e sobram as semanas de
        // 07/09, 14/09 e o dia 21/09. Somar 3 blocos aqui significa que um bloco
        // engoliu dias da semana seguinte.
        #expect(porSemana.count == 4)
        #expect(porSemana.map(\.tokens) == [60, 70, 70, 10])
        // Grade ancorada em segunda-feira (2); a primeira data vem limitada ao
        // inicio do periodo.
        #expect(porSemana.allSatisfy { calendar.component(.weekday, from: $0.date) == 2 || $0.date == inicio })
        #expect(porSemana.reduce(0) { $0 + $1.tokens } == 210)
        let segundaSeguinte = calendar.date(byAdding: .day, value: 6, to: inicio)!
        #expect(porSemana.map(\.date).dropFirst() == [segundaSeguinte, calendar.date(byAdding: .day, value: 13, to: inicio)!, calendar.date(byAdding: .day, value: 20, to: inicio)!])

        // A serie por modelo usa o MESMO piso: com o cache por quociente o
        // modelo tambem era jogado para a semana anterior.
        let porModelo = Aggregation.modelBuckets(
            events: eventos, range: inicio...fim, tools: [.codex], topModels: ["glm-5.3"],
            calendar: calendar, interval: .weeks1)
        #expect(porModelo.map(\.tokens) == [60, 70, 70, 10])
        #expect(porModelo.map(\.date) == porSemana.map(\.date))
    }
}

/// Escada de intervalos dos graficos temporais: hora, 6 h, meio dia, dia e
/// semanas, com piso alinhado ao calendario.
extension AggregationTests {
    var calendarioUTC: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    @Test func escadaDeIntervalosTemOsValoresPedidos() {
        #expect(SampleInterval.allCases.map(\.description) == [
            "1 hora", "6 horas", "12 horas", "1 dia", "1 semana", "2 semanas", "4 semanas",
        ])
        #expect(SampleInterval.hours12.seconds == 43_200)
        #expect(SampleInterval.weeks2.seconds == 1_209_600)
    }

    @Test func pisoDoIntervaloAlinhaAoCalendario() {
        let calendar = calendarioUTC
        let base = calendar.date(from: DateComponents(year: 2026, month: 9, day: 2, hour: 14, minute: 37))!
        // Meio dia: 14h37 cai no bloco das 12h.
        #expect(SampleInterval.hours12.floor(base, calendar: calendar)
            == calendar.date(from: DateComponents(year: 2026, month: 9, day: 2, hour: 12)))
        // Seis horas: 14h37 cai no bloco das 12h.
        #expect(SampleInterval.hours6.floor(base, calendar: calendar)
            == calendar.date(from: DateComponents(year: 2026, month: 9, day: 2, hour: 12)))
        // Dia e semana: inicio do dia e inicio da semana.
        #expect(SampleInterval.days1.floor(base, calendar: calendar)
            == calendar.date(from: DateComponents(year: 2026, month: 9, day: 2)))
        let semana = SampleInterval.weeks1.floor(base, calendar: calendar)
        #expect(semana <= base)
        #expect(calendar.date(byAdding: .day, value: 7, to: semana)! > base)
    }

    @Test func pisoDeDuasSemanasNaoDependeDaJanela() {
        let calendar = calendarioUTC
        let um = calendar.date(from: DateComponents(year: 2026, month: 9, day: 7, hour: 9))!
        let outro = calendar.date(from: DateComponents(year: 2026, month: 9, day: 14, hour: 9))!
        // Datas dentro do MESMO bloco (a grade ancora na segunda e agrupa de 2
        // em 2 semanas a partir de uma segunda fixa) caem no mesmo inicio.
        let inicio = SampleInterval.weeks2.floor(um, calendar: calendar)
        let dentroDoBloco = calendar.date(byAdding: .day, value: 3, to: inicio)!
        #expect(SampleInterval.weeks2.floor(dentroDoBloco, calendar: calendar) == inicio)
        // E o bloco seguinte comeca 14 dias depois.
        #expect(SampleInterval.weeks2.next(after: inicio, calendar: calendar)
            == calendar.date(byAdding: .day, value: 14, to: inicio))
    }
}

/// Barra natural do bloco (centro no meio, 85% da largura do intervalo) e o
/// eixo X que se estende para a barra do primeiro e do ultimo bloco caberem
/// inteiras, em vez de cortar a barra na borda do periodo.
extension AggregationTests {
    /// Data ancorada na GRADE semanal do calendario do teste, sem depender de
    /// qual dia da semana o calendario considera o primeiro.
    private func blocoSemanal(_ dia: Int) -> Date {
        let calendar = calendarioUTC
        let base = calendar.date(from: DateComponents(year: 2026, month: 9, day: dia))!
        return SampleInterval.weeks1.floor(base, calendar: calendar)
    }

    @Test func barraDoBlocoFicaNoMeioComLarguraDe85PorCento() {
        let calendar = calendarioUTC
        let bloco = blocoSemanal(8)
        let span = Aggregation.barSpan(for: bloco, interval: .weeks1, calendar: calendar)
        #expect(span.center == bloco.addingTimeInterval(3.5 * 86400))
        #expect(abs(span.halfWidth - 7 * 86400 * 0.85 / 2) < 0.001)
        // Bloco de uma hora quase nao sai do lugar.
        let hora = Aggregation.barSpan(for: bloco, interval: .hours1, calendar: calendar)
        #expect(hora.center == bloco.addingTimeInterval(1800))
        #expect(abs(hora.halfWidth - 3600 * 0.85 / 2) < 0.001)
    }

    /// O defeito do print: o periodo comeca no meio da semana de 30/08, entao a
    /// barra do primeiro bloco caia em parte antes do inicio do periodo e
    /// aparecia cortada. O eixo passa a recuar ate a borda esquerda dela.
    @Test func eixoDesenhadoCobreABarraInteiraDoPrimeiroBloco() {
        let calendar = calendarioUTC
        let grade = blocoSemanal(6)
        let inicioDoPeriodo = grade.addingTimeInterval(-5 * 86400)
        let range = inicioDoPeriodo...inicioDoPeriodo.addingTimeInterval(28 * 86400)
        let blocos = [inicioDoPeriodo, grade, grade.addingTimeInterval(7 * 86400)]
        let dominio = Aggregation.drawnRange(
            buckets: blocos, interval: .weeks1, range: range, calendar: calendar)
        let primeiro = Aggregation.barSpan(
            for: grade.addingTimeInterval(-7 * 86400), interval: .weeks1, calendar: calendar)
        // Borda da barra DESENHADA (70% da faixa): a teorica de 85% deixava
        // espaco morto antes da primeira barra — o zero deslocado meio periodo.
        let borda = primeiro.center.addingTimeInterval(-7 * 86400 * 0.35)
        #expect(abs(dominio.lowerBound.timeIntervalSince(borda)) < 1)
        #expect(dominio.lowerBound < range.lowerBound)
        // A barra do primeiro bloco fica inteira dentro do eixo desenhado.
        #expect(dominio.lowerBound <= borda)
        #expect(primeiro.center <= dominio.upperBound)
    }

    /// Recuo visual: alguns pontos de folga na ponta esquerda do eixo, so no
    /// desenho. Nenhum dado muda e nenhuma barra e cortada.
    @Test func recuoVisualDoEixoSoMudaODesenho() {
        let calendar = calendarioUTC
        let base = blocoSemanal(6)
        let dominio = base...base.addingTimeInterval(28 * 86400)
        let comRecuo = Aggregation.xDomainWithPadding(dominio, points: 8, plotWidth: 1600)
        #expect(comRecuo.lowerBound < dominio.lowerBound)
        #expect(comRecuo.upperBound > dominio.upperBound)
        // Recuo com piso de MEIO ROTULO (19 pt em 1600 pt): o rotulo centrado
        // da primeira/ultima barra precisa caber sem o Charts desloca-lo.
        let recuo = dominio.lowerBound.timeIntervalSince(comRecuo.lowerBound)
        #expect(abs(recuo - 28 * 86400 * (19.0 / 1600.0)) < 1)
        #expect(Aggregation.xDomainWithPadding(dominio, points: 0, plotWidth: 1600) == dominio)
    }

    @Test func eixoDesenhadoNaoCresceQuandoOsBlocosCabemNoPeriodo() {
        let calendar = calendarioUTC
        let grade = blocoSemanal(6)
        let range = grade...grade.addingTimeInterval(3 * 7 * 86400)
        let blocos = [grade, grade.addingTimeInterval(7 * 86400), grade.addingTimeInterval(14 * 86400)]
        let dominio = Aggregation.drawnRange(
            buckets: blocos, interval: .weeks1, range: range, calendar: calendar)
        #expect(dominio.lowerBound == range.lowerBound)
        #expect(dominio.upperBound == range.upperBound)
    }
}

/// Teto do eixo nos empilhamentos: o segmento acumula, entao o pico do dia e a
/// SOMA dos tokens das series (e nao o maior ponto isolado, como era no modo
/// log do empilhamento por ferramenta, que cortava a barra mais alta).
extension AggregationTests {
    @Test func topoDoEmpilhadoEhASomaDoSeriaisNoDiaENaoOMaiorPonto() {
        let calendar = calendarioUTC
        let dia = calendar.date(from: DateComponents(year: 2026, month: 9, day: 8))!
        let pontos = [
            ModelPoint(date: dia, model: "a", tokens: 100),
            ModelPoint(date: dia, model: "b", tokens: 100),
        ]
        let segmentos = Aggregation.stackedSegments(
            pontos, date: \.date, name: \.model, tokens: \.tokens, gap: 0)
        let topo = segmentos.map(\.end).max() ?? 0
        #expect(topo == 200)
        #expect(topo > Double(pontos.map(\.tokens).max() ?? 0))
    }
}
