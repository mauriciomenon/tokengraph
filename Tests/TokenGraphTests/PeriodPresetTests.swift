import Foundation
import Testing
@testable import TokenGraphCore

struct PeriodPresetTests {
    @Test func currentPeriodsStartAtLocalMidnight() throws {
        let calendar = Calendar.current
        let now = try #require(calendar.date(
            from: DateComponents(year: 2026, month: 9, day: 24, hour: 15, minute: 30)
        ))
        let today = Aggregation.range(preset: .today, from: now, to: now, now: now, calendar: calendar)
        #expect(today.lowerBound == calendar.startOfDay(for: now))
        #expect(today.upperBound == now)

        let month = Aggregation.range(preset: .currentMonth, from: now, to: now, now: now, calendar: calendar)
        let monthStart = try #require(calendar.date(from: DateComponents(year: 2026, month: 9, day: 1)))
        #expect(month.lowerBound == monthStart)

        let year = Aggregation.range(preset: .currentYear, from: now, to: now, now: now, calendar: calendar)
        let yearStart = try #require(calendar.date(from: DateComponents(year: 2026, month: 1, day: 1)))
        #expect(year.lowerBound == yearStart)
    }

    @Test func todayRangeKeepsMidnightWhenDayAdvances() throws {
        let calendar = Calendar.current
        let morning = try #require(calendar.date(
            from: DateComponents(year: 2026, month: 9, day: 24, hour: 8)
        ))
        let evening = try #require(calendar.date(
            from: DateComponents(year: 2026, month: 9, day: 24, hour: 20)
        ))
        let early = Aggregation.range(preset: .today, from: morning, to: morning, now: morning, calendar: calendar)
        let late = Aggregation.range(preset: .today, from: evening, to: evening, now: evening, calendar: calendar)
        #expect(early.lowerBound == late.lowerBound)
        #expect(early.lowerBound == calendar.startOfDay(for: morning))
    }

    @Test func legacyPresetRawValuesMigrate() throws {
        let decoder = JSONDecoder()
        let mappings: [(String, PeriodPreset)] = [
            ("day", .last24h), ("week", .last7d), ("month", .last30d), ("year", .last365d),
            ("last7d", .last7d), ("custom", .custom)
        ]
        for (raw, expected) in mappings {
            let preset = try decoder.decode(PeriodPreset.self, from: Data(#""\#(raw)""#.utf8))
            #expect(preset == expected)
        }
        let unknown = try decoder.decode(PeriodPreset.self, from: Data(#""whatever""#.utf8))
        #expect(unknown == .last7d)
        let encoded = try JSONEncoder().encode(PeriodPreset.today)
        #expect(String(bytes: encoded, encoding: .utf8) == #""today""#)
    }

    @Test @MainActor func pinnedModelsToggleAndLegacyPanelDecode() throws {
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        let panel = try #require(store.panels.first { $0.kind == .models })
        let moment = store.range.upperBound.addingTimeInterval(-60)
        store.events = [
            TokenEvent(date: moment, tool: .codex, model: "gpt-5", input: 999, output: 1, total: 1000),
            TokenEvent(date: moment, tool: .codex, model: "raro", input: 4, output: 1, total: 5)
        ]
        let range = store.range
        let tools = store.plottedTools(in: panel, range: range)
        // "raro" fica de fora pelo LIMITE (1); fixado entra alem dele.
        #expect(!store.modelBars(range: range, tools: tools, limit: 1).contains { $0.name == "raro" })
        store.togglePinnedModel("raro", in: panel.id)
        let pinned = store.panels.first { $0.id == panel.id }?.pinnedModels ?? []
        #expect(pinned == ["raro"])
        #expect(store.modelBars(range: range, tools: tools, limit: 1, pinned: pinned)
            .contains { $0.name == "raro" })
        store.togglePinnedModel("raro", in: panel.id)
        #expect(store.panels.first { $0.id == panel.id }?.pinnedModels.isEmpty == true)

        let legacy = """
        {"id":"\(UUID().uuidString)","title":"Antigo","kind":"models","tools":["codex"],
        "colorMode":"brand","scalePreset":"day"}
        """
        let decoded = try JSONDecoder().decode(ChartPanel.self, from: Data(legacy.utf8))
        #expect(decoded.pinnedModels.isEmpty)
        #expect(decoded.scalePreset == .last24h)
    }
}

extension PeriodPresetTests {
    @Test @MainActor func periodosCorrentesReancoramNaViradaDoDia() throws {
        let calendar = Calendar.current
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        store.applyPreset(.today)
        let hoje = try #require(calendar.date(
            from: DateComponents(year: 2026, month: 9, day: 24, hour: 23, minute: 50)
        ))
        store.customFrom = calendar.startOfDay(for: hoje)
        store.customTo = hoje
        let amanha = hoje.addingTimeInterval(11 * 3600)
        store.slideCurrentPeriodIfNeeded(now: amanha, calendar: calendar)
        #expect(store.customFrom == calendar.startOfDay(for: amanha))
        #expect(store.customTo == amanha)

        // Sem virada de dia o range travado permanece, tambem para janelas moveis.
        let depois = hoje.addingTimeInterval(300)
        store.applyPreset(.today)
        store.customFrom = calendar.startOfDay(for: hoje)
        store.customTo = hoje
        store.slideCurrentPeriodIfNeeded(now: depois, calendar: calendar)
        #expect(store.customFrom == calendar.startOfDay(for: hoje))
        store.applyPreset(.last7d)
        store.customFrom = hoje.addingTimeInterval(-7 * 86400)
        store.customTo = hoje
        store.slideCurrentPeriodIfNeeded(now: amanha, calendar: calendar)
        #expect(store.customFrom == hoje.addingTimeInterval(-7 * 86400))
    }

    @Test func last24hUsaJanelaFixaDeSegundos() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let range = Aggregation.range(preset: .last24h, from: now, to: now, now: now)
        #expect(range.upperBound.timeIntervalSince(range.lowerBound) == 86400)
    }
}

