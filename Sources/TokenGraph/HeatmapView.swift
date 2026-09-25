import Charts
import SwiftUI
import TokenGraphCore

struct HeatmapView: View {
    var store: UsageStore
    var range: ClosedRange<Date>
    var tools: Set<ToolID>
    var colorMode: ColorMode
    var settings: AppSettings
    @Environment(\.colorScheme) private var colorScheme
    @State private var width: CGFloat = 900

    var body: some View {
        let labelWidth = CGFloat(HeatmapLayout.labelWidth)
        let gap = CGFloat(HeatmapLayout.gap)
        let usableWidth = max(160, width - labelWidth - 6)
        let maxColumns = max(8, Int(usableWidth / (HeatmapLayout.maxCell + HeatmapLayout.gap)))
        let grid = store.heatmapCells(range: range, tools: tools, maxColumns: maxColumns)
        let steps = Palette.heatmapSteps(for: tools, mode: colorMode, settings: settings, scheme: colorScheme)
        let empty = Palette.empty(scheme: colorScheme)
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
            ScrollView(.horizontal) {
                VStack(alignment: .leading, spacing: 12) {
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
                                let color: Color
                                if item.tokens < 0 {
                                    color = empty.opacity(0.22)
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
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 24) {
                    modelInsights(info)
                    Spacer(minLength: 12)
                    streakInsights(info)
                }
                VStack(alignment: .leading, spacing: 12) {
                    modelInsights(info)
                    streakInsights(info)
                }
            }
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

    private func modelInsights(_ info: HeatmapInsights) -> some View {
        HStack(alignment: .top, spacing: 24) {
            insightModelsBlock("Mais usados", info.topModels)
            if !info.recentIsRedundant {
                insightModelsBlock(
                    "Uso recente (\(info.recentWindowDays == 1 ? "1 dia" : "\(info.recentWindowDays) dias)")",
                    info.recentModels)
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

    private func insightModelsBlock(_ title: String, _ models: [ModelStat]) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
            if models.isEmpty {
                Text("nenhum")
                    .font(.subheadline.weight(.semibold))
            } else {
                ForEach(Array(models.prefix(4).enumerated()), id: \.offset) { _, stat in
                    Text("\(stat.name) (\(compact(stat.tokens)))")
                        .font(.subheadline.weight(.semibold))
                        .textSelection(.enabled)
                }
            }
        }
    }
}
