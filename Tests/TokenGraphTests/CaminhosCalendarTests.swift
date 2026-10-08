import Foundation
import Testing
@testable import TokenGraphCore

extension CaminhosDetectadosTests {
    // MARK: - Piso semanal

    /// O piso semanal ancora na SEGUNDA pelo proprio dia, para os sete dias da
    /// semana, e e idempotente. Com o inicio de semana do calendario (domingo),
    /// segunda a sabado caia no grupo da semana ANTERIOR.
    @Test func blocoSemanalAncoraNaSegundaNosSeteDias() throws {
        let calendario = Self.calendarioFixo
        let segunda = Self.data(2026, 3, 2)

        for deslocamento in 0..<7 {
            let dia = try #require(calendario.date(byAdding: .day, value: deslocamento, to: segunda))
            let piso = SampleInterval.weeks1.floor(dia, calendar: calendario)
            #expect(piso == segunda, "dia +\(deslocamento) caiu fora da segunda (\(piso))")
            #expect(
                SampleInterval.weeks1.floor(piso, calendar: calendario) == piso,
                "piso nao idempotente em +\(deslocamento)")
        }
    }

    /// A grade diaria do heatmap (periodo acima de 92 dias) tambem ancora na
    /// segunda com calendario de domingo: linha 0 = segunda, ultima = domingo.
    @Test func gradeDoHeatmapAncoraNaSegundaComCalendarioDeDomingo() throws {
        let calendario = Self.calendarioFixo
        let quarta = Self.data(2026, 3, 4)
        let range = quarta...Self.data(2026, 7, 1, hora: 12)
        #expect(Aggregation.granularity(for: range) == .day)
        let grade = Aggregation.heatmapCells(
            events: [Self.evento(quarta, tokens: 10)], range: range, tools: [.claude], calendar: calendario)
        let primeira = try #require(grade.cells.first)
        #expect(primeira.date == Self.data(2026, 3, 2))
        #expect(primeira.rowIndex == 0)
        for celula in grade.cells where celula.rowIndex == 0 {
            #expect(calendario.component(.weekday, from: celula.date) == 2, "linha 0 fora da segunda: \(celula.date)")
        }
        #expect(calendario.component(.weekday, from: try #require(grade.cells.last).date) == 1)
    }

    /// 2 e 4 semanas compartilham a MESMA grade de segunda-feira do bloco
    /// semanal e tambem sao idempotentes (1/2/3/4 semanas na mesma grade).
    @Test func blocoDeDuasEQuatroSemanasAgrupaIgualAoSemanal() throws {
        let calendario = Self.calendarioFixo
        let segunda = Self.data(2026, 3, 2)

        for intervalo in [SampleInterval.weeks2, .weeks4] {
            let base1 = intervalo.floor(Self.data(2026, 3, 2), calendar: calendario)
            let base2 = intervalo.floor(Self.data(2026, 3, 8), calendar: calendario)
            #expect(base1 == base2, "\(intervalo) separou dias da mesma grade")
            #expect(base1 == SampleInterval.weeks1.floor(base1, calendar: calendario))
            #expect(intervalo.floor(base1, calendar: calendario) == base1, "\(intervalo) nao idempotente")
            #expect(base1 <= segunda)
        }
    }

    // MARK: - Mapa de calor

    /// Celula FORA do periodo nao vira uso (caminho horario, que vale ate 92
    /// dias): o evento anterior ao inicio nao entra no maior valor nem no
    /// total, e um multi-dia nunca colapsa em uma linha so.
    @Test func celulaForaDoPeriodoNaoContaUso() {
        let calendario = Self.calendarioFixo
        let fora = Self.data(2026, 3, 2)
        let dentro = Self.data(2026, 3, 4)
        let resultado = Aggregation.heatmapCells(
            events: [Self.evento(fora, tokens: 999), Self.evento(dentro, tokens: 100)],
            range: dentro...Self.data(2026, 3, 9),
            tools: [.claude],
            calendar: calendario)

        #expect(resultado.max == 100, "evento fora do periodo entrou no maior valor")
        #expect(resultado.cells.allSatisfy { $0.tokens < 999 }, "evento fora do periodo contou uso")
        #expect(resultado.rows >= 2, "multi-dia virou uma linha so")
    }

    /// Acima de 92 dias a grade e de DIAS (7 linhas de dia da semana): comeca na
    /// segunda, termina no domingo da ultima semana. O dia fora do periodo sai
    /// com o sentinela -1 (zona invisivel) e o dia SEM uso dentro do periodo sai
    /// com 0 (celula neutra, que continua desenhada): confundir os dois abre
    /// buraco na grade ou pinta de uso o que nao e do periodo.
    @Test func gradeDiariaAlinhaNaSegundaETerminaNoDomingo() throws {
        let calendario = Self.calendarioFixo
        let inicio = Self.data(2026, 3, 4)          // quarta
        let fim = Self.data(2026, 7, 15)            // quarta, 133 dias depois
        let resultado = Aggregation.heatmapCells(
            events: [Self.evento(Self.data(2026, 3, 2), tokens: 999), Self.evento(inicio, tokens: 42)],
            range: inicio...fim,
            tools: [.claude],
            calendar: calendario)

        let primeira = try #require(resultado.cells.first)
        let ultima = try #require(resultado.cells.last)
        #expect(resultado.rows == 7, "grade de dias nao tem 7 linhas")
        #expect(primeira.rowIndex == 0 && primeira.date == Self.data(2026, 3, 2), "grade nao comeca na segunda")
        #expect(calendario.component(.weekday, from: ultima.date) == 1, "grade nao termina no domingo")

        let dias = try #require(calendario.dateComponents([.day], from: primeira.date, to: ultima.date).day)
        #expect(dias % 7 == 6, "ultima celula nao fecha a semana")
        #expect(resultado.columns == dias / 7 + 1)

        func celula(_ dia: Date) -> HeatmapCell? {
            resultado.cells.first { calendario.isDate($0.date, inSameDayAs: dia) }
        }
        #expect(celula(Self.data(2026, 3, 2))?.tokens == -1, "dia fora do periodo nao foi marcado como invisivel")
        #expect(celula(Self.data(2026, 3, 5))?.tokens == 0, "dia sem uso dentro do periodo virou zona fora do periodo")
        #expect(celula(inicio)?.tokens == 42)
        #expect(resultado.max == 42, "evento fora do periodo entrou no maior valor")
    }

    // MARK: - Preferencias

    /// Enum desconhecido e inteiro fora da faixa nao derrubam o arquivo inteiro:
    /// o heatmapHoverTop e limitado a 0...8 e o campo ausente volta ao padrao 3.
    @Test func preferenciasToleramValoresForaDaFaixa() throws {
        func decodificar(_ mudancas: [String: Any], remover: String? = nil) throws -> AppSettings {
            var objeto = try #require(
                try JSONSerialization.jsonObject(with: JSONEncoder().encode(AppSettings()))
                    as? [String: Any])
            for (chave, valor) in mudancas { objeto[chave] = valor }
            if let remover { objeto.removeValue(forKey: remover) }
            let data = try JSONSerialization.data(withJSONObject: objeto)
            return try JSONDecoder().decode(AppSettings.self, from: data)
        }

        #expect(try decodificar(["heatmapHoverTop": 99]).heatmapHoverTop == 8)
        #expect(try decodificar(["heatmapHoverTop": -5]).heatmapHoverTop == 0)
        #expect(try decodificar([:], remover: "heatmapHoverTop").heatmapHoverTop == 3)
        #expect(try decodificar(["heatmapHoverTop": 4]).heatmapHoverTop == 4)

        // Um valor desconhecido de enum nao pode resetar as preferencias: o
        // campo volta ao padrao e o resto do arquivo e lido.
        let tolerante = try decodificar(["theme": "temaQueNaoExiste", "modelSort": "ordemInvalida"])
        #expect(tolerante.theme == AppSettings().theme)
        #expect(tolerante.modelSort == AppSettings().modelSort)
    }
}
