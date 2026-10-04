import Foundation
import Testing
@testable import TokenGraphCore

extension AggregationTests {
    @Test func axisStepUsesTwoHoursAndFractionalDays() {
        let now = Date()
        #expect(Aggregation.axisStep(for: now.addingTimeInterval(-86400)...now) == 2 * 3600)
        let fourDays = Aggregation.axisStep(for: now.addingTimeInterval(-86400 * 4)...now)
        #expect([6 * 3600, 8 * 3600, 12 * 3600].contains(fourDays))
        let eightDays = Aggregation.axisStep(for: now.addingTimeInterval(-86400 * 8)...now)
        #expect([8 * 3600, 12 * 3600, 86400].contains(eightDays))
        let threeMonths = Aggregation.axisStep(for: now.addingTimeInterval(-86400 * 90)...now)
        #expect(threeMonths >= 86400)
    }

    @Test func axisLabelUsesDayMonthAndNeverRepeatsBareMidnight() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let start = calendar.date(from: DateComponents(year: 2026, month: 6, day: 8, hour: 0))!
        let range = start...start.addingTimeInterval(86400 * 90)
        let ticks = Aggregation.axisTicks(for: range, calendar: calendar)
        let labels = ticks.map { Aggregation.axisLabel($0, range: range, calendar: calendar) }
        #expect(!labels.isEmpty)
        #expect(!labels.allSatisfy { $0 == "00:00" })
        #expect(labels.contains { $0.contains("/") })
        let day = calendar.date(from: DateComponents(year: 2026, month: 9, day: 12))!
        #expect(Aggregation.axisLabel(day, range: range, calendar: calendar) == "12/09")
    }

    @Test func bucketsUseOffsetOfTheEventNotOfNow() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        let day1 = calendar.date(from: DateComponents(year: 2026, month: 1, day: 1, hour: 23, minute: 30))!
        let day2 = calendar.date(from: DateComponents(year: 2026, month: 1, day: 2, hour: 0, minute: 30))!
        let events = [
            TokenEvent(date: day1, tool: .codex, input: 10, output: 0, total: 10),
            TokenEvent(date: day2, tool: .codex, input: 20, output: 0, total: 20)
        ]
        let start = calendar.startOfDay(for: day1)
        let range = start...start.addingTimeInterval(86400 * 2)
        let buckets = Aggregation.buckets(events: events, range: range, tools: [.codex], calendar: calendar)
        #expect(buckets.count == 2)
        #expect(buckets.first?.tokens == 10)
        #expect(buckets.last?.tokens == 20)
    }

    @Test func axisTicksKeepLeftEdgeWhenRangeStartsMidDay() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let start = calendar.date(from: DateComponents(year: 2026, month: 1, day: 15, hour: 12))!
        let range = start...start.addingTimeInterval(86400 * 120)
        let ticks = Aggregation.axisTicks(for: range, calendar: calendar)
        #expect(ticks.first == start)
    }

    @Test func denseBucketsGoToZeroAcrossEmptySlots() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let hour0 = calendar.date(from: DateComponents(year: 2026, month: 7, day: 1, hour: 10))!
        let hour2 = calendar.date(from: DateComponents(year: 2026, month: 7, day: 1, hour: 12))!
        let hour1 = calendar.date(from: DateComponents(year: 2026, month: 7, day: 1, hour: 11))!
        let range = hour0...hour2.addingTimeInterval(3599)
        let sparse = [
            TimeBucket(date: hour0, tool: .codex, tokens: 100),
            TimeBucket(date: hour2, tool: .codex, tokens: 50)
        ]
        let dense = Aggregation.denseBuckets(from: sparse, range: range, tools: [.codex], calendar: calendar)
        let byDate = Dictionary(uniqueKeysWithValues: dense.map { ($0.date, $0.tokens) })
        #expect(byDate[hour0] == 100)
        #expect(byDate[hour1] == 0)
        #expect(byDate[hour2] == 50)
    }

    @Test func denseCumulativeHoldsValueAcrossEmptySlots() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let hour0 = calendar.date(from: DateComponents(year: 2026, month: 7, day: 1, hour: 10))!
        let hour2 = calendar.date(from: DateComponents(year: 2026, month: 7, day: 1, hour: 12))!
        let hour1 = calendar.date(from: DateComponents(year: 2026, month: 7, day: 1, hour: 11))!
        let range = hour0...hour2.addingTimeInterval(3599)
        let sparse = [
            TimeBucket(date: hour0, tool: .codex, tokens: 100),
            TimeBucket(date: hour2, tool: .codex, tokens: 50)
        ]
        let dense = Aggregation.denseCumulative(from: sparse, range: range, calendar: calendar)
        let byDate = Dictionary(uniqueKeysWithValues: dense.map { ($0.date, $0.tokens) })
        #expect(byDate[hour0] == 100)
        #expect(byDate[hour1] == 100)
        #expect(byDate[hour2] == 150)
    }
    @Test func denseSeriesDoNotRepeatPartialFallbackHour() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/New_York"))
        let iso = ISO8601DateFormatter()
        let start = try #require(iso.date(from: "2026-11-01T06:30:00Z"))
        let range = start...start.addingTimeInterval(7200)
        let events = [TokenEvent(date: start, tool: .codex, model: "gpt", input: 10, output: 0, total: 10)]
        let sparse = Aggregation.buckets(events: events, range: range, tools: [.codex], calendar: calendar)
        let dense = Aggregation.denseBuckets(from: sparse, range: range, tools: [.codex], calendar: calendar)
        let models = Aggregation.modelBuckets(
            events: events, range: range, tools: [.codex], topModels: ["gpt"], calendar: calendar)
        let denseModels = Aggregation.denseModelPoints(
            from: models, range: range, models: ["gpt"], calendar: calendar)
        let cumulative = Aggregation.denseCumulative(from: sparse, range: range, calendar: calendar)
        #expect(dense.filter { $0.date == start }.count == 1)
        #expect(dense.reduce(0) { $0 + $1.tokens } == 10)
        #expect(denseModels.filter { $0.date == start }.count == 1)
        #expect(denseModels.reduce(0) { $0 + $1.tokens } == 10)
        #expect(cumulative.last?.tokens == 10)
        #expect(Set(cumulative.map(\.date)).count == cumulative.count)
        #expect(dense.last?.tokens == 0)
    }

    @Test func springTransitionAxisKeepsPartialLeftEdge() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/New_York"))
        let start = try #require(ISO8601DateFormatter().date(from: "2026-03-08T08:15:00Z"))
        let range = start...start.addingTimeInterval(12 * 3600)
        let ticks = Aggregation.axisTicks(for: range, calendar: calendar)
        #expect(ticks.first == start)
        #expect(ticks.allSatisfy { range.contains($0) })
        #expect(zip(ticks, ticks.dropFirst()).allSatisfy { $0 < $1 })
    }

    @Test func multiDayHourlyAxisUsesDateAtMidnight() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(secondsFromGMT: 0))
        let start = try #require(calendar.date(from: DateComponents(year: 2026, month: 9, day: 8)))
        let range = start...start.addingTimeInterval(4 * 86400)
        #expect(Aggregation.axisStep(for: range) < 86400)
        let ticks = Aggregation.axisTicks(for: range, calendar: calendar)
        let midnight = ticks.filter { calendar.component(.hour, from: $0) == 0 }
        #expect(midnight.count > 1)
        #expect(midnight.allSatisfy { Aggregation.axisLabel($0, range: range, calendar: calendar).contains("/") })
        #expect(Aggregation.axisLabel(start.addingTimeInterval(8 * 3600), range: range, calendar: calendar) == "08:00")
    }

    @Test(arguments: ["2026-04-04T14:00:00Z", "2026-10-03T14:30:00Z"])
    func denseSeriesConserveHalfHourDSTTransitions(stamp: String) throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Australia/Lord_Howe"))
        let start = try #require(ISO8601DateFormatter().date(from: stamp))
        let range = start...start.addingTimeInterval(5 * 3600)
        let events = (0..<20).map { index in
            TokenEvent(date: start.addingTimeInterval(Double(index) * 900), tool: .codex,
                       model: "gpt", input: index + 1, output: 0, total: index + 1)
        }
        let sparse = Aggregation.buckets(events: events, range: range, tools: [.codex], calendar: calendar)
        let dense = Aggregation.denseBuckets(from: sparse, range: range, tools: [.codex], calendar: calendar)
        let points = Aggregation.modelBuckets(
            events: events, range: range, tools: [.codex], topModels: ["gpt"], calendar: calendar)
        let models = Aggregation.denseModelPoints(from: points, range: range, models: ["gpt"], calendar: calendar)
        let cumulative = Aggregation.denseCumulative(from: sparse, range: range, calendar: calendar)
        #expect(dense.reduce(0) { $0 + $1.tokens } == 210)
        #expect(models.reduce(0) { $0 + $1.tokens } == 210)
        #expect(cumulative.last?.tokens == 210)
        #expect(Set(dense.map(\.date)).count == dense.count)
        #expect(Set(sparse.map(\.date)).isSubset(of: Set(dense.map(\.date))))
    }

}

