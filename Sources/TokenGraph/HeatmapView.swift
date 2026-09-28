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
    /// Exportacao PNG: sem rolagem (o ImageRenderer nao laid-outiza
    /// ScrollView e a grade sairia vazia) e com fundo solido no cartao de
    /// modelos (materiais nao renderizam no export).
    var isExport = false
    @Environment(\.colorScheme) private var colorScheme
    @State private var width: CGFloat = 900

    var body: some View {
        let labelWidth = CGFloat(HeatmapLayout.labelWidth)
        let gap = CGFloat(HeatmapLayout.gap)
        // No export o GeometryReader nao alimenta o estado: largura fixa do
        // proprio corpo do export.
        let effectiveWidth: CGFloat = isExport ? 1160 : width
        let usableWidth = max(160, effectiveWidth - labelWidth - 6)
        let maxColumns = max(8, Int(usableWidth / (HeatmapLayout.maxCell + HeatmapLayout.gap)))
        let grid = store.heatmapCells(range: range, tools: tools, maxColumns: maxColumns)
        let steps = Palette.heatmapSteps(for: tools, mode: colorMode, settings: settings, scheme: colorScheme)
        // Quadrado sem uso: derivado do FUNDO do tema com contraste garantido.
        // O tom vazio puro se confundia com o fundo em varios temas e o periodo
        // parecia cheio de buracos.
        let empty = Self.emptyCellColor(
            background: settings.theme.background, scheme: colorScheme)
        let cell = HeatmapLayout.cell(
            availableWidth: Double(usableWidth),
            availableHeight: 0,
            columns: grid.columns,
            rows: grid.rows
        )
        let cellSide = CGFloat(cell.width)
        let canvasHeight = CGFloat(HeatmapLayout.canvasHeight(rows: grid.rows, cell: cell.width))
        // "dd/MM" ~34pt; deixa folga para não sobrepor.
        let headingWidth = min(usableWidth, CGFloat(grid.columns) * (cellSide + gap))
        let maxHeadingLabels = max(2, Int(headingWidth / 40))
        let headings = Aggregation.headingMarks(
            cells: grid.cells,
            columns: grid.columns,
            rows: grid.rows,
            maxLabels: maxHeadingLabels
        )
        let totals = store.totals(range: range, tools: tools)
        let info = store.insights(range: range, tools: tools)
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
                            .offset(x: CGFloat(mark.column) * (cellSide + gap))
                    }
                }
                .frame(width: CGFloat(grid.columns) * (cellSide + gap), height: 14, alignment: .leading)
                .clipped()
            }
            HStack(alignment: .top, spacing: 6) {
                VStack(alignment: .trailing, spacing: gap) {
                    ForEach(Array(grid.rowLabels.enumerated()), id: \.offset) { _, label in
                        Text(label)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.secondary)
                            .frame(width: labelWidth, height: cellSide, alignment: .trailing)
                    }
                }
                Canvas { context, _ in
                    for item in grid.cells {
                        let columnX = CGFloat(item.weekIndex) * (cellSide + gap)
                        let rowY = CGFloat(item.rowIndex) * (cellSide + gap)
                        let rect = CGRect(x: columnX, y: rowY, width: cellSide, height: cellSide)
                        // Dia sem uso continua sendo um quadrado: so fica
                        // neutro (cor vazia do tema + fio de contorno), para a
                        // grade nao abrir buracos no meio do periodo. Fora do
                        // periodo (preenchimento das pontas) segue quase
                        // invisivel.
                        // TODO dia tem quadrado: o degrade (tons cada vez mais
                        // solidos) representa QUANTO teve de acao; dia sem uso
                        // fica no tom de base, e o preenchimento das pontas fora
                        // do periodo fica mais leve, sem sumir.
                        let color: Color
                        if item.tokens < 0 {
                            color = empty.opacity(0.55)
                        } else if item.tokens == 0 {
                            color = empty
                        } else {
                            color = Palette.fill(
                                tokens: item.tokens, maxTokens: grid.max, steps: steps, empty: empty
                            )
                        }
                        context.fill(Path(roundedRect: rect, cornerRadius: 2), with: .color(color))
                    }
                }
                .frame(width: CGFloat(grid.columns) * (cellSide + gap), height: canvasHeight)
            }
        }
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(Aggregation.heatmapColumnCaption(columns: grid.columns, range: range, maxColumns: maxColumns))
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
            Group {
                if isExport {
                    // Composicao do export: grade e cartao de modelos lado a
                    // lado — o overlay flutuava no vazio a direita de uma
                    // grade que nao preenche a largura.
                    HStack(alignment: .top, spacing: 24) {
                        gridBody
                        heatmapModelsOverlay(info)
                    }
                } else {
                    ScrollView(.horizontal) {
                        gridBody
                    }
                    .overlay(alignment: .topTrailing) {
                        heatmapModelsOverlay(info)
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

extension HeatmapView {
    /// Cor do quadrado sem uso: parte do fundo do tema e afasta o suficiente
    /// para o quadrado existir em qualquer tema (claro ou escuro).
    static func emptyCellColor(background: Color, scheme: ColorScheme) -> Color {
        guard let rgb = NSColor(background).usingColorSpace(.sRGB) else {
            return Palette.empty(scheme: scheme)
        }
        let shift: Double = scheme == .dark ? 0.17 : -0.13
        func channel(_ value: Double) -> Double {
            let adjusted = shift >= 0 ? value + (1 - value) * shift : value * (1 + shift)
            return min(1, max(0, adjusted))
        }
        return Color(
            .sRGB,
            red: channel(rgb.redComponent),
            green: channel(rgb.greenComponent),
            blue: channel(rgb.blueComponent),
            opacity: 1
        )
    }
}
