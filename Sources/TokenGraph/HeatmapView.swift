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
    @Environment(\.temaDoGrafico) private var temaDoGrafico
    @Environment(\.exportTransparente) var exportTransparente
    /// Ajustes com o tema do PNG: a paleta do mapa le o tema dos ajustes.
    var ajustes: AppSettings {
        var copia = settings
        if let temaDoGrafico { copia.theme = temaDoGrafico }
        return copia
    }
    /// Intervalo escolhido no painel: define a coluna da grade (coarse ate
    /// caber na largura). nil = automatico pela largura.
    var intervalo: SampleInterval?
    /// Exportacao PNG: sem rolagem (o ImageRenderer nao laid-outiza
    /// ScrollView e a grade sairia vazia) e com fundo solido no cartao de
    /// modelos (materiais nao renderizam no export).
    var isExport = false
    @Environment(\.colorScheme) private var colorScheme
    @State private var width: CGFloat = 900
    /// Celula sob o mouse: o cartao mostra os modelos e as ferramentas do dia,
    /// no limite configurado em Settings (0 desliga).
    /// Identidade da celula sob o ponteiro. A celula e resolvida na grade
    /// ATUAL a cada desenho: dados novos aparecem no cartao e celula que sumiu
    /// (periodo, largura, ferramentas) fecha o cartao, sem limpeza manual.
    @State private var hoveredID: HeatmapCell.ID?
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
        // Legenda ao lado so quando a celula ali fica com pelo menos 2/3 da
        // altura de sempre (`fitsBeside`); senao desce e a grade usa a largura toda.
        // A grade de 3 meses (92 colunas de dia) passava da largura ao lado da
        // legenda: o cartao era espremido ate os titulos virarem uma coluna alta
        // de letras, que esticava a area da grade e abria um vao entre as datas
        // e os quadrados.
        let larguraAoLado = max(160, effectiveWidth - labelWidth - 6 - larguraLegenda)
        let gradeAoLado = store.heatmapCells(
            range: range, tools: tools, maxColumns: Self.colunas(larguraAoLado), intervalo: intervalo)
        let legendaAbaixo = !HeatmapLayout.fitsBeside(columns: gradeAoLado.columns, width: Double(larguraAoLado))
        let usableWidth = legendaAbaixo ? max(160, effectiveWidth - labelWidth - 6) : larguraAoLado
        let maxColumns = Self.colunas(usableWidth)
        let grid =
            legendaAbaixo
            ? store.heatmapCells(range: range, tools: tools, maxColumns: maxColumns, intervalo: intervalo)
            : gradeAoLado
        // Degraus da escala com contraste garantido contra o FUNDO do tema: nos
        // temas de baixo contraste o primeiro degrau fica mais escuro que o
        // fundo e o dia com pouco uso parecia um buraco na grade.
        // No export nao ha cartao: a grade e desenhada direto no fundo do tema,
        // entao a garantia de contraste tem de ser contra ELE.
        let superficie: Color? = isExport ? ajustes.theme.background : nil
        let themePalette = Palette.heatmapPalette(
            theme: ajustes.theme, scheme: colorScheme, surface: superficie)
        // Envoltoria do quadrado sem uso: tom do tema com contraste garantido.
        let outline = themePalette.empty
        let outlineWidth: CGFloat = 1
        // Qualquer rampa passa pelo afastamento do fundo do PAINEL: no modo
        // brand a rampa crua do tema tem o primeiro degrau igual ao cartao.
        let steps =
            colorMode == .brand
            ? Palette.heatmapDisplaySteps(mode: colorMode, settings: ajustes, scheme: colorScheme, surface: superficie)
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
                // Altura fixa: sem ela o espaco vazio crescia na vertical e
                // afastava as datas dos quadrados quando sobrava altura.
                Color.clear.frame(width: labelWidth, height: 14)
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
                        // Cada dia tem quadrado: o degrade (tons cada vez mais
                        // solidos) representa QUANTO teve de acao; dia sem uso
                        // fica no tom de base, e o preenchimento das pontas fora
                        // do periodo fica mais leve, sem sumir.
                        // Dia sem uso fica so com a ENVOLTORIA do quadrado (sem
                        // pintura, como pedido) e quem tem uso recebe o degrau da
                        // escala: e a cor que separa "pouco uso" de "nenhum uso".
                        // Borda em cada quadrado (inclusive fora do periodo):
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
                    if let celula = grid.cells.first(where: { $0.id == hoveredID }),
                       settings.heatmapHoverTop > 0 {
                        heatmapHoverCard(celula, maxColumns: maxColumns, scheme: colorScheme)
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
                .onContinuousHover { fase in
                    switch fase {
                    case .active(let ponto):
                        let nova = heatmapCell(
                            at: ponto, grid: grid, cellWidth: cellWidth, cellHeight: cellHeight, gap: gap)
                        if nova?.id != hoveredID { hoveredID = nova?.id }
                    case .ended:
                        hoveredID = nil
                    }
                }
            }
        }
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(
                        Aggregation.heatmapColumnCaption(
                            columns: grid.columns, range: range, maxColumns: maxColumns, escolhido: intervalo)
                    )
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
                if legendaAbaixo {
                    // Grade larga demais para dividir a linha: legenda embaixo,
                    // no tamanho proprio. Em janela estreita a grade rola dentro
                    // do painel em vez de passar da borda.
                    VStack(alignment: .leading, spacing: 4) {
                        if isExport {
                            gridBody
                        } else {
                            // Sem corte quando a grade cabe: o cartao de mouse over e mais alto
                            // que a grade e a rolagem o cortava na altura dela.
                            ScrollView(.horizontal, showsIndicators: false) { gridBody }
                                .frame(width: min(gridBodyWidth, effectiveWidth))
                                .fixedSize(horizontal: false, vertical: true)
                                .scrollClipDisabled(gridBodyWidth <= effectiveWidth)
                        }
                        heatmapModelsOverlay(info).fixedSize()
                    }
                } else if isExport {
                    // Export: grade e cartao LADO A LADO, como no app, com a
                    // largura do cartao reservada no calculo das colunas. Antes a
                    // grade ocupava tudo e o cartao ficava numa tira de poucos
                    // pontos; abaixo, ficava longe da grade.
                    HStack(alignment: .top, spacing: 24) {
                        gridBody
                        heatmapModelsOverlay(info).fixedSize()
                    }
                } else {
                    // Legenda logo ao lado da grade, nao no canto do painel: o
                    // vazio fica na sobra e nao entre a grade e a legenda. A
                    // rolagem tem a largura natural da grade, senao ela estica
                    // sozinha e empurra o cartao para longe. O cartao fica no
                    // tamanho proprio: espremido, os titulos quebravam letra a letra.
                    HStack(alignment: .top, spacing: 20) {
                        Spacer(minLength: 0)
                        ScrollView(.horizontal, showsIndicators: false) { gridBody }
                            .frame(width: gridBodyWidth)
                            .fixedSize(horizontal: false, vertical: true)
                            .scrollClipDisabled()
                        heatmapModelsOverlay(info).fixedSize()
                        Spacer(minLength: 0)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            // O cartao de mouse over que passa da grade fica por cima da legenda.
            .zIndex(1)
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

    /// Colunas que cabem na largura com a celula na altura de sempre.
    private static func colunas(_ largura: CGFloat) -> Int {
        max(8, Int(largura / (HeatmapLayout.maxCell + HeatmapLayout.gap)))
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

    private func cardOffsetY(
        _ celula: HeatmapCell, cellHeight: CGFloat, gap: CGFloat, canvasHeight: CGFloat
    ) -> CGFloat {
        let topo = CGFloat(celula.rowIndex) * (cellHeight + gap)
        let abaixo = topo + cellHeight + 6
        // Cartao mais alto que a grade: encosta no topo em vez de estourar por
        // cima da legenda "Menos/Mais" e do streak (o overlay nao corta).
        guard cardSize.height > 0, abaixo + cardSize.height > canvasHeight else { return abaixo }
        let acima = topo - cardSize.height - 6
        if acima >= 0 { return acima }
        return max(0, canvasHeight - cardSize.height)
    }

}
