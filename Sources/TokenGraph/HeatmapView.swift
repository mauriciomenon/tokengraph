import AppKit
import Charts
import SwiftUI
import TokenGraphCore

struct HeatmapView: View {
    var store: UsageStore
    var range: ClosedRange<Date>
    var tools: Set<ToolID>
    var colorMode: ColorMode
    var settings: AppSettings
    /// Intervalo escolhido no painel: define a coluna da grade (coarse ate
    /// caber na largura). nil = automatico pela largura.
    var intervalo: SampleInterval? = nil
    /// Exportacao PNG: sem rolagem (o ImageRenderer nao laid-outiza
    /// ScrollView e a grade sairia vazia) e com fundo solido no cartao de
    /// modelos (materiais nao renderizam no export).
    var isExport = false
    @Environment(\.colorScheme) private var colorScheme
    @State private var width: CGFloat = 900
    /// Celula sob o mouse: o cartao mostra os modelos e as ferramentas do dia,
    /// no limite configurado em Settings (0 desliga).
    @State private var hoveredCell: HeatmapCell?
    /// Tamanho real do cartao do mouse over: a posicao (abaixo ou acima da
    /// celula, limitada a grade) sai dele, nunca de um numero fixo.
    @State private var cardSize: CGSize = .zero

    var body: some View {
        let labelWidth = CGFloat(HeatmapLayout.labelWidth)
        let gap = CGFloat(HeatmapLayout.gap)
        // No export o GeometryReader nao alimenta o estado: largura fixa do
        // proprio corpo do export.
        let effectiveWidth: CGFloat = isExport ? ExportCanvas.width - ExportCanvas.padding * 2 : width
        // A legenda fica ao lado da grade, fora da area dos quadrados: a largura
        // dela sai do calculo das colunas, que encolhem ate o periodo caber.
        // A largura da coluna de legenda/insights sai do calculo das colunas nos
        // DOIS caminhos: sem reservar no export, a grade ocupava a largura toda e
        // o cartao nao tinha espaco (saia numa tira ou fora da moldura).
        let larguraLegenda: CGFloat = 250
        let usableWidth = max(160, effectiveWidth - labelWidth - 6 - larguraLegenda)
        let maxColumns = max(8, Int(usableWidth / (HeatmapLayout.maxCell + HeatmapLayout.gap)))
        let grid = store.heatmapCells(range: range, tools: tools, maxColumns: maxColumns, intervalo: intervalo)
        // Degraus da escala com contraste garantido contra o FUNDO do tema: nos
        // temas de baixo contraste o primeiro degrau fica mais escuro que o
        // fundo e o dia com pouco uso parecia um buraco na grade.
        // No export nao ha cartao: a grade e desenhada direto no fundo do tema,
        // entao a garantia de contraste tem de ser contra ELE.
        let superficie: Color? = isExport ? settings.theme.background : nil
        let themePalette = Palette.heatmapPalette(
            theme: settings.theme, scheme: colorScheme, surface: superficie)
        // Envoltoria do quadrado sem uso: tom do tema com contraste garantido.
        let outline = themePalette.empty
        let outlineWidth: CGFloat = 1
        // Qualquer rampa passa pelo afastamento do fundo do PAINEL: no modo
        // brand a rampa crua do tema tem o primeiro degrau igual ao cartao.
        let steps = colorMode == .brand
            ? Palette.heatmapDisplaySteps(
                for: tools, mode: colorMode, settings: settings, scheme: colorScheme, surface: superficie)
            : themePalette.steps
        let empty = themePalette.empty
        // Celula retangular (entregue na 0.106): mesma ALTURA em qualquer periodo e largura que
        // estica na horizontal ate um teto, para a grade ocupar o painel em vez
        // de ficar um bloco quadrado sobrando espaco.
        let cell = HeatmapLayout.cell(
            availableWidth: Double(usableWidth),
            availableHeight: 0,
            columns: grid.columns,
            rows: grid.rows
        )
        let cellWidth = CGFloat(cell.width)
        let cellHeight = CGFloat(cell.height)
        let gridWidth = CGFloat(grid.columns) * (cellWidth + gap)
        let canvasHeight = CGFloat(HeatmapLayout.canvasHeight(rows: grid.rows, cell: cell.height))
        // Largura natural da grade COM a coluna de rotulos: a rolagem horizontal
        // fica presa a ela, senao o ScrollView guloso empurra a legenda para a
        // borda do painel e ela fica longe da grade.
        let gridBodyWidth = labelWidth + 6 + gridWidth
        // "dd/MM" ~34pt; deixa folga para não sobrepor.
        let headingWidth = min(usableWidth, gridWidth)
        let maxHeadingLabels = max(2, Int(headingWidth / 40))
        let headings = Aggregation.headingMarks(
            cells: grid.cells,
            columns: grid.columns,
            rows: grid.rows,
            maxLabels: maxHeadingLabels
        )
        let totals = store.totals(range: range, tools: tools)
        let info = store.insights(range: range, tools: tools)
        // A legenda fica FORA da grade. Se sobrar largura a direita (caso da
        // visao por hora, com poucas colunas), ela vai para o lado; senao vai
        // abaixo da grade. Nunca por cima dos quadrados.
        // Grade como valor local: reusada com ScrollView na tela e solta no
        // export (o ImageRenderer nao laid-outiza ScrollView).
        let gridBody = VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                Color.clear.frame(width: labelWidth)
                ZStack(alignment: .leading) {
                    ForEach(headings, id: \.column) { mark in
                        Text(mark.text.capitalized)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .fixedSize()
                            .offset(x: CGFloat(mark.column) * (cellWidth + gap))
                    }
                }
                .frame(width: gridWidth, height: 14, alignment: .leading)
                .clipped()
            }
            HStack(alignment: .top, spacing: 6) {
                VStack(alignment: .trailing, spacing: gap) {
                    ForEach(Array(grid.rowLabels.enumerated()), id: \.offset) { _, label in
                        Text(label)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.secondary)
                            .frame(width: labelWidth, height: cellHeight, alignment: .trailing)
                    }
                }
                Canvas { context, _ in
                    for item in grid.cells {
                        let columnX = CGFloat(item.weekIndex) * (cellWidth + gap)
                        let rowY = CGFloat(item.rowIndex) * (cellHeight + gap)
                        let rect = CGRect(x: columnX, y: rowY, width: cellWidth, height: cellHeight)
                        // Dia sem uso continua sendo um quadrado: so fica
                        // neutro (cor vazia do tema + fio de contorno), para a
                        // grade nao abrir buracos no meio do periodo. Fora do
                        // periodo (preenchimento das pontas) segue quase
                        // invisivel.
                        // TODO dia tem quadrado: o degrade (tons cada vez mais
                        // solidos) representa QUANTO teve de acao; dia sem uso
                        // fica no tom de base, e o preenchimento das pontas fora
                        // do periodo fica mais leve, sem sumir.
                        // Dia sem uso fica so com a ENVOLTORIA do quadrado (sem
                        // pintura, como pedido) e quem tem uso recebe o degrau da
                        // escala: e a cor que separa "pouco uso" de "nenhum uso".
                        // Borda em TODO quadrado (inclusive fora do periodo):
                        // e a borda que desenha a grade. A cor de preenchimento
                        // e que diz se houve uso e quanto — dia sem uso fica so
                        // com a borda.
                        let shape = Path(roundedRect: rect, cornerRadius: 2)
                        if item.tokens < 0 {
                            // Fora do periodo (preenchimento das pontas): tom leve,
                            // para nao parecer dia do periodo sem consumo (que
                            // fica so com a borda).
                            context.fill(shape, with: .color(empty.opacity(0.35)))
                        }
                        if item.tokens > 0 {
                            context.fill(
                                shape,
                                with: .color(
                                    Palette.fill(
                                        tokens: item.tokens, maxTokens: grid.max, steps: steps,
                                        empty: empty))
                            )
                        }
                        context.stroke(shape, with: .color(outline), lineWidth: outlineWidth)
                    }
                }
                .frame(width: gridWidth, height: canvasHeight)
                .overlay(alignment: .topLeading) {
                    if let celula = hoveredCell, settings.heatmapHoverTop > 0 {
                        heatmapHoverCard(celula, maxColumns: maxColumns)
                            .background(
                                GeometryReader { proxy in
                                    Color.clear
                                        .onAppear { cardSize = proxy.size }
                                        .onChange(of: proxy.size) { _, novo in cardSize = novo }
                                }
                            )
                            .offset(
                                x: cardOffsetX(celula, cellWidth: cellWidth, gap: gap, gridWidth: gridWidth),
                                y: cardOffsetY(celula, cellHeight: cellHeight, gap: gap, canvasHeight: canvasHeight)
                            )
                            // O cartao nao pode capturar o ponteiro: ele cobre
                            // celulas vizinhas e o hover pulava para a celula
                            // debaixo dele.
                            .allowsHitTesting(false)
                    }
                }
                // A celula sob o ponteiro deixa de existir quando a grade muda
                // (periodo, largura do painel, ferramentas).
                .onChange(of: range) { _, _ in hoveredCell = nil }
                .onChange(of: grid.columns) { _, _ in hoveredCell = nil }
                .onChange(of: tools) { _, _ in hoveredCell = nil }
                .onChange(of: colorMode) { _, _ in hoveredCell = nil }
                .onContinuousHover { fase in
                    switch fase {
                    case .active(let ponto):
                        let nova = heatmapCell(
                            at: ponto, grid: grid, cellWidth: cellWidth, cellHeight: cellHeight, gap: gap)
                        if nova != hoveredCell { hoveredCell = nova }
                    case .ended:
                        hoveredCell = nil
                    }
                }
            }
        }
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(Aggregation.heatmapColumnCaption(
                        columns: grid.columns, range: range, maxColumns: maxColumns, escolhido: intervalo))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Text("pico \(compact(grid.max))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                HStack(alignment: .top, spacing: 28) {
                    bannerMetric("IN", totals.input)
                    bannerMetric("OUT", totals.output)
                    bannerMetric("TOTAL", totals.total)
                }
            }
            // Grade com a largura toda do painel e sem barra de rolagem
            // visivel; os insights ficam na linha de cima.
            // Legenda/insights de volta ao canto de sempre (topo a direita da
            // GRADE), com espaco reservado: a grade nao passa por baixo dela e
            // nada fica cortado.
            Group {
                // Legenda na posicao de sempre: sobre a grade, no canto
                // superior direito (mesma composicao do export, lado a lado).
                if isExport {
                    // Export: grade e cartao LADO A LADO, como no app, com a
                    // largura do cartao reservada no calculo das colunas. Antes a
                    // grade ocupava tudo e o cartao ficava numa tira de poucos
                    // pontos; abaixo, ficava longe da grade.
                    HStack(alignment: .top, spacing: 24) {
                        gridBody
                        heatmapModelsOverlay(info)
                    }
                } else {
                    // Legenda logo ao lado da grade, nao no canto do painel: o
                    // vazio fica na sobra e nao entre a grade e a legenda. A
                    // rolagem tem a largura natural da grade, senao ela estica
                    // sozinha e empurra o cartao para longe.
                    HStack(alignment: .top, spacing: 20) {
                        Spacer(minLength: 0)
                        ScrollView(.horizontal, showsIndicators: false) { gridBody }
                            .frame(width: gridBodyWidth)
                        heatmapModelsOverlay(info)
                        Spacer(minLength: 0)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 6) {
                Text("Menos").font(.caption2).foregroundStyle(.secondary)
                ForEach(Array(steps.enumerated()), id: \.offset) { _, color in
                    RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 11, height: 11)
                }
                Text("Mais").font(.caption2).foregroundStyle(.secondary)
                Spacer()
            }
            streakInsights(info)
                .padding(.top, 4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            GeometryReader { geo in
                Color.clear
                    .onAppear { width = geo.size.width }
                    .onChange(of: geo.size.width) { _, newWidth in
                        width = newWidth
                    }
            }
        }
    }

    /// Lista de modelos DENTRO da area do grafico, no estilo do slopmeter:
    /// cartao translucido e discreto sobreposto a grade. Nenhum dado e
    /// perdido — as duas listas (Mais usados e Uso recente quando nao
    /// redundante) continuam completas; as sequencias ficam fora, abaixo.
    private func heatmapModelsOverlay(_ info: HeatmapInsights) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if !info.topModels.isEmpty {
                heatmapModelsColumn("Mais usados", info.topModels)
            }
            if !info.recentIsRedundant {
                heatmapModelsColumn(
                    "Uso recente (\(info.recentWindowDays == 1 ? "1 dia" : "\(info.recentWindowDays) dias"))",
                    info.recentModels)
            }
        }
        .padding(8)
        .background(
            // Material nao renderiza no export: fundo solido do tema la.
            isExport
                ? AnyShapeStyle(settings.theme.card)
                : AnyShapeStyle(.ultraThinMaterial),
            in: RoundedRectangle(cornerRadius: 8)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(settings.theme.cardBorder, lineWidth: 0.5)
        )
        .padding(EdgeInsets(top: 20, leading: 8, bottom: 8, trailing: 8))
    }

    /// Celula sob o ponteiro: a grade e desenhada em Canvas a partir da origem,
    /// entao a coluna e a linha saem da mesma conta do desenho.
    private func heatmapCell(
        at ponto: CGPoint, grid: HeatmapResult, cellWidth: CGFloat, cellHeight: CGFloat, gap: CGFloat
    ) -> HeatmapCell? {
        guard ponto.x >= 0, ponto.y >= 0 else { return nil }
        let coluna = Int(ponto.x / (cellWidth + gap))
        let linha = Int(ponto.y / (cellHeight + gap))
        return grid.cells.first {
            $0.weekIndex == coluna && $0.rowIndex == linha && $0.tokens >= 0
        }
    }

    /// Posicao do cartao: abaixo da celula quando cabe, acima quando a ultima
    /// linha estouraria a grade, sempre preso a largura da grade.
    private func cardOffsetX(_ celula: HeatmapCell, cellWidth: CGFloat, gap: CGFloat, gridWidth: CGFloat) -> CGFloat {
        let esquerda = CGFloat(celula.weekIndex) * (cellWidth + gap)
        guard cardSize.width > 0 else { return esquerda }
        return min(esquerda, max(0, gridWidth - cardSize.width))
    }

    private func cardOffsetY(_ celula: HeatmapCell, cellHeight: CGFloat, gap: CGFloat, canvasHeight: CGFloat) -> CGFloat {
        let topo = CGFloat(celula.rowIndex) * (cellHeight + gap)
        let abaixo = topo + cellHeight + 6
        // Cartao mais alto que a grade: encosta no topo em vez de estourar por
        // cima da legenda "Menos/Mais" e do streak (o overlay nao corta).
        guard cardSize.height > 0, abaixo + cardSize.height > canvasHeight else { return abaixo }
        let acima = topo - cardSize.height - 6
        if acima >= 0 { return acima }
        return max(0, canvasHeight - cardSize.height)
    }

    /// Cartao do mouse over: bloco, modelos e ferramentas mais usados NAQUELE
    /// bloco, no limite de Settings. O conteudo vem da propria celula (mesma
    /// passada da grade): refazer a janela por fora dava outro conjunto, porque a
    /// celula e a interseccao da coluna com a faixa de hora do dia.
    private func heatmapHoverCard(_ celula: HeatmapCell, maxColumns: Int) -> some View {
        let limite = max(1, min(settings.heatmapHoverTop, HeatmapHover.maximumEntries))
        let modelos = Array(celula.hover.models.prefix(limite))
        let ferramentas = Array(celula.hover.tools.prefix(limite))
        // Cores resolvidas sobre as ferramentas do PAINEL em ordem alfabetica,
        // como nas legendas e no hover dos outros graficos. Resolver sobre o
        // subconjunto da celula dava variante diferente para a MESMA ferramenta
        // (a cor depende da ordem e dos vizinhos do conjunto).
        let alfabetica = tools.sorted { $0.title < $1.title }
        let coresPorFerramenta = Dictionary(uniqueKeysWithValues: zip(
            alfabetica,
            Palette.distinctSeriesColors(
                for: alfabetica, mode: colorMode, settings: settings, scheme: colorScheme)))
        let inicio = celula.spanStart ?? Calendar.current.startOfDay(for: celula.date)
        let hexes = store.canonicalModelHexes()
        return VStack(alignment: .leading, spacing: 4) {
            Text(Aggregation.hoverLabel(inicio, range: range, interval: intervaloDoRotulo(maxColumns: maxColumns)))
                .font(.system(size: 11, weight: .semibold))
            if modelos.isEmpty && ferramentas.isEmpty {
                Text("Sem uso neste bloco").font(.system(size: 11)).foregroundStyle(.secondary)
            }
            if !modelos.isEmpty {
                Text("Modelos").font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
                ForEach(modelos, id: \.name) { modelo in
                    HStack(spacing: 6) {
                        SeriesDot(color: Color(hex: hexes[modelo.name] ?? Palette.fallbackModelHex))
                        Text(modelo.name).font(.system(size: 11))
                            .foregroundStyle(settings.theme.text)
                            .lineLimit(1).fixedSize(horizontal: true, vertical: false)
                        Spacer(minLength: 8)
                        Text(compact(modelo.tokens)).font(.system(size: 11))
                    }
                }
            }
            if !ferramentas.isEmpty {
                Text("Ferramentas").font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
                ForEach(ferramentas, id: \.name) { item in
                    HStack(spacing: 6) {
                        SeriesDot(
                            color: ToolID(rawValue: item.name).flatMap { coresPorFerramenta[$0] }
                                ?? settings.theme.text)
                        Text(ToolID(rawValue: item.name)?.title ?? item.name).font(.system(size: 11))
                            .foregroundStyle(settings.theme.text)
                            .lineLimit(1).fixedSize(horizontal: true, vertical: false)
                        Spacer(minLength: 8)
                        Text(compact(item.tokens)).font(.system(size: 11))
                    }
                }
            }
        }
        .padding(8)
        // Largura do CONTEUDO com folga de 8 pt (o padding), nunca a largura
        // toda do painel: a overlay propoe a area inteira e o Spacer das linhas
        // aceita, esticando o cartao de ponta a ponta.
        .fixedSize(horizontal: true, vertical: false)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(settings.theme.cardBorder, lineWidth: 0.5))
        .shadow(radius: 2)
    }

    /// Rotulo do bloco: hora (passo da coluna) na grade horaria, dia fora dela.
    private func intervaloDoRotulo(maxColumns: Int) -> SampleInterval {
        guard Aggregation.granularity(for: range) == .hour else { return .days1 }
        let colunaHoras = Aggregation.heatmapColumnHours(
            for: range, maxColumns: maxColumns, calendar: .current, escolhido: intervalo)
        return colunaHoras <= 1 ? .hours1 : (colunaHoras <= 6 ? .hours6 : .hours12)
    }

    private func heatmapModelsColumn(_ title: String, _ models: [ModelStat]) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
            ForEach(Array(models.prefix(4).enumerated()), id: \.offset) { _, stat in
                HStack(spacing: 6) {
                    Text(stat.name)
                        .font(.caption2)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text(compact(stat.tokens))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private func streakInsights(_ info: HeatmapInsights) -> some View {
        HStack(alignment: .top, spacing: 24) {
            insightBlock("Maior sequencia", info.longestStreak == 1 ? "1 dia" : "\(info.longestStreak) dias")
            insightBlock("Sequencia atual", info.currentStreak == 1 ? "1 dia" : "\(info.currentStreak) dias")
        }
    }

    private func bannerMetric(_ title: String, _ value: Int) -> some View {
        VStack(alignment: .trailing, spacing: 2) {
            Text(title)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
            Text(compact(value))
                .font(.title3.monospacedDigit().weight(.semibold))
        }
    }

    private func insightBlock(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
            Text(value)
                .font(.subheadline.weight(.semibold))
                .textSelection(.enabled)
        }
    }
}
