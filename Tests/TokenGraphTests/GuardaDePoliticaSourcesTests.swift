import Foundation
import Testing
@testable import TokenGraphCore

extension GuardaDePoliticaTests {
    /// Falha se um rotulo "Visível:" puder ser espremido: sem `.fixedSize()` o
    /// cabecalho apertado quebrava o texto em uma letra por linha.
    @Test func rotuloVisivelNuncaEspremido() {
        for arquivo in ["ChartSupport.swift", "SidebarSections.swift"] {
            let texto = Self.sourceText("Sources/TokenGraph/\(arquivo)")
            guard let inicio = texto.range(of: "Text(\"Visível:\")") else {
                Issue.record("\(arquivo) sem o rotulo Visível:")
                continue
            }
            let trecho = texto[inicio.upperBound...].prefix(400)
            #expect(trecho.contains(".fixedSize()"), "\(arquivo): rotulo Visível: sem fixedSize")
        }
    }

    /// Falha se a legenda inferior voltar a usar estilo hierarquico
    /// (`.secondary`/`.primary`): dentro de `chartLegend` o estilo hierarquico
    /// herda a cor de destaque do proprio Charts e o texto sai azul apagado,
    /// ilegivel, em todos os temas. So cor CONCRETA (`theme.text`).
    @Test func legendaInferiorUsaCorConcretaDoTema() {
        let support = Self.sourceText("Sources/TokenGraph/ChartSupport.swift")
        // Confere DENTRO do corpo do ChartZeroLegend, nao no arquivo inteiro.
        let corpo: Substring
        if let faixa = support.range(of: "struct ChartZeroLegend") {
            corpo = support[faixa.upperBound...]
        } else {
            corpo = support[...]
        }
        let bloco: String
        if let fim = corpo.range(of: "struct ") {
            bloco = String(corpo[..<fim.lowerBound])
        } else {
            bloco = String(corpo)
        }
        #expect(bloco.contains("foregroundStyle(theme.text)"), "ChartZeroLegend sem a cor do tema")
        #expect(!bloco.contains(".foregroundStyle(.secondary)"), "ChartZeroLegend com estilo hierarquico")
        let legendas = Self.sourceText("Sources/TokenGraph/ChartLegends.swift")
        #expect(legendas.contains("ChartZeroLegend(entries: entries, theme: theme,"), "PanelChartLegend sem o tema")
        for nome in ["TimeCharts.swift", "ModelCharts.swift", "StackedToolChart.swift", "StackedModelChart.swift"] {
            let texto = Self.sourceText("Sources/TokenGraph/\(nome)")
            // `tema`: o do PNG quando exportado (ambiente), senao o dos Ajustes.
            #expect(texto.contains("entries: legendEntries, theme: tema"), "\(nome) nao passa o tema")
            #expect(texto.contains("temaDoGrafico ?? store.settings.theme"), "\(nome) ignora o tema do PNG")
        }
        // Os outros usos de ChartZeroLegend sao proibidos (sem tema = default escuro).
        for (nome, texto) in Self.fontes() where nome != "ChartSupport.swift" {
            for padrao in ["ChartZeroLegend(entries: legendEntries)"] {
                #expect(!texto.contains(padrao), "\(nome) usa ChartZeroLegend sem o tema")
            }
        }
    }

    /// Falha se o export voltar a reservar ZERO para a coluna do cartao de
    /// insights: a grade ocupava a largura toda, o cartao ficava numa tira de
    /// poucos pontos e as pontas da grade saiam cortadas no PNG.
    @Test func exportReservaALarguraDoCartao() {
        let view = Self.sourceText("Sources/TokenGraph/HeatmapView.swift")
        #expect(view.contains("let larguraLegenda: CGFloat = 250"), "export sem a coluna do cartao reservada")
        #expect(!view.contains("isExport ? 0 : 250"), "export reservando zero para o cartao")
    }