/// Eixo X de graficos de BARRA: ticks no INICIO do bloco do intervalo e rotulo
/// pelo intervalo — barra diaria rotula o DIA, nunca "12:00" (o meio-dia e o
/// centro geometrico da barra, nao uma marca de tempo). Linhas seguem com os
/// ticks por escala (o ponto esta no instante real).
extension AggregationTests {
    @Test func ticksDeBarraDiariaNoCentroDaBarra() {
        var calendario = Calendar(identifier: .gregorian)
        calendario.timeZone = TimeZone(secondsFromGMT: 0)!
        // Semana corredica comecando 15:00 (janela movel do preset).
        let inicio = calendario.date(from: DateComponents(year: 2026, month: 9, day: 25, hour: 15))!
        let fim = calendario.date(byAdding: .day, value: 7, to: inicio)!
        let ticks = Aggregation.barAxisTicks(for: inicio...fim, interval: .days1, calendar: calendario)
        #expect(!ticks.isEmpty)
        #expect(ticks.count <= 21)
        // Cada tick no CENTRO da propria barra: meio do dia do bloco.
        for tick in ticks {
            let hora = calendario.component(.hour, from: tick)
            #expect(hora == 12, "tick de barra diaria fora do centro: \(tick)")
            let rotulo = Aggregation.barAxisLabel(tick, interval: .days1, calendar: calendario)
            #expect(!rotulo.contains(":"), "rotulo de barra diaria com hora: \(rotulo)")
            // E o rotulo e o DIA DO BLOCO (dia do centro).
            #expect(
                rotulo == Aggregation.barAxisLabel(
                    tick.addingTimeInterval(-6 * 3600), interval: .days1, calendar: calendario),
                "rotulo nao e o dia do bloco")
        }
    }

    @Test func rotuloDeBarraHorariaTemHoraEMeiaNoiteAncoraDia() {
        var calendario = Calendar(identifier: .gregorian)
        calendario.timeZone = TimeZone(secondsFromGMT: 0)!
        let meioDia = calendario.date(from: DateComponents(year: 2026, month: 9, day: 25, hour: 12))!
        let meiaNoite = calendario.date(from: DateComponents(year: 2026, month: 9, day: 26, hour: 0))!
        #expect(Aggregation.barAxisLabel(meioDia, interval: .hours6, calendar: calendario) == "12:00")
        #expect(
            !Aggregation.barAxisLabel(meiaNoite, interval: .hours6, calendar: calendario).contains(":"),
            "meia-noite deveria ancorar o dia")
    }

    @Test func ticksDeBarraHorariaNoCentroDoBloco() {
        var calendario = Calendar(identifier: .gregorian)
        calendario.timeZone = TimeZone(secondsFromGMT: 0)!
        let inicio = calendario.date(from: DateComponents(year: 2026, month: 9, day: 25, hour: 14))!
        let fim = calendario.date(byAdding: .hour, value: 12, to: inicio)!
        let ticks = Aggregation.barAxisTicks(for: inicio...fim, interval: .hours6, calendar: calendario)
        #expect(!ticks.isEmpty)
        for tick in ticks {
            // Centro do bloco de 6 h: 3 h depois do inicio do bloco.
            let bloco = SampleInterval.hours6.floor(tick, calendar: calendario)
            let delta = tick.timeIntervalSince(bloco)
            #expect(abs(delta - 3 * 3600) < 1, "tick fora do centro do bloco: \(delta)")
            // Rotulo e a HORA DO INICIO do bloco (centro 15:00 do bloco
            // 12:00-18:00 rotula "12:00", nunca o instante do centro).
            let rotulo = Aggregation.barAxisLabel(tick, interval: .hours6, calendar: calendario)
            let horaEsperada = String(format: "%02d:00", calendario.component(.hour, from: bloco))
            if calendario.component(.hour, from: bloco) == 0 {
                #expect(!rotulo.contains(":"), "meia-noite deveria ancorar o dia")
            } else {
                #expect(rotulo == horaEsperada, "rotulo \(rotulo) != inicio do bloco \(horaEsperada)")
            }
        }
    }
}

