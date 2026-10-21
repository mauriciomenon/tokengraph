import Foundation
import Testing
@testable import TokenGraphCore

/// Cartao "Mais usados" do mapa de calor: ao lado ou abaixo da grade.
struct HeatmapLegendaTests {
    /// 3 meses (92 colunas de dia) nao cabem ao lado da legenda num painel de
    /// ~1.100 pt: a legenda desce e a grade usa a largura toda, onde cabe.
    @Test func gradeDeTresMesesSoCabeComALegendaEmbaixo() {
        let painel = 1_100.0
        let aoLado = painel - HeatmapLayout.labelWidth - 6 - 250
        // Na tela nada muda: 6 meses (27 semanas) e 30 dias (31 colunas) ficam ao
        // lado; 3 meses no PNG (1.068 pt ao lado) desce em vez de espremer.
        #expect(HeatmapLayout.fitsBeside(columns: 27, width: aoLado))
        #expect(HeatmapLayout.fitsBeside(columns: 31, width: aoLado))
        #expect(!HeatmapLayout.fitsBeside(columns: 92, width: 1_068))
        #expect(!HeatmapLayout.fitsBeside(columns: 92, width: aoLado))
    }
}
