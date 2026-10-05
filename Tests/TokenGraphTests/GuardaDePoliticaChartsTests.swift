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
            verticais.components(separatedBy: "desiredCount: 6").count - 1 == 2,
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
        for nome in ["TimeCharts.swift", "ModelCharts.swift"] {
            let texto = Self.sourceText("Sources/TokenGraph/\(nome)")
            #expect(texto.contains("var intervaloEfetivo: SampleInterval?"),
                "\(nome) sem o parametro de intervalo do painel")
            #expect(!texto.contains("let intervalo = panel.bucketInterval ?? SampleInterval.automatic"),
                "\(nome) decide o intervalo sozinho no corpo")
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
        // Piso da barra agrupada vem do LAYOUT DO GRUPO (barra >= 5 pt com
        // vaos e ocupacao): o piso da barra nua deixava barras de ~3,7 pt.
        #expect(
            picker.contains("Aggregation.pisoEscadaAgrupada(ferramentas: porBloco)"),
            "piso da barra agrupada fora do layout do grupo")
        // Automatico do heatmap chega NIL (escada por largura); materializar em
        // .days1 fazia a semana padrao virar 7 colunas de dia.
        #expect(
            picker.contains("if panel.kind == .heatmap { return panel.bucketInterval }"),
            "heatmap recebe o automatico materializado em vez de nil")
        // Os empilhados HONRAM o intervalo do painel (declarar e ignorar era o
        // bug da legenda divergindo do desenho).
        for nome in ["TimeCharts.swift", "ModelCharts.swift"] {
            let texto = Self.sourceText("Sources/TokenGraph/\(nome)")
            #expect(
                texto.contains("if let intervaloEfetivo { return intervaloEfetivo }"),
                "\(nome) ignora o intervalo do painel")
        }
        // Linha NUNCA engrossa: a escada de LARGURA DE BARRA so no modo barra; o
        // ramo de linha usa a escada FINA de ponto (`automaticoParaLinha`), que
        // so pode ficar mais fina que a regra por duracao.
        let tempos = Self.sourceText("Sources/TokenGraph/TimeCharts.swift")
        #expect(
            tempos.contains("guard mark == .bar else {"),
            "fallback sem separar o ramo de linha do de barra")
        #expect(
            tempos.contains("SampleInterval.automaticoParaLinha("),
            "linha fallback com o passo por duracao (desenho anguloso)")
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
        #expect(settings.contains("store.sidebarTools(range: store.range).sorted"),
            "swatch nao usa as ferramentas com dados")
        #expect(settings.contains("mode: .brand"), "swatch fora do modo brand")
        #expect(!settings.contains("[min(\n indice"), "swatch indexa cor pela posicao da linha")
    }
}