/// Stride de rotulos do eixo de barra: TODOS os blocos tem a grade pontilhada
/// (barMinorGrid), os ROTULOS vem 1 a cada N pela largura — sem amontoar — e o
/// ULTIMO bloco sempre rotulado (o limite antigo de 20 cortava o fim do eixo
/// sem marcacao nenhuma).
extension AggregationTests {
    @Test func rotulosDeBarraEmStrideCobrindoOFim() {
        var calendario = Calendar(identifier: .gregorian)
        calendario.timeZone = TimeZone(secondsFromGMT: 0)!
        // 3 dias de barras de 1 h = 72 blocos; painel de ~900 pt cabe ~23
        // rotulos -> stride 4, ~19 rotulos.
        let inicio = calendario.date(from: DateComponents(year: 2026, month: 9, day: 25))!
        let fim = calendario.date(byAdding: .day, value: 3, to: inicio)!
        let grade = Aggregation.barMinorGrid(for: inicio...fim, interval: .hours1, calendar: calendario)
        #expect(grade.count == 72, "grade menor sem todos os blocos: \(grade.count)")

        let rotulos = Aggregation.barAxisTicks(
            for: inicio...fim, interval: .hours1, calendar: calendario, larguraRotulos: 900)
        #expect(rotulos.count <= 23, "rotulos alem do que cabe: \(rotulos.count)")
        #expect(rotulos.count >= 15, "stride largo demais: \(rotulos.count)")
        // Ultimo rotulo = centro do ULTIMO bloco (cobertura ate o fim).
        let ultimoCentro = grade.last
        #expect(rotulos.last == ultimoCentro, "fim do eixo sem rotulo")
        // Rotulos em centros de bloco (meio da barra), nunca em inicio.
        for rotulo in rotulos {
            let delta = rotulo.timeIntervalSince(SampleInterval.hours1.floor(rotulo, calendar: calendario))
            #expect(abs(delta - 1800) < 1, "rotulo fora do centro da barra")
        }
    }

