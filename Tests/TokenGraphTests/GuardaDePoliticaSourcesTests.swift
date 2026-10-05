import Foundation
import Testing
@testable import TokenGraphCore

extension GuardaDePoliticaTests {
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
        for nome in ["TimeCharts.swift", "ModelCharts.swift"] {
            let texto = Self.sourceText("Sources/TokenGraph/\(nome)")
            #expect(texto.contains("ChartZeroLegend(entries: legendEntries, theme:"), "\(nome) nao passa o tema")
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
        for nome in ["ChartExport.swift", "ChartExportBatch.swift"] {
            let texto = Self.sourceText("Sources/TokenGraph/\(nome)")
            #expect(texto.contains("environment(\\.colorScheme"), "\(nome) nao fixa o esquema do render")
            #expect(!texto.contains("preferredColorScheme"), "\(nome) usa preferencia que o render ignora")
            #expect(!texto.contains("frame(width: 1200)"), "\(nome) tem moldura propria")
            #expect(texto.contains("ExportCanvas"), "\(nome) nao usa a largura unica do export")
        }
        // Quem MONTA o corpo do painel nao pode ter moldura, fundo nem esquema
        // proprios: era por ai que a largura duplicada (1200) e o fundo opaco no
        // modo transparente escapavam da guarda anterior.
        let painel = Self.sourceText("Sources/TokenGraph/PanelCard.swift")
        #expect(!painel.contains("frame(width: 1200)"), "corpo do painel com moldura propria")
        #expect(!painel.contains("preferredColorScheme"), "corpo do painel fixando esquema proprio")
        #expect(painel.contains("ExportMode"), "menu do painel sem as duas opcoes de export")
        #expect(!painel.contains("background(store.settings.theme.background)"), "corpo do painel pintando o fundo")
    }

    /// Falha se o Cursor voltar a ser consultado na recarga automatica (o TTL de
    /// 300 s sempre vence o piso de 10 min do timer).
    @Test func cursorNaoEntraNaRecargaDeFundo() {
        let refresh = Self.sourceText("Sources/TokenGraphCore/UsageRefresh.swift")
        let texto = refresh
        #expect(texto.contains("if tool == .cursor, !force, !refreshRemote, cache != nil"))
        #expect(texto.contains("requiresFreshCursor: force || refreshRemote"))
    }

    /// Falha se o complemento das origens customizadas voltar a passar por
    /// `extraUsage` (que reune as raizes canonicas e dobrava o consumo).
    @Test func complementoDeOrigemCustomLeSoOsExtras() {
        let loaders = Self.sourceText("Sources/TokenGraphCore/UsageLoaders.swift")
        let texto = loaders
        #expect(!texto.contains("extraUsage(tool, customRoots: extras)"))
        // As extras vem do MESMO dedupe do carimbo (repetida, dentro ou acima de
        // uma raiz canonica nao entra); filtrar so por igualdade de caminho
        // duplicava a leitura de uma origem aninhada.
        #expect(texto.contains("UsageSources.extraRoots(for: tool, custom: roots)"))
        #expect(!texto.contains("!canonico.contains($0.resolvingSymlinksInPath().path)"))
        // O complemento le as extras e PULA as subarvores canonicas cobertas por
        // elas (origem que contem a raiz canonica): sem o pulo o mesmo arquivo
        // seria contado duas vezes.
        #expect(texto.contains("let cobertas = UsageSources.coveredSubroots(for: tool, custom: roots)"))
        #expect(texto.contains("tool, roots: extras, skipInside: cobertas)"))
    }

    /// Falha se alguem reintroduzir o case duplicado de ferramenta no catch-all
    /// (o compilador avisa, mas o codigo morto mascara a intencao).
    @Test func semCaseDeFerramentaDuplicado() {
        let loaders = Self.sourceText("Sources/TokenGraphCore/UsageLoaders.swift")
        let texto = loaders
        // No switch da coleta, .bito aparece UMA vez (loader por banco). Quando
        // aparecia tambem na lista do catch-all, o segundo case era codigo morto.
        #expect(texto.components(separatedBy: "case .bito").count - 1 == 1)
        #expect(!texto.contains(".windsurf, .amp, .bito:"))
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
