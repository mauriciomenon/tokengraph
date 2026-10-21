import Foundation
import Testing
@testable import TokenGraphCore

/// Achados da revisao externa das versoes 0.223 a 0.227.
struct RevisaoExterna0227Tests {
    private var calendario: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    /// O titulo provisorio da 0.224 vira "Modelos mais utilizados" ao carregar e
    /// a troca vai para o layout gravado na mesma abertura; titulo proprio fica.
    @Test @MainActor func painelSalvoComTituloProvisorioPassaAModelosMaisUtilizados() {
        var settings = AppSettings()
        settings.panelLayout = PanelLayout(
            panels: [
                ChartPanel(title: "Modelo líder por intervalo", kind: .leaderModel, tools: [], colorMode: .brand),
                ChartPanel(title: "Meu gráfico", kind: .line, tools: [], colorMode: .brand)
            ],
            closedPanels: [], knownAvailableTools: [])
        let store = UsageStore(settings: settings, installedTools: [])
        #expect(store.panels[0].title == "Modelos mais utilizados")
        #expect(store.settings.panelLayout?.panels[0].title == "Modelos mais utilizados")
        #expect(store.panels[1].title == "Meu gráfico")
    }

    @Test func tetoDoEixoTemDezPorCentoDeRespiro() {
        #expect(abs(Aggregation.chartTop(100, log: false) - 110) < 0.0001)
        #expect(abs(Aggregation.chartTop(100, log: true) - 110) < 0.0001)
        #expect(Aggregation.chartTop(1, log: true) == 10)
    }

    /// Periodo corrente vale pelo periodo inteiro: semana atual numa segunda
    /// continua por dia, mes atual no dia 5 por semana, ano em janeiro em 4 semanas.
    @Test func padraoDoLiderSegueOPeriodoCorrente() {
        let inicio = Date(timeIntervalSince1970: 1_800_000_000)
        let poucasHoras = inicio...inicio.addingTimeInterval(6 * 3600)
        #expect(SampleInterval.leaderDefault(for: poucasHoras, preset: .currentWeek) == .days1)
        #expect(SampleInterval.leaderDefault(for: poucasHoras, preset: .currentMonth) == .weeks1)
        #expect(SampleInterval.leaderDefault(for: poucasHoras, preset: .currentYear) == .weeks4)
        #expect(SampleInterval.leaderDefault(for: poucasHoras, preset: .today) == .hours4)
        #expect(SampleInterval.leaderDefault(for: poucasHoras, preset: .threeMonths) == .weeks2)
        // Personalizado segue a duracao.
        #expect(SampleInterval.leaderDefault(for: poucasHoras, preset: .custom) == .hours4)
        #expect(SampleInterval.efetivo(
            kind: .leaderModel, escolhido: nil, range: poucasHoras, preset: .currentWeek,
            larguraContainer: 1_200, ferramentasPorBloco: 1) == .days1)
    }

    @Test func blocoDeQuatroHorasComecaNoMultiploDeQuatro() throws {
        let calendar = calendario
        func dia(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date? {
            calendar.date(from: DateComponents(year: 2026, month: 10, day: day, hour: hour, minute: minute))
        }
        let data = try #require(dia(20, 15, 37))
        let piso = SampleInterval.hours4.floor(data, calendar: calendar)
        #expect(piso == dia(20, 12))
        #expect(SampleInterval.hours4.next(after: piso, calendar: calendar) == dia(20, 16))
        let tarde = SampleInterval.hours4.floor(try #require(dia(20, 21)), calendar: calendar)
        #expect(SampleInterval.hours4.next(after: tarde, calendar: calendar) == dia(21, 0))
    }

    /// O lider sai de TODOS os modelos: um modelo fora do top N do periodo
    /// vence o bloco em que foi o mais usado.
    @MainActor
    @Test func liderConsideraModelosForaDoTopDoPeriodo() {
        let inicio = Date(timeIntervalSince1970: 1_800_000_000)
        func evento(_ segundos: Double, _ modelo: String, _ tokens: Int) -> TokenEvent {
            TokenEvent(
                date: inicio.addingTimeInterval(segundos), tool: .codex, model: modelo,
                input: tokens, output: 0, total: tokens)
        }
        // 13 modelos grandes no primeiro bloco empurram "pequeno" para fora do top 12.
        var eventos = (0..<13).map { evento(60, "grande-\($0)", 100) }
        eventos.append(evento(5 * 3600, "pequeno", 90))
        eventos.append(evento(5 * 3600 + 60, "grande-0", 1))
        let store = UsageStore(settings: AppSettings())
        store.events = eventos
        let range = inicio...inicio.addingTimeInterval(8 * 3600)
        let lideres = Aggregation.leaderPerBucket(
            store.allModelBuckets(range: range, tools: [.codex], interval: .hours4))
        #expect(lideres.contains { $0.model == "pequeno" && $0.tokens == 90 })
    }
}