    @Test func poucosBlocosRotulamTodos() {
        var calendario = Calendar(identifier: .gregorian)
        calendario.timeZone = TimeZone(secondsFromGMT: 0)!
        // Semana com barras diarias: 7 blocos cabem inteiros, sem stride.
        let inicio = calendario.date(from: DateComponents(year: 2026, month: 9, day: 25))!
        let fim = calendario.date(byAdding: .day, value: 7, to: inicio)!
        let rotulos = Aggregation.barAxisTicks(
            for: inicio...fim, interval: .days1, calendar: calendario, larguraRotulos: 900)
        #expect(rotulos.count == 7, "semana diaria deveria rotular tudo: \(rotulos.count)")
    }
}

extension AggregationTests {
    /// Fracao de posicao dos rotulos: 0 no inicio do dominio, 1 no fim — a
    /// linha propria (BarLabelRow) posiciona o CENTRO do texto nessa fracao
    /// da largura do plot, no pixel exato do centro da barra.
    @Test func fracoesDeRotuloCobremODominio() {
        var calendario = Calendar(identifier: .gregorian)
        calendario.timeZone = TimeZone(secondsFromGMT: 0)!
        let inicio = calendario.date(from: DateComponents(year: 2026, month: 9, day: 25))!
        let fim = calendario.date(byAdding: .day, value: 8, to: inicio)!
        let ticks = Aggregation.barAxisTicks(
            for: inicio...fim, interval: .days1, calendar: calendario, larguraRotulos: 900)
        let fracoes = Aggregation.labelFractions(ticks: ticks, domain: inicio...fim)
        #expect(fracoes.count == ticks.count)
        #expect(fracoes.first == 0.5 / 8, "primeiro rotulo fora do centro do primeiro bloco")
        #expect(abs(fracoes.last! - 7.5 / 8) < 0.001, "ultimo rotulo fora do centro do ultimo bloco")
        for par in zip(fracoes, fracoes.dropFirst()) {
            #expect(par.1 > par.0, "fracoes nao monotonicas")
        }
    }
}