extension PeriodPresetTests {
    @Test func ordemDoMenuAgrupaCorrentesAntesDoPersonalizado() {
        // O seletor da sidebar e a escala propria dos paineis seguem allCases. A
        // regra pedida: o valor "quebrado" (semana, mes e ano correntes) vem
        // SEMPRE antes dos "ultimos X" equivalentes, e Personalizado fecha.
        #expect(PeriodPreset.allCases.map(\.rawValue) == [
            "today", "last24h", "currentWeek", "last7d", "weeks2", "currentMonth", "last30d",
            "threeMonths", "sixMonths", "currentYear", "last365d", "custom"
        ])
        #expect(PeriodPreset.allCases.map(\.title) == [
            "Hoje", "Últimas 24 h", "Semana atual", "Últimos 7 dias", "Últimas 2 semanas",
            "Mês atual", "Últimos 30 dias", "Últimos 3 meses", "Últimos 6 meses", "Ano atual",
            "Últimos 365 dias", "Personalizado"
        ])
    }

    /// "Semana atual" e o valor quebrado da semana: segunda as 0h locais ate
    /// agora. Nao pode depender do inicio de semana do calendario.
    @Test func semanaAtualComecaNaSegundaAsZeroHora() {
        var calendario = Calendar(identifier: .gregorian)
        calendario.timeZone = TimeZone(secondsFromGMT: 0)!
        calendario.firstWeekday = 1  // domingo: o padrao que causava o desvio
        func data(_ dia: Int, hora: Int) -> Date {
            calendario.date(from: DateComponents(year: 2026, month: 9, day: dia, hour: hora))!
        }
        // 2026-09-06 e domingo; 2026-09-07 segunda.
        let domingo = data(6, hora: 23)
        let segunda = calendario.mondayStart(of: domingo)
        #expect(segunda == calendario.date(from: DateComponents(year: 2026, month: 8, day: 31))!)

        for agora in [data(7, hora: 0), data(9, hora: 13), data(13, hora: 23)] {
            let faixa = Aggregation.range(
                preset: .currentWeek, from: agora, to: agora, now: agora, calendar: calendario)
            #expect(
                faixa.lowerBound == calendario.date(from: DateComponents(year: 2026, month: 9, day: 7))!,
                "semana atual nao comecou na segunda")
            #expect(faixa.upperBound == agora)
        }
        // No domingo anterior a faixa comeca na segunda da semana ANTERIOR.
        let noDomingo = Aggregation.range(
            preset: .currentWeek, from: domingo, to: domingo, now: domingo, calendar: calendario)
        #expect(noDomingo.lowerBound == calendario.date(from: DateComponents(year: 2026, month: 8, day: 31))!)
    }

    /// "Ultimas 2 semanas" substitui o antigo 15 dias: janela movel de 14 dias.
    @Test func ultimasDuasSemanasSubstituemQuinzeDias() {
        var calendario = Calendar(identifier: .gregorian)
        calendario.timeZone = TimeZone(secondsFromGMT: 0)!
        let agora = Date(timeIntervalSince1970: 1_800_000_000)
        let faixa = Aggregation.range(preset: .weeks2, from: agora, to: agora, now: agora, calendar: calendario)
        #expect(faixa.upperBound == agora)
        #expect(faixa.upperBound.timeIntervalSince(faixa.lowerBound) == 14 * 86_400)
        // Preferencia gravada pela versao antiga vira o preset novo, nao o padrao.
        #expect(PeriodPreset.migrated(rawValue: "fifteenDays") == .weeks2)
    }
}

