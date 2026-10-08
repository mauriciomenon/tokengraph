import Foundation
import Testing
@testable import TokenGraphCore

extension GuardaDePoliticaTests {
    /// Falha se as barras agrupadas voltarem ao `position(by:)` do Charts: ele
    /// espreme os grupos na faixa e vizinhos se sobrepunham; o layout manual
    /// (`groupedBarLayout`: vao pequeno dentro, separacao entre grupos) e a
    /// regra. E falta eixo discreto nos verticais.
    @Test func barrasAgrupadasComLayoutManualDoGrupo() {
        let tempos = Self.sourceText("Sources/TokenGraph/TimeCharts.swift")
        #expect(tempos.contains("Aggregation.groupedBarLayout("), "barras agrupadas sem o layout de grupo")
        #expect(
            tempos.contains("width: .fixed(layoutAgrupado.largura)"),
            "largura da barra agrupada fora do layout de grupo")
        // Proibido o position do TOOL (barra agrupada); o do SEGMENTO e o
        // empilhado em log, lado a lado, que e legitimo.
        #expect(
            !tempos.contains("position(by: .value(\"Ferramenta\", tool.title)"),
            "barra agrupada voltou ao position do Charts")
        let verticais = Self.sourceText("Sources/TokenGraph/VerticalCharts.swift")
        #expect(
            verticais.components(separatedBy: "PeopleYAxis(discreto: true)").count - 1 == 2,
            "eixo Y discreto faltando em algum vertical")
    }

    /// Falha se algum grafico temporal voltar a decidir o intervalo sozinho:
    /// a decisao e do PANEL (`PanelCard.intervaloEfetivo`, mesma conta da
    /// legenda "Cada barra cobre X"), repassada aos charts. Cada um decidir
    /// por si era como a legenda divergia do desenho e o empilhado ficava
    /// fora da escada de legibilidade.
    @Test func intervaloDoPainelEUmaDecisaoSo() {
        let painel = Self.sourceText("Sources/TokenGraph/PanelCard.swift")
        #expect(painel.contains("var intervaloEfetivo: SampleInterval"),
            "painei sem decisao unica de intervalo")
        #expect(painel.contains("let intervalo = intervaloEfetivo"), "legenda sem o intervalo efetivo")
        #expect(!painel.contains("let intervalo = panel.bucketInterval ?? SampleInterval.automatic(for: panelRange)"),
            "legenda usa o escolhido cru")
        #expect(painel.contains("intervaloEfetivo: intervaloEfetivo"), "corpo do painel nao repassa o intervalo")
        // Os graficos recebem o intervalo OBRIGATORIO (sem opcional, sem
        // fallback local): o PanelChartBody resolve uma vez para todos.
        for nome in ["TimeCharts.swift", "ModelCharts.swift"] {
            let texto = Self.sourceText("Sources/TokenGraph/\(nome)")
            #expect(texto.contains("var intervalo: SampleInterval\n"), "\(nome) sem o intervalo do painel")
            #expect(texto.contains("var barInterval: SampleInterval\n"), "\(nome) empilhado sem o intervalo")
            #expect(!texto.contains("intervaloEfetivo"), "\(nome) voltou a decidir o intervalo sozinho")
            #expect(!texto.contains("panel.bucketInterval"), "\(nome) le o seletor cru do painel")
        }
        // O mapa de calor segue o MESMO seletor: uma coisa define o painel.
        let heat = Self.sourceText("Sources/TokenGraph/HeatmapView.swift")
        #expect(heat.contains("var intervalo: SampleInterval?"), "heatmap sem o intervalo do painel")
        #expect(heat.contains("escolhido: intervalo"), "grade do heatmap ignora o intervalo escolhido")
        #expect(
            heat.contains("maxColumns: maxColumns, intervalo: intervalo)"),
            "grade do heatmap sem o intervalo na chamada do store")
        let picker = Self.sourceText("Sources/TokenGraph/PanelCard.swift")
        #expect(picker.contains("panel.kind == .heatmap"), "seletor de intervalo escondido no heatmap")
        conferirIntervaloDosGraficos(picker: picker)
    }

    private func conferirIntervaloDosGraficos(picker: String) {
        // DOIS chartOverlay no mesmo chart se SOBRESCREVEM (o ultimo ganha):
        // nos 3 charts de barra, o modifier ChartTimeAxis (rotulos) vem
        // DEPOIS do TimeHoverOverlay no encadeamento. Verificacao SEMANTICA
        // por captura de tela na rodada 0.144; aqui so garante a existencia.
        for nome in ["TimeCharts.swift", "ModelCharts.swift"] {
            let texto = Self.sourceText("Sources/TokenGraph/\(nome)").filter { !$0.isWhitespace }
            #expect(texto.contains("modifier(TimeHoverOverlay"), "\(nome) sem hover")
            #expect(texto.contains("modifier(ChartTimeAxis"), "\(nome) sem eixo")
        }
        // Regras por tipo (heatmap nil, linha na escada fina, piso do grupo)
        // ficam em SampleInterval.efetivo, com teste de comportamento.
        #expect(picker.contains("SampleInterval.efetivo("), "painel decide intervalo fora da conta unica")
    }

    /// Falha se o desempate de cor voltar a rodar sobre o conjunto visivel do
    /// painel (o mesmo tool mudava de cor entre superficies) ou se a variante
    /// voltar a entrar sem colisao (listas grandes empurravam variantes em
    /// ferramentas tardias com tom unico).
    @Test func corDaFerramentaECanonicaComLimiarDeColisao() {
        let palette = Self.sourceText("Sources/TokenGraphCore/Palette.swift")
        #expect(palette.contains("canonicalToolHexes(settings:"), "desempate fora da ordem canonica")
        #expect(palette.contains("nearestDistance(base, to: used) < limiarColisaoHex"),
            "variante sem limiar de colisao")
        #expect(!palette.contains("let allowPink = position >="), "rosa posicional de volta nas ferramentas")
    }

    /// Falha se o swatch "Cor por ferramenta" voltar a calcular a cor sobre
    /// OUTRA lista que nao a desenhada (ferramentas com dados em ordem
    /// alfabetica, modo brand, como na sidebar e nos graficos): a variante por
    /// posicao depende do conjunto e da ordem, e swatch e grafico divergiam.
    @Test func swatchDaCorUsaAsMesmasEntradasDoGrafico() {
        let settings = Self.sourceText("Sources/TokenGraph/SettingsViews.swift")
        #expect(settings.contains("for: store.sidebarTools(range: store.range), mode: .brand"),
            "swatch nao usa as ferramentas com dados no modo brand")
        // Ordem e conjunto da cor so em Palette.toolColors: nenhuma tela resolve por conta propria.
        for (nome, texto) in Self.fontes() where nome != "PaletteTools.swift" {
            #expect(!texto.contains("distinctSeriesColors("), "\(nome) resolve cor de ferramenta fora da regra unica")
        }
    }

    /// Falha se alguma tela voltar a ligar direto um ajuste que entra no
    /// desfazer: o mesmo campo editado por fora de `perform` nao volta no
    /// desfazer, enquanto o botao irmao em outra tela volta.
    @Test func ajustesDoDesfazerSoPorPerform() {
        let campos = ["toolSort", "modelSort", "modelBarLimit", "toolVisibleCount", "modelVisibleCount",
                      "skillVisibleCount"]
        for (nome, texto) in Self.fontes() {
            for campo in campos {
                #expect(!texto.contains("$store.settings.\(campo)"), "\(nome) liga \(campo) fora de perform")
            }
        }
    }

    /// Falha se um hover voltar a guardar COPIA do dado (o cartao mostrava numeros
    /// velhos apos a recarga, e cada entrada nova da grade pedia mais um onChange
    /// de limpeza). Hover guarda a identidade e resolve no dado atual.
    @Test func hoverGuardaIdentidadeNaoCopia() {
        for (nome, texto) in Self.fontes() {
            #expect(!texto.contains("@State private var hoveredCell: HeatmapCell"), "\(nome) guarda copia da celula")
        }
    }

    /// Falha se um grafico de serie voltar a montar o proprio cartao de hover
    /// (eram tres, com ordem, % e TOTAL diferentes).
    @Test func cartaoDeHoverUnico() {
        let usos = Self.fontes().map { $0.texto.components(separatedBy: "SeriesHoverCard(").count - 1 }
            .reduce(0, +)
        #expect(usos >= 3, "ferramenta, linha por modelo e empilhado por modelo usam SeriesHoverCard")
        for (nome, texto) in Self.fontes() where nome != "ChartSupport.swift" {
            #expect(!texto.contains("TokenFormat.percent(point.tokens"), "\(nome) monta cartao de hover proprio")
        }
    }
}