extension AggregationTests {
    /// Bloco horario em periodo MULTI-DIA mostra dia+hora (a hora sozinha nao
    /// diz o dia); no periodo de 1 dia so a hora; meia-noite ancora o dia.
    @Test func rotuloDeBarraHorariaCarregaODiaEmMultiDia() {
        var calendario = Calendar(identifier: .gregorian)
        calendario.timeZone = TimeZone(secondsFromGMT: 0)!
        let inicio = calendario.date(from: DateComponents(year: 2026, month: 9, day: 25, hour: 15))!
        let fim = calendario.date(byAdding: .day, value: 7, to: inicio)!
        let semana = inicio...fim
        // Bloco no segundo dia: dia + hora.
        let dia2 = calendario.date(from: DateComponents(year: 2026, month: 9, day: 26, hour: 12))!
        #expect(
            Aggregation.barAxisLabel(dia2, interval: .hours6, calendar: calendario, range: semana)
                == "26/09 12:00",
            "hora sem o dia em periodo multi-dia")
        // Bloco no PRIMEIRO dia do periodo: so a hora.
        let dia1 = calendario.date(from: DateComponents(year: 2026, month: 9, day: 25, hour: 18))!
        #expect(
            Aggregation.barAxisLabel(dia1, interval: .hours6, calendar: calendario, range: semana)
                == "18:00",
            "primeiro dia com dia redundante")
        // Sem range (chamada legada): so a hora.
        #expect(
            Aggregation.barAxisLabel(dia2, interval: .hours6, calendar: calendario) == "12:00")
        // Periodo de 1 dia: so a hora em qualquer bloco.
        let umDia = inicio...calendario.date(byAdding: .hour, value: 20, to: inicio)!
        #expect(
            Aggregation.barAxisLabel(dia1, interval: .hours6, calendar: calendario, range: umDia)
                == "18:00")
    }
}