    /// Falha se a grade do heatmap voltar a usar a rampa CRUA do tema: no modo
    /// de cor padrao (brand) com mais de uma ferramenta, o primeiro degrau da
    /// rampa do tema e a cor do cartao em 10 temas escuros, e "pouco uso" fica
    /// identico a "nenhum uso" (a grade parece sem quadrados).
    @Test func heatmapNuncaUsaARampaCruaDoTema() {
        let view = Self.sourceText("Sources/TokenGraph/HeatmapView.swift")
        #expect(view.contains("Palette.heatmapDisplaySteps("), "grade do heatmap sem o afastamento do painel")
        #expect(!view.contains("Palette.heatmapSteps("), "grade do heatmap usa a rampa crua do tema")
    }

    /// Falha se o export voltar a depender de `preferredColorScheme` (o
    /// `ImageRenderer` nao tem cena: a preferencia e ignorada e o PNG saia com o
    /// esquema claro sobre fundo escuro) ou se as duas molduras voltarem (o
    /// conteudo passava da moldura e as bordas saiam cortadas).
    @Test func exportFixaOEsquemaNoAmbiente() {
                // Quem RENDERIZA fixa o esquema no ambiente e usa a largura unica.
        // PNG de painel, Exportar todos e o lote renderizam por `ExportAllCharts.png` (0.239).
        let render = Self.sourceText("Sources/TokenGraph/ExportAllCharts.swift")
        #expect(render.contains("environment(\\.colorScheme"), "render nao fixa o esquema")
        #expect(render.contains("ExportCanvas"), "render nao usa a largura unica do export")
        for nome in ["ExportAllCharts.swift", "ChartExportBatch.swift"] {
            let texto = Self.sourceText("Sources/TokenGraph/\(nome)")
            #expect(!texto.contains("preferredColorScheme"), "\(nome) usa preferencia que o render ignora")
            #expect(!texto.contains("frame(width: 1200)"), "\(nome) tem moldura propria")
        }
        #expect(
            Self.sourceText("Sources/TokenGraph/ChartExportBatch.swift").contains("ExportAllCharts.png("),
            "export em lote fora do render unico")
        // Quem MONTA o corpo do painel nao pode ter moldura, fundo nem esquema
        // proprios: era por ai que a largura duplicada (1200) e o fundo opaco no
        // modo transparente escapavam da guarda anterior.
        let painel = Self.sourceText("Sources/TokenGraph/PanelCard.swift")
        #expect(!painel.contains("frame(width: 1200)"), "corpo do painel com moldura propria")
        #expect(!painel.contains("preferredColorScheme"), "corpo do painel fixando esquema proprio")
        #expect(painel.contains("ExportMode"), "menu do painel sem as duas opcoes de export")
        #expect(!painel.contains("background(store.settings.theme.background)"), "corpo do painel pintando o fundo")
        // O corpo do PNG mora em PanelExport.swift desde a 0.234: mesma guarda.
        let corpo = Self.sourceText("Sources/TokenGraph/PanelExport.swift")
        #expect(!corpo.contains("frame(width: 1200)"), "corpo do PNG com moldura propria")
        #expect(!corpo.contains("preferredColorScheme"), "corpo do PNG fixando esquema proprio")
        #expect(!corpo.contains(".background("), "corpo do PNG pintando o fundo")
    }

    /// Falha se alguem usar `prefix(` com contador vindo do settings sem piso:
    /// contador negativo derrubava a sidebar em `prefix(-1)`.
    @Test func prefixoDeListaNuncaRecebeNumeroCru() {
        for (nome, texto) in Self.fontes() {
            guard nome == "SidebarSections.swift" || nome == "VerticalCharts.swift" else { continue }
            #expect(
                !texto.contains("prefix(store.settings."),
                "\(nome) usa prefix com o ajuste cru; passe por VisibleLimits/max(0,)")
        }
    }
}
