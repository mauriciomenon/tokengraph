import Foundation
import Testing
@testable import TokenGraphCore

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
            evento(data(3, 5, hora: 7), modelo: "gama", tokens: 30, tool: .codex)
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
        let fusoHorario = TimeZone(secondsFromGMT: 0)!
        var cal = calendario; cal.timeZone = fusoHorario
        func intervalo(_ dias: Int) -> ClosedRange<Date> {
            let fim = cal.date(from: DateComponents(year: 2026, month: 10, day: 2, hour: 12))!
            let inicio = cal.date(byAdding: .day, value: -dias, to: fim)!
            return inicio...fim
        }

        // 1 dia x 1 hora: 24 colunas cabem em 52 — o escolhido vale.
        #expect(Aggregation.heatmapColumnHours(for: intervalo(1), maxColumns: 52, calendar: cal,
            escolhido: .hours1) == 1)
        // 9 dias x 1 hora = 216 colunas: nao cabe; engrossa ate caber (6 h).
        #expect(Aggregation.heatmapColumnHours(for: intervalo(9), maxColumns: 52, calendar: cal,
            escolhido: .hours1) == 6)
        // 9 dias x 6 horas = 36 colunas: cabe, fica 6.
        #expect(Aggregation.heatmapColumnHours(for: intervalo(9), maxColumns: 52, calendar: cal,
            escolhido: .hours6) == 6)
        // 30 dias x 12 h = 60 > 52: engrossa para 24 (30 colunas).
        #expect(Aggregation.heatmapColumnHours(for: intervalo(30), maxColumns: 52, calendar: cal,
            escolhido: .hours12) == 24)
        // 1 dia escolhido (coluna de 24 h): 30 dias = 30 colunas, cabe.
        #expect(Aggregation.heatmapColumnHours(for: intervalo(30), maxColumns: 52, calendar: cal,
            escolhido: .days1) == 24)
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
