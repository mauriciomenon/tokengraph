import Foundation
import Testing
@testable import TokenGraphCore

/// Guardas de politica: varrem o codigo-fonte atras dos padroes que ja causaram
/// defeito neste projeto. Cada teste diz, no comentario, qual mudanca de
/// producao o faz falhar — e foi conferido por mutacao (padrao reintroduzido de
/// proposito, teste reprovando, padrao removido).
struct GuardaDePoliticaTests {
    static var raizDoRepositorio: URL {
        // Tests/TokenGraphTests/<arquivo> -> raiz
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    static func fontes() -> [(nome: String, texto: String)] {
        let pasta = raizDoRepositorio.appendingPathComponent("Sources")
        let enumerador = FileManager.default.enumerator(at: pasta, includingPropertiesForKeys: nil)
        var arquivos: [(String, String)] = []
        while let url = enumerador?.nextObject() as? URL {
            guard url.pathExtension == "swift" else { continue }
            let texto: String
            do {
                texto = try String(contentsOf: url, encoding: .utf8)
            } catch {
                Issue.record("Falha ao ler fonte \(url.lastPathComponent): \(error)")
                continue
            }
            arquivos.append((url.lastPathComponent, texto))
        }
        return arquivos
    }

    static func sourceText(_ path: String) -> String {
        let original = (path as NSString).lastPathComponent
        let directory = (path as NSString).deletingLastPathComponent
        let related: [String: [String]] = [
            "Models.swift": ["SampleInterval.swift", "ChartPanel.swift", "TokenEvent.swift"],
            "Theme.swift": ["AppSettings.swift"],
            "Palette.swift": ["PaletteTools.swift", "PaletteHeatmap.swift"],
            "TimeCharts.swift": ["StackedToolChart.swift"],
            "ModelCharts.swift": ["StackedModelChart.swift"],
            "PanelCard.swift": ["PanelControls.swift"],
            "ChartSupport.swift": ["ChartTimeAxis.swift", "ChartLegends.swift"],
            "HeatmapView.swift": ["HeatmapDetails.swift"],
            "ChartExportBatch.swift": ["ExportChartsWindow.swift"]
        ]
        return ([original] + (related[original] ?? [])).map { name in
            let url = raizDoRepositorio.appendingPathComponent(directory).appendingPathComponent(name)
            do {
                return try String(contentsOf: url, encoding: .utf8)
            } catch {
                Issue.record("Falha ao ler fonte \(name): \(error)")
                return ""
            }
        }.joined(separator: "\n")
    }

    /// Falha se alguem voltar a cortar contador de itens direto no chamador em vez
    /// de usar `VisibleLimits` (foi o que deixou sidebar, cabecalho e menu com
    /// numeros diferentes).
    @Test func contadorDeItensSoVemDoVisibleLimits() {
        let proibido = [
            "min(store.settings.toolVisibleCount",
            "min(store.settings.modelVisibleCount",
            "store.settings.modelBarLimit, pinned",
            "limit: store.settings.toolVisibleCount"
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
        let theme = Self.sourceText("Sources/TokenGraphCore/Theme.swift")
        let panel = Self.sourceText("Sources/TokenGraphCore/Models.swift")
        for texto in [theme, panel] {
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
        let models = Self.sourceText("Sources/TokenGraphCore/Models.swift")
        let texto = models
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
        let painel = Self.sourceText("Sources/TokenGraph/PanelCard.swift")
        let texto = painel
        #expect(!texto.contains("TextField(\"Titulo\", text: Binding("))
        #expect(texto.contains("@State private var titleDraft"))
        #expect(texto.contains("func commitTitle()"))
    }

    /// Falha se o eixo X de grafico de BARRA voltar a rotular por escala de
    /// linha: barra diaria rotula o DIA (ticks no inicio do bloco), nunca o
    /// meio-dia do centro geometrico da barra. Linhas seguem com ticks por
    /// escala (o ponto esta no instante real).
    @Test func eixoDeBarraRotulaOBlocoNaoOCentro() {
        let tempos = Self.sourceText("Sources/TokenGraph/TimeCharts.swift")
        #expect(
            tempos.contains("interval: mark == .bar ? intervalo : nil"),
            "SeriesChart sem o intervalo da barra no eixo")
        #expect(
            tempos.contains("interval: barInterval"),
            "empilhado por ferramenta sem o intervalo no eixo")
        let modelos = Self.sourceText("Sources/TokenGraph/ModelCharts.swift")
        #expect(
            modelos.contains("interval: barInterval"),
            "empilhado por modelo sem o intervalo no eixo (no dominio estendido)")
        let support = Self.sourceText("Sources/TokenGraph/ChartSupport.swift")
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
    /// plot, todo rotulo sai para a esquerda pela largura do eixo Y — medido no
    /// app rodando: -96,5 pt de deslocamento em barras de 160 pt, o MESMO valor
    /// em painel estreito e largo (logo deslocamento geometrico, nao de
    /// dominio). A barra e o tick ficavam centrados e so o texto errado.
    @Test func rotuloDeBarraSomaAOrigemDoPlot() {
        let support = Self.sourceText("Sources/TokenGraph/ChartSupport.swift")
        let compacto = support.filter { !$0.isWhitespace }
        #expect(
            support.contains("let origemX = plot?.minX ?? 0"),
            "rotulo de barra sem a origem da area de plotagem")
        #expect(
            compacto.contains("centroDoRotulo(origemX+positionX"),
            "rotulo de barra fora da origem do plot")
        #expect(
            support.contains("static let meiaLarguraRotulo: CGFloat"),
            "rotulo sem limite de borda (o eixo de linha tem tick na borda do dominio)")
        #expect(
            !compacto.contains(".position(x:positionX,y:baseY+9)"),
            "position(forX:) cru de volta (rotulo deslocado pela largura do eixo Y)")
    }

    /// Falha se o grafico de BARRA parar de reservar a faixa dos rotulos do
    /// eixo abaixo do plot: o Charts nao reserva essa faixa (nao ha
    /// `AxisValueLabel`) e o item SEGUINTE do VStack do painel, o rodape
    /// "Periodo:", cai DENTRO dela — medido no app, captura 2x: rotulos em
    /// 5,5..14,0 pt abaixo do plot e rodape com topo a ~10 pt, sobrepostos.
    /// Grafico de LINHA nao precisa (o AxisValueLabel reserva por ele).
    @Test func graficoDeBarraReservaAFaixaDosRotulos() {
        let support = Self.sourceText("Sources/TokenGraph/ChartSupport.swift")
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
            let texto = Self.sourceText("Sources/TokenGraph/\(nome)")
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
        let painel = Self.sourceText("Sources/TokenGraph/PanelCard.swift")
        #expect(
            painel.contains("SampleInterval.automaticoParaLinha("),
            "painel sem a escada fina de linha na decisao unica de intervalo")
        let modelos = Self.sourceText("Sources/TokenGraph/ModelCharts.swift")
        let linha = modelos.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let resolucao = "let interval = intervaloEfetivo ?? panel.bucketInterval "
            + "?? SampleInterval.automaticoParaLinha(range: range, largura: 1_500)"
        #expect(
            linha.components(separatedBy: resolucao).count == 2,
            "linhas por modelo devem resolver uma vez o intervalo efetivo do painel com fallback fino")
        #expect(
            linha.contains("pinned: panel.pinnedModels, interval: interval )"),
            "agregacao por modelo ignora o intervalo resolvido")
        #expect(
            linha.contains("modelDayCard(date: date, points: dense, hexByModel: hexByModel, interval: interval)"),
            "hover por modelo nao recebe o mesmo intervalo da agregacao")
        #expect(
            linha.contains("hexByModel: [String: UInt32], interval: SampleInterval ) -> some View")
                && linha.contains("Aggregation.hoverLabel(date, range: range, interval: interval)"),
            "rotulo temporal do hover por modelo deve usar o intervalo recebido")
        let tempos = Self.sourceText("Sources/TokenGraph/TimeCharts.swift")
        #expect(
            tempos.contains("SampleInterval.automaticoParaLinha("),
            "linha por ferramenta/acumulado sem a escada fina no fallback")
        let export = Self.sourceText("Sources/TokenGraph/ChartExportBatch.swift")
        #expect(
            export.contains(
                "ModelLineChart(store: store, panel: panel, range: range, "
                    + "intervaloEfetivo: intervaloEfetivo)"),
            "PNG das linhas por modelo fora do intervalo do lote")
        #expect(
            export.contains("SampleInterval.automaticoParaLinha("),
            "PNG de linha com o passo por duracao de volta")
    }
}
