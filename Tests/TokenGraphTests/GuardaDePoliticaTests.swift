import Foundation
import Testing
@testable import TokenGraphCore

/// Guardas de politica: varrem o codigo-fonte atras dos padroes que ja causaram
/// defeito neste projeto. Cada teste diz, no comentario, qual mudanca de
/// producao o faz falhar — e foi conferido por mutacao (padrao reintroduzido de
/// proposito, teste reprovando, padrao removido).
struct GuardaDePoliticaTests {
    private static var raizDoRepositorio: URL {
        // Tests/TokenGraphTests/<arquivo> -> raiz
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private static func fontes() -> [(nome: String, texto: String)] {
        let pasta = raizDoRepositorio.appendingPathComponent("Sources")
        let enumerador = FileManager.default.enumerator(at: pasta, includingPropertiesForKeys: nil)
        var arquivos: [(String, String)] = []
        while let url = enumerador?.nextObject() as? URL {
            guard url.pathExtension == "swift" else { continue }
            guard let texto = try? String(contentsOf: url, encoding: .utf8) else { continue }
            arquivos.append((url.lastPathComponent, texto))
        }
        return arquivos
    }

    /// Falha se alguem voltar a cortar contador de itens direto no chamador em vez
    /// de usar `VisibleLimits` (foi o que deixou sidebar, cabecalho e menu com
    /// numeros diferentes).
    @Test func contadorDeItensSoVemDoVisibleLimits() {
        let proibido = [
            "min(store.settings.toolVisibleCount",
            "min(store.settings.modelVisibleCount",
            "store.settings.modelBarLimit, pinned",
            "limit: store.settings.toolVisibleCount",
        ]
        for (nome, texto) in Self.fontes() where nome != "VisibleLimits.swift" {
            for padrao in proibido {
                #expect(!texto.contains(padrao), "\(nome) corta o contador direto: \(padrao)")
            }
        }
    }

    /// Falha se o settings voltar a decodificar enum com `decode(T.self)` (um valor
    /// desconhecido derrubava o arquivo inteiro e resetava as preferencias).
    @Test func preferenciasDecodificamEnumComTolerancia() {
        let theme = try? String(
            contentsOf: Self.raizDoRepositorio.appendingPathComponent("Sources/TokenGraphCore/Theme.swift"),
            encoding: .utf8)
        let panel = try? String(
            contentsOf: Self.raizDoRepositorio.appendingPathComponent("Sources/TokenGraphCore/Models.swift"),
            encoding: .utf8)
        for texto in [theme, panel].compactMap({ $0 }) {
            for campo in ["AppTheme", "ColorMode", "ChartKind", "ToolSortMode"] {
                #expect(
                    !texto.contains("decode(\(campo).self, forKey: ."),
                    "campo \(campo) precisa passar pelo decode tolerante")
            }
        }
    }