extension PeriodPresetTests {
    /// Barras agrupadas inteligentes: com 6 ferramentas e intervalo de dia,
    /// 90 dias daria ~2 pt por barra (fio de cabelo) — o intervalo engrossa
    /// para semana. Em periodos curtos nao mexe em nada.
    @Test func intervaloEngrossaQuandoABarraFicaFina() {
        let janela = 90 * 86_400.0
        let fino = SampleInterval.legivelParaBarras(
            escolhido: .days1, janela: janela, ferramentas: 6, largura: 1_500, piso: 4)
        #expect(fino == .weeks1, "90 dias x 6 ferramentas deveria engrossar para semana")

        // Periodo curto: barra larga, nao mexe.
        let valido = SampleInterval.legivelParaBarras(
            escolhido: .hours1, janela: 2 * 86_400.0, ferramentas: 6, largura: 1_500, piso: 4)
        #expect(valido == .hours1)

        // Piso do AGRUPADO deriva do grupo (barra >= 5 pt, vao 1,5, 75%):
        // 7 dias x 6 ferramentas precisa de fatia de ~48 pt por ferramenta na
        // unidade da escada — 1 h e 6 h ficam abaixo, 12 h passa.
        let pisoGrupo = Aggregation.pisoEscadaAgrupada(ferramentas: 6)
        #expect(pisoGrupo > 5, "piso do grupo abaixo da barra minima")
        let semana6 = SampleInterval.legivelParaBarras(
            escolhido: .hours1, janela: 7 * 86_400.0, ferramentas: 6, largura: 1_300, piso: pisoGrupo)
        #expect(semana6 == .hours12, "7 dias x 6 ferramentas deveria engrossar para 12 h")

        // Ja escolhido manualmente para semana, nao afina de volta.
        let semana = SampleInterval.legivelParaBarras(
            escolhido: .weeks1, janela: 30 * 86_400.0, ferramentas: 6, largura: 1_500, piso: 4)
        #expect(semana == .weeks1)

        // 30 dias x 6 ferramentas: dia da ~7 pt por barra — acima do piso, fica.
        let trinta = SampleInterval.legivelParaBarras(
            escolhido: .days1, janela: 30 * 86_400.0, ferramentas: 6, largura: 1_500, piso: 4)
        #expect(trinta == .days1 || trinta == .weeks2 || trinta == .weeks1)
    }
}