extension AggregationTests {
    /// O eixo de LINHA passou a desenhar os proprios rotulos (o `AxisValueLabel`
    /// do Charts ancora pela esquerda no tick), entao o Charts nao faz mais a
    /// contencao de colisao dele: o stride pela largura e o que impede os dias
    /// de encavalarem em periodo longo com painel estreito. O ULTIMO tick
    /// sempre fica rotulado (cobre o fim do periodo).
    @Test func labelsInStrideCortaPelaLarguraSemPerderOFim() {
        var calendario = Calendar(identifier: .gregorian)
        calendario.timeZone = TimeZone(secondsFromGMT: 0)!
        let inicio = calendario.date(from: DateComponents(year: 2026, month: 9, day: 1))!
        let ticks = (0..<14).map { inicio.addingTimeInterval(Double($0) * 86400) }

        // Largura de sobra: nada e cortado.
        #expect(Aggregation.labelsInStride(ticks, larguraRotulos: 1_400) == ticks)

        // Largura apertada (60 pt / 38 pt por rotulo = 2 no maximo, mais o
        // ultimo, que sempre entra).
        let apertado = Aggregation.labelsInStride(ticks, larguraRotulos: 60)
        #expect(apertado.count <= 3, "stride largo demais: \(apertado.count) de \(ticks.count)")
        #expect(apertado.first == ticks.first)
        #expect(apertado.last == ticks.last)

        // Lista curta (ou vazia) passa intacta.
        #expect(Aggregation.labelsInStride([inicio], larguraRotulos: 10) == [inicio])
        #expect(Aggregation.labelsInStride([], larguraRotulos: 1_400).isEmpty)
    }
}

extension AggregationTests {
    /// Automatico de LINHA: a linha liga ponto a ponto, entao o passo por
    /// DURACAO (um dia numa semana) desenhava 7 retas sem o formato do dia. A
    /// escada fina escolhe o passo mais fino que cabe na largura, e NUNCA devolve
    /// passo mais grosso que a regra por duracao (so pode ficar mais fino).
    @Test func automaticoDeLinhaUsaPassoFinoQueCabeNaLargura() {
        var calendario = Calendar(identifier: .gregorian)
        calendario.timeZone = TimeZone(secondsFromGMT: 0)!
        let inicio = calendario.date(from: DateComponents(year: 2026, month: 9, day: 28))!
        let largura = 1_360.0

        func passo(dias: Double) -> SampleInterval {
            SampleInterval.automaticoParaLinha(
                range: inicio...inicio.addingTimeInterval(dias * 86_400), largura: largura)
        }
        // Semana: de 6 em 6 h (nao mais um ponto por dia).
        #expect(passo(dias: 7) == .hours6, "semana saiu \(passo(dias: 7))")
        // Dois dias: de hora em hora (o formato do dia aparece).
        #expect(passo(dias: 2) == .hours1, "2 dias saiu \(passo(dias: 2))")
        #expect(passo(dias: 1) == .hours1)
        // Mes: de 12 em 12 h.
        #expect(passo(dias: 30) == .hours12, "mes saiu \(passo(dias: 30))")

        // Nunca MAIS GROSSO que a regra por duracao, em nenhuma janela.
        for dias in [1.0, 2, 5, 7, 14, 30, 90, 120, 182, 365, 730] {
            let janela = inicio...inicio.addingTimeInterval(dias * 86_400)
            let fino = SampleInterval.automaticoParaLinha(range: janela, largura: largura)
            let porDuracao = SampleInterval.automatic(for: janela)
            let ordem = SampleInterval.escadaLegivel
            let indiceFino = ordem.firstIndex(of: fino) ?? ordem.count
            let indiceDuracao = ordem.firstIndex(of: porDuracao) ?? ordem.count
            #expect(
                indiceFino <= indiceDuracao,
                "\(dias) dias: \(fino) e mais grosso que \(porDuracao)")
        }

        // Largura apertada nao pode escolher passo fininho demais.
        let apertado = SampleInterval.automaticoParaLinha(
            range: inicio...inicio.addingTimeInterval(7 * 86_400), largura: 200)
        #expect(apertado != .hours1, "painel estreito com passo de 1 h")
    }
}