    /// Falha se o bloco semanal voltar a usar o inicio de semana do CALENDARIO:
    /// com firstWeekday domingo, segunda a sabado caia no grupo anterior (piso nao
    /// idempotente).
    @Test func blocoSemanalNaoUsaInicioDeSemanaDoCalendario() {
        let models = try? String(
            contentsOf: Self.raizDoRepositorio.appendingPathComponent("Sources/TokenGraphCore/Models.swift"),
            encoding: .utf8)
        let texto = models ?? ""
        #expect(
            !texto.contains("case .weeks1:\n            return calendar.dateInterval(of: .weekOfYear"),
            "weeks1 precisa ancorar na segunda pelo proprio dia, nao pelo calendario")
        // Ancora unica (`Calendar.mondayStart`): piso semanal, grade do heatmap e
        // preset "Semana atual" leem a mesma regra (o deslocamento calculado no
        // meio do codigo voltava a divergir).
        #expect(texto.contains("func mondayStart(of date: Date) -> Date"))
        #expect(texto.contains("calendar.mondayStart(of: date)"))
        #expect(!texto.contains("dateInterval(of: .weekOfYear"))
    }

    /// Falha se o campo de titulo voltar a gravar no store a cada tecla.
    @Test func campoDeTituloNaoEscrevePorTecla() {
        let painel = try? String(
            contentsOf: Self.raizDoRepositorio.appendingPathComponent("Sources/TokenGraph/PanelCard.swift"),
            encoding: .utf8)
        let texto = painel ?? ""
        #expect(!texto.contains("TextField(\"Titulo\", text: Binding("))
        #expect(texto.contains("@State private var titleDraft"))
        #expect(texto.contains("private func commitTitle()"))
    }

    /// Falha se algum grafico temporal voltar a decidir o intervalo sozinho:
    /// a decisao e do PANEL (`PanelCard.intervaloEfetivo`, mesma conta da
    /// legenda "Cada barra cobre X"), repassada aos charts. Cada um decidir
    /// por si era como a legenda divergia do desenho e o empilhado ficava
    /// fora da escada de legibilidade.
    /// Falha se as barras agrupadas voltarem ao `position(by:)` do Charts: ele
    /// espreme os grupos na faixa e vizinhos se sobrepunham; o layout manual
    /// (`groupedBarLayout`: vao pequeno dentro, separacao entre grupos) e a
    /// regra. E falta eixo discreto nos verticais.
    /// Falha se o eixo X de grafico de BARRA voltar a rotular por escala de
    /// linha: barra diaria rotula o DIA (ticks no inicio do bloco), nunca o
    /// meio-dia do centro geometrico da barra. Linhas seguem com ticks por
    /// escala (o ponto esta no instante real).
    @Test func eixoDeBarraRotulaOBlocoNaoOCentro() {
        let tc = (try? String(
            contentsOf: Self.raizDoRepositorio.appendingPathComponent("Sources/TokenGraph/TimeCharts.swift"),
            encoding: .utf8)) ?? ""
        #expect(
            tc.contains("interval: mark == .bar ? intervalo : nil"),
            "SeriesChart sem o intervalo da barra no eixo")
        #expect(
            tc.contains("interval: barInterval"),
            "empilhado por ferramenta sem o intervalo no eixo")
        let mc = (try? String(
            contentsOf: Self.raizDoRepositorio.appendingPathComponent("Sources/TokenGraph/ModelCharts.swift"),
            encoding: .utf8)) ?? ""
        #expect(
            mc.contains("interval: barInterval"),
            "empilhado por modelo sem o intervalo no eixo (no dominio estendido)")
        let support = (try? String(
            contentsOf: Self.raizDoRepositorio.appendingPathComponent("Sources/TokenGraph/ChartSupport.swift"),
            encoding: .utf8)) ?? ""
        #expect(support.contains("barAxisTicks"), "modifier sem ticks de barra")
        #expect(support.contains("barMinorGrid"), "sem a grade menor pontilhada por bloco")
        // O inset do plot e MEDIDO pelo chartPlotStyle do proprio grafico:
        // dois chartPlotStyle se sobrescrevem e o plotWidth do chart parava de
        // ser medido (a linha de rotulos vagava).
        #expect(
            !support.contains(".chartPlotStyle"),
            "modifier com chartPlotStyle proprio (conflito)")

        // Rotulo pelo PROXY do framework (chartOverlay + position(forX:)):
        // pixel exato do centro da barra, na faixa do eixo. O AxisValueLabel
        // ancora pela ESQUERDA no tick e nunca centra; overlays dentro do plot
        // encavalavam no zero.
        #expect(
            support.contains(".chartOverlay { proxy in"),
            "rotulo de barra sem o proxy do framework")
        #expect(
            support.contains("proxy.position(forX: tick.data)"),
            "rotulo de barra sem a posicao exata do proxy")
        #expect(
            support.contains("Aggregation.labelsInStride("),
            "eixo de LINHA sem rotulos (o AxisValueLabel nativo ancora pela esquerda)")
        #expect(
            support.contains("Aggregation.axisLabel($0, range: range)"),
            "eixo de linha sem o rotulo pelo instante real")
        #expect(
            !support.contains("AxisValueLabel {\n                        if let date = value.as(Date.self)"),
            "AxisValueLabel nativo de volta no eixo X (deslocado meia largura para a direita)")
        #expect(
            !support.contains("AxisValueLabel(centered: true)"),
            "AxisValueLabel de volta (ancora pela esquerda)")
        #expect(
            !support.contains("struct BarLabelRow"),
            "overlay custom de rotulo de volta")
        #expect(
            support.components(separatedBy: "AxisTick()").count - 1 >= 1,
            "eixo X sem tick visivel")
    }

    /// Falha se o rotulo de barra voltar a usar `position(forX:)` CRU: o proxy
    /// devolve a posicao DENTRO da area de plotagem (mesma convencao do hover,
    /// que faz `value(atX: location.x - frame.minX)`). Sem somar a origem do
    /// plot, TODO rotulo sai para a esquerda pela largura do eixo Y — medido no
    /// app rodando: -96,5 pt de deslocamento em barras de 160 pt, o MESMO valor
    /// em painel estreito e largo (logo deslocamento geometrico, nao de
    /// dominio). A barra e o tick ficavam centrados e so o texto errado.
    @Test func rotuloDeBarraSomaAOrigemDoPlot() {
        let support = (try? String(
            contentsOf: Self.raizDoRepositorio.appendingPathComponent("Sources/TokenGraph/ChartSupport.swift"),
            encoding: .utf8)) ?? ""
        #expect(
            support.contains("let origemX = plot?.minX ?? 0"),
            "rotulo de barra sem a origem da area de plotagem")
        #expect(
            support.contains("centroDoRotulo(origemX + x"),
            "rotulo de barra fora da origem do plot")
        #expect(
            support.contains("static let meiaLarguraRotulo: CGFloat"),
            "rotulo sem limite de borda (o eixo de linha tem tick na borda do dominio)")
        #expect(
            !support.contains(".position(x: x, y: baseY + 9)"),
            "position(forX:) cru de volta (rotulo deslocado pela largura do eixo Y)")
    }

    /// Falha se o grafico de BARRA parar de reservar a faixa dos rotulos do
    /// eixo abaixo do plot: o Charts nao reserva essa faixa (nao ha
    /// `AxisValueLabel`) e o item SEGUINTE do VStack do painel, o rodape
    /// "Periodo:", cai DENTRO dela — medido no app, captura 2x: rotulos em
    /// 5,5..14,0 pt abaixo do plot e rodape com topo a ~10 pt, sobrepostos.
    /// Grafico de LINHA nao precisa (o AxisValueLabel reserva por ele).
    @Test func graficoDeBarraReservaAFaixaDosRotulos() {
        let support = (try? String(
            contentsOf: Self.raizDoRepositorio.appendingPathComponent("Sources/TokenGraph/ChartSupport.swift"),
            encoding: .utf8)) ?? ""
        #expect(
            support.contains("static let respiroDosRotulos: CGFloat"),
            "faixa dos rotulos do eixo sem respiro reservado")
        #expect(
            support.contains(".padding(.bottom, Self.respiroDosRotulos)"),
            "grafico de eixo temporal sem o respiro abaixo do plot")
    }

    /// Falha se as linhas voltarem a ser RETAS entre amostras: o usuario pediu
    /// desenho menos retilineo e sem pontas. `.monotone` passa pelos MESMOS
    /// pontos reais e nao cria extremo (nada de pico falso). `.linear` de volta
    /// em qualquer grafico de linha reprova.
    @Test func linhaUsaCurvaMonotone() {
        for nome in ["TimeCharts.swift", "ModelCharts.swift"] {
            let texto = (try? String(
                contentsOf: Self.raizDoRepositorio.appendingPathComponent("Sources/TokenGraph/\(nome)"),
                encoding: .utf8)) ?? ""
            #expect(texto.contains(".interpolationMethod(.monotone)"), "\(nome) sem curva monotone")
            #expect(!texto.contains(".interpolationMethod(.linear)"), "\(nome) voltou a reta entre amostras")
        }
    }

    /// Falha se o automatico de LINHA voltar ao passo por duracao (um dia numa
    /// semana ligava 7 totais diarios em reta, sem o formato do dia) e se a
    /// decisao do PAINEL parar de chegar aos graficos de linha — o
    /// `ModelLineChart` lia `panel.bucketInterval` direto, entao o intervalo
    /// efetivo (escada fina) nunca chegava nele.
    @Test func automaticoDeLinhaUsaAEscadaFinaEmTodosOsGraficos() {
        let painel = (try? String(
            contentsOf: Self.raizDoRepositorio.appendingPathComponent("Sources/TokenGraph/PanelCard.swift"),
            encoding: .utf8)) ?? ""
        #expect(
            painel.contains("SampleInterval.automaticoParaLinha("),
            "painel sem a escada fina de linha na decisao unica de intervalo")
        let modelos = (try? String(
            contentsOf: Self.raizDoRepositorio.appendingPathComponent("Sources/TokenGraph/ModelCharts.swift"),
            encoding: .utf8)) ?? ""
        #expect(
            modelos.contains("interval: intervaloEfetivo ?? panel.bucketInterval"),
            "linhas por modelo ignoram o intervalo efetivo do painel")
        let tempos = (try? String(
            contentsOf: Self.raizDoRepositorio.appendingPathComponent("Sources/TokenGraph/TimeCharts.swift"),
            encoding: .utf8)) ?? ""
        #expect(
            tempos.contains("SampleInterval.automaticoParaLinha("),
            "linha por ferramenta/acumulado sem a escada fina no fallback")
        let export = (try? String(
            contentsOf: Self.raizDoRepositorio.appendingPathComponent("Sources/TokenGraph/ChartExportBatch.swift"),
            encoding: .utf8)) ?? ""
        #expect(
            export.contains("ModelLineChart(store: store, panel: panel, range: range, intervaloEfetivo: intervaloEfetivo)"),
            "PNG das linhas por modelo fora do intervalo do lote")
        #expect(
            export.contains("SampleInterval.automaticoParaLinha("),
            "PNG de linha com o passo por duracao de volta")
    }

    @Test func barrasAgrupadasComLayoutManualDoGrupo() {
        let tc = (try? String(
            contentsOf: Self.raizDoRepositorio.appendingPathComponent("Sources/TokenGraph/TimeCharts.swift"),
            encoding: .utf8)) ?? ""
        #expect(tc.contains("Aggregation.groupedBarLayout("), "barras agrupadas sem o layout de grupo")
        #expect(
            tc.contains("width: .fixed(layoutAgrupado.largura)"),
            "largura da barra agrupada fora do layout de grupo")
        // Proibido o position do TOOL (barra agrupada); o do SEGMENTO e o
        // empilhado em log, lado a lado, que e legitimo.
        #expect(
            !tc.contains("position(by: .value(\"Ferramenta\", tool.title)"),
            "barra agrupada voltou ao position do Charts")
        let verticais = (try? String(
            contentsOf: Self.raizDoRepositorio.appendingPathComponent("Sources/TokenGraph/VerticalCharts.swift"),
            encoding: .utf8)) ?? ""
        #expect(
            verticais.components(separatedBy: "desiredCount: 6").count - 1 == 2,
            "eixo Y discreto faltando em algum vertical")
    }

    @Test func intervaloDoPainelEUmaDecisaoSo() {
        let painel = (try? String(
            contentsOf: Self.raizDoRepositorio.appendingPathComponent("Sources/TokenGraph/PanelCard.swift"),
            encoding: .utf8)) ?? ""
        #expect(painel.contains("private var intervaloEfetivo: SampleInterval"), "painei sem decisao unica de intervalo")
        #expect(painel.contains("let intervalo = intervaloEfetivo"), "legenda sem o intervalo efetivo")
        #expect(!painel.contains("let intervalo = panel.bucketInterval ?? SampleInterval.automatic(for: panelRange)"), "legenda usa o escolhido cru")
        #expect(painel.contains("intervaloEfetivo: intervaloEfetivo"), "corpo do painel nao repassa o intervalo")
        for nome in ["TimeCharts.swift", "ModelCharts.swift"] {
            let texto = (try? String(
                contentsOf: Self.raizDoRepositorio.appendingPathComponent("Sources/TokenGraph/\(nome)"),
                encoding: .utf8)) ?? ""
            #expect(texto.contains("var intervaloEfetivo: SampleInterval?"), "\(nome) sem o parametro de intervalo do painel")
            #expect(!texto.contains("let intervalo = panel.bucketInterval ?? SampleInterval.automatic"), "\(nome) decide o intervalo sozinho no corpo")
        }
        // O mapa de calor segue o MESMO seletor: uma coisa define o painel.
        let heat = (try? String(
            contentsOf: Self.raizDoRepositorio.appendingPathComponent("Sources/TokenGraph/HeatmapView.swift"),
            encoding: .utf8)) ?? ""
        #expect(heat.contains("var intervalo: SampleInterval?"), "heatmap sem o intervalo do painel")
        #expect(heat.contains("escolhido: intervalo"), "grade do heatmap ignora o intervalo escolhido")
        #expect(
            heat.contains("maxColumns: maxColumns, intervalo: intervalo)"),
            "grade do heatmap sem o intervalo na chamada do store")
        let picker = (try? String(
            contentsOf: Self.raizDoRepositorio.appendingPathComponent("Sources/TokenGraph/PanelCard.swift"),
            encoding: .utf8)) ?? ""
        #expect(picker.contains("panel.kind == .heatmap"), "seletor de intervalo escondido no heatmap")
        // DOIS chartOverlay no mesmo chart se SOBRESCREVEM (o ultimo ganha):
        // nos 3 charts de barra, o modifier ChartTimeAxis (rotulos) vem
        // DEPOIS do TimeHoverOverlay no encadeamento. Verificacao SEMANTICA
        // por captura de tela na rodada 0.144; aqui so garante a existencia.
        for nome in ["TimeCharts.swift", "ModelCharts.swift"] {
            let texto = (try? String(
                contentsOf: Self.raizDoRepositorio.appendingPathComponent("Sources/TokenGraph/\(nome)"),
                encoding: .utf8)) ?? ""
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
            let texto = (try? String(
                contentsOf: Self.raizDoRepositorio.appendingPathComponent("Sources/TokenGraph/\(nome)"),
                encoding: .utf8)) ?? ""
            #expect(
                texto.contains("if let intervaloEfetivo { return intervaloEfetivo }"),
                "\(nome) ignora o intervalo do painel")
        }
        // Linha NUNCA engrossa: a escada de LARGURA DE BARRA so no modo barra; o
        // ramo de linha usa a escada FINA de ponto (`automaticoParaLinha`), que
        // so pode ficar mais fina que a regra por duracao.
        let tc = (try? String(
            contentsOf: Self.raizDoRepositorio.appendingPathComponent("Sources/TokenGraph/TimeCharts.swift"),
            encoding: .utf8)) ?? ""
        #expect(
            tc.contains("guard mark == .bar else {"),
            "fallback sem separar o ramo de linha do de barra")
        #expect(
            tc.contains("SampleInterval.automaticoParaLinha("),
            "linha fallback com o passo por duracao (desenho anguloso)")
    }

    /// Falha se o desempate de cor voltar a rodar sobre o conjunto visivel do
    /// painel (o mesmo tool mudava de cor entre superficies) ou se a variante
    /// voltar a entrar sem colisao (listas grandes empurravam variantes em
    /// ferramentas tardias com tom unico).
    @Test func corDaFerramentaECanonicaComLimiarDeColisao() {
        let palette = (try? String(
            contentsOf: Self.raizDoRepositorio.appendingPathComponent("Sources/TokenGraphCore/Palette.swift"),
            encoding: .utf8)) ?? ""
        #expect(palette.contains("canonicalToolHexes(settings:"), "desempate fora da ordem canonica")
        #expect(palette.contains("nearestDistance(base, to: used) < limiarColisaoHex"), "variante sem limiar de colisao")
        #expect(!palette.contains("let allowPink = position >="), "rosa posicional de volta nas ferramentas")
    }

    /// Falha se o swatch "Cor por ferramenta" voltar a calcular a cor sobre
    /// OUTRA lista que nao a desenhada (ferramentas com dados em ordem
    /// alfabetica, modo brand, como na sidebar e nos graficos): a variante por
    /// posicao depende do conjunto e da ordem, e swatch e grafico divergiam.
    @Test func swatchDaCorUsaAsMesmasEntradasDoGrafico() {
        let settings = (try? String(
            contentsOf: Self.raizDoRepositorio.appendingPathComponent("Sources/TokenGraph/SettingsViews.swift"),
            encoding: .utf8)) ?? ""
        #expect(settings.contains("store.sidebarTools(range: store.range).sorted"), "swatch nao usa as ferramentas com dados")
        #expect(settings.contains("mode: .brand"), "swatch fora do modo brand")
        #expect(!settings.contains("[min(\n indice"), "swatch indexa cor pela posicao da linha")
    }

    /// Falha se a legenda inferior voltar a usar estilo hierarquico
    /// (`.secondary`/`.primary`): dentro de `chartLegend` o estilo hierarquico
    /// herda a cor de destaque do proprio Charts e o texto sai azul apagado,
    /// ilegivel, em todos os temas. So cor CONCRETA (`theme.text`).
    @Test func legendaInferiorUsaCorConcretaDoTema() {
        let support = (try? String(
            contentsOf: Self.raizDoRepositorio.appendingPathComponent("Sources/TokenGraph/ChartSupport.swift"),
            encoding: .utf8)) ?? ""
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
            let texto = (try? String(
                contentsOf: Self.raizDoRepositorio.appendingPathComponent("Sources/TokenGraph/\(nome)"),
                encoding: .utf8)) ?? ""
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
        let view = (try? String(
            contentsOf: Self.raizDoRepositorio.appendingPathComponent("Sources/TokenGraph/HeatmapView.swift"),
            encoding: .utf8)) ?? ""
        #expect(view.contains("let larguraLegenda: CGFloat = 250"), "export sem a coluna do cartao reservada")
        #expect(!view.contains("isExport ? 0 : 250"), "export reservando zero para o cartao")
    }

    /// Falha se a grade do heatmap voltar a usar a rampa CRUA do tema: no modo
    /// de cor padrao (brand) com mais de uma ferramenta, o primeiro degrau da
    /// rampa do tema e a cor do cartao em 10 temas escuros, e "pouco uso" fica
    /// identico a "nenhum uso" (a grade parece sem quadrados).
    @Test func heatmapNuncaUsaARampaCruaDoTema() {
        let view = (try? String(
            contentsOf: Self.raizDoRepositorio.appendingPathComponent("Sources/TokenGraph/HeatmapView.swift"),
            encoding: .utf8)) ?? ""
        #expect(view.contains("Palette.heatmapDisplaySteps("), "grade do heatmap sem o afastamento do painel")
        #expect(!view.contains("Palette.heatmapSteps("), "grade do heatmap usa a rampa crua do tema")
    }

    /// Falha se o export voltar a depender de `preferredColorScheme` (o
    /// `ImageRenderer` nao tem cena: a preferencia e ignorada e o PNG saia com o
    /// esquema claro sobre fundo escuro) ou se as duas molduras voltarem (o
    /// conteudo passava da moldura e as bordas saiam cortadas).
    @Test func exportFixaOEsquemaNoAmbiente() {
        let raiz = Self.raizDoRepositorio.appendingPathComponent("Sources/TokenGraph")
        // Quem RENDERIZA fixa o esquema no ambiente e usa a largura unica.
        for nome in ["ChartExport.swift", "ChartExportBatch.swift"] {
            let texto = (try? String(contentsOf: raiz.appendingPathComponent(nome), encoding: .utf8)) ?? ""
            #expect(texto.contains("environment(\\.colorScheme"), "\(nome) nao fixa o esquema do render")
            #expect(!texto.contains("preferredColorScheme"), "\(nome) usa preferencia que o render ignora")
            #expect(!texto.contains("frame(width: 1200)"), "\(nome) tem moldura propria")
            #expect(texto.contains("ExportCanvas"), "\(nome) nao usa a largura unica do export")
        }
        // Quem MONTA o corpo do painel nao pode ter moldura, fundo nem esquema
        // proprios: era por ai que a largura duplicada (1200) e o fundo opaco no
        // modo transparente escapavam da guarda anterior.
        let painel = (try? String(
            contentsOf: raiz.appendingPathComponent("PanelCard.swift"), encoding: .utf8)) ?? ""
        #expect(!painel.contains("frame(width: 1200)"), "corpo do painel com moldura propria")
        #expect(!painel.contains("preferredColorScheme"), "corpo do painel fixando esquema proprio")
        #expect(painel.contains("ExportMode"), "menu do painel sem as duas opcoes de export")
        #expect(!painel.contains("background(store.settings.theme.background)"), "corpo do painel pintando o fundo")
    }

    /// Falha se o Cursor voltar a ser consultado na recarga automatica (o TTL de
    /// 300 s sempre vence o piso de 10 min do timer).
    @Test func cursorNaoEntraNaRecargaDeFundo() {
        let refresh = try? String(
            contentsOf: Self.raizDoRepositorio.appendingPathComponent("Sources/TokenGraphCore/UsageRefresh.swift"),
            encoding: .utf8)
        let texto = refresh ?? ""
        #expect(texto.contains("if tool == .cursor, !force, !refreshRemote, cache != nil"))
        #expect(texto.contains("requiresFreshCursor: force || refreshRemote"))
    }

    /// Falha se o complemento das origens customizadas voltar a passar por
    /// `extraUsage` (que reune as raizes canonicas e dobrava o consumo).
    @Test func complementoDeOrigemCustomLeSoOsExtras() {
        let loaders = try? String(
            contentsOf: Self.raizDoRepositorio.appendingPathComponent("Sources/TokenGraphCore/UsageLoaders.swift"),
            encoding: .utf8)
        let texto = loaders ?? ""
        #expect(!texto.contains("extraUsage(tool, customRoots: extras)"))
        // As extras vem do MESMO dedupe do carimbo (repetida, dentro ou acima de
        // uma raiz canonica nao entra); filtrar so por igualdade de caminho
        // duplicava a leitura de uma origem aninhada.
        #expect(texto.contains("UsageSources.extraRoots(for: tool, custom: customRoots)"))
        #expect(!texto.contains("!canonico.contains($0.resolvingSymlinksInPath().path)"))
        // O complemento le as extras e PULA as subarvores canonicas cobertas por
        // elas (origem que contem a raiz canonica): sem o pulo o mesmo arquivo
        // seria contado duas vezes.
        #expect(texto.contains("let cobertas = UsageSources.coveredSubroots(for: tool, custom: customRoots)"))
        #expect(texto.contains("tool, roots: extras, skipInside: cobertas)"))
    }

    /// Falha se alguem reintroduzir o case duplicado de ferramenta no catch-all
    /// (o compilador avisa, mas o codigo morto mascara a intencao).
    @Test func semCaseDeFerramentaDuplicado() {
        let loaders = try? String(
            contentsOf: Self.raizDoRepositorio.appendingPathComponent("Sources/TokenGraphCore/UsageLoaders.swift"),
            encoding: .utf8)
        let texto = loaders ?? ""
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
