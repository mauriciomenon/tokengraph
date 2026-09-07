import Charts
import SwiftUI
import TokenGraphCore

public struct ContentView: View {
    @Bindable var store: UsageStore

    public init(store: UsageStore) {
        self.store = store
    }

    public var body: some View {
        NavigationSplitView {
            SidebarView(store: store)
                .navigationSplitViewColumnWidth(min: 300, ideal: 340, max: 400)
        } detail: {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 20) {
                        ForEach($store.panels) { $panel in
                            PanelCard(
                                store: store,
                                panel: $panel,
                                showToolPicker: panel.id == store.panels.first(where: { !$0.isCollapsed })?.id
                            )
                            .id(panel.id)
                        }
                    }
                    .padding(24)
                    .id(store.redrawToken)
                }
                .background(store.settings.theme.background)
                .navigationTitle("TokenGraph")
                .onChange(of: store.lastAddedPanelID) { _, newID in
                    guard let newID else { return }
                    withAnimation(.snappy) {
                        proxy.scrollTo(newID, anchor: .top)
                    }
                }
            }
        }
        .background(store.settings.theme.background)
        .preferredColorScheme(store.settings.theme.colorScheme)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    store.undo()
                } label: {
                    Label("Desfazer", systemImage: "arrow.uturn.backward")
                }
                .disabled(!store.canUndo)
                .help("Desfaz as últimas 5 alterações de painéis ou período")
            }
            ToolbarItem(placement: .primaryAction) {
                Button {
                    store.redraw()
                } label: {
                    if store.isRedrawing {
                        Label("Redesenhado", systemImage: "checkmark")
                    } else {
                        Text("Redesenhar")
                    }
                }
                .disabled(store.isRedrawing)
                .help("Redesenha os gráficos com os dados já em memória")
            }
            ToolbarItem(placement: .primaryAction) {
                Button {
                    Task { await store.refreshFromDisk(force: false, refreshRemote: true) }
                } label: {
                    if store.isRefreshingDisk {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Text("Atualizar dados")
                    }
                }
                .disabled(store.isRefreshingDisk)
                .help("Consulta Cursor e le somente fontes locais alteradas. A interface continua usavel enquanto carrega.")
                .contextMenu {
                    Button("Reler todas as fontes") {
                        Task { await store.refreshFromDisk(force: true, refreshRemote: true) }
                    }
                    .help("Ignora o cache e reconstrui os dados a partir de todas as fontes. Pode demorar.")
                }
            }
            ToolbarItem(placement: .primaryAction) {
                Menu("Paineis") {
                    Button("Recolher todos") { store.setPanelsCollapsed(true) }
                        .disabled(store.panels.isEmpty)
                    Button("Expandir todos") { store.setPanelsCollapsed(false) }
                        .disabled(store.panels.isEmpty)
                    Menu("Reabrir") {
                        ForEach(store.closedPanels) { closed in
                            Button(closed.title) { store.reopenPanel(closed.id) }
                        }
                    }
                    .disabled(store.closedPanels.isEmpty)
                }
            }
            ToolbarItem(placement: .primaryAction) {
                Button("Novo painel") {
                    store.addPanel()
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .task {
            async let detection: Void = store.refreshToolDetection()
            await store.bootstrap()
            await detection
        }
        .sheet(isPresented: $store.showingAbout) {
            AboutView()
        }
    }
}

enum SeriesMark {
    case line
    case bar
}

struct SeriesChart: View {
    var store: UsageStore
    var panel: ChartPanel
    var range: ClosedRange<Date>
    var mark: SeriesMark
    @Environment(\.colorScheme) private var colorScheme
    @State private var hoverDate: Date?

    var body: some View {
        let tools = Array(store.plottedTools(in: panel, range: range)).sorted { $0.title < $1.title }
        let points = mark == .line
            ? store.denseBuckets(range: range, tools: Set(tools))
            : store.buckets(range: range, tools: Set(tools))
        let pointsByTool = Dictionary(grouping: points, by: \.tool)
        Chart {
            ForEach(tools, id: \.self) { tool in
                ForEach(pointsByTool[tool] ?? []) { point in
                    switch mark {
                    case .line:
                        LineMark(
                            x: .value("Quando", point.date),
                            y: .value("Tokens", chartYValue(point.tokens, log: panel.logScale))
                        )
                        .foregroundStyle(by: .value("Ferramenta", tool.title))
                        .interpolationMethod(.linear)
                        if point.tokens > 0 {
                            PointMark(
                                x: .value("Quando", point.date),
                                y: .value("Tokens", chartYValue(point.tokens, log: panel.logScale))
                            )
                            .foregroundStyle(by: .value("Ferramenta", tool.title))
                            .symbolSize(12)
                        }
                    case .bar:
                        if point.tokens > 0 {
                            BarMark(
                                x: .value("Quando", max(point.date, range.lowerBound)),
                                yStart: .value("Base", panel.logScale ? 1.0 : 0.0),
                                yEnd: .value("Tokens", Double(point.tokens))
                            )
                            .position(by: .value("Ferramenta", tool.title))
                            .foregroundStyle(by: .value("Ferramenta", tool.title))
                        }
                    }
                }
            }
            if let hoverDate {
                RuleMark(x: .value("Quando", hoverDate))
                    .foregroundStyle(.secondary)
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
            }
        }
        .chartForegroundStyleScale(domain: tools.map(\.title), range: tools.enumerated().map { index, tool in
            Palette.seriesColor(for: tool, index: index, mode: panel.colorMode, settings: store.settings, scheme: colorScheme)
        })
        .chartYScale(domain: chartYDomain((points.map(\.tokens).max() ?? 0), log: panel.logScale), type: panel.logScale ? .log : .linear)
        .chartXScale(domain: range)
        .modifier(ChartTimeAxis(range: range))
        .chartYAxis {
            AxisMarks(position: .leading) { value in
                AxisGridLine()
                AxisTick()
                AxisValueLabel { peopleAxisText(value) }
            }
        }
        .chartLegend(position: .bottom, alignment: .leading)
        .chartPlotStyle { plot in
            plot.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .modifier(TimeHoverOverlay(hoverDate: $hoverDate, dates: Array(Set(points.map(\.date))).sorted()) { date in
            toolHoverCard(
                date: date,
                points: points,
                tools: tools,
                colorMode: panel.colorMode,
                settings: store.settings,
                showPercent: mark == .bar,
                range: range,
                scheme: colorScheme
            )
        })
    }
}

struct CumulativeChart: View {
    var store: UsageStore
    var panel: ChartPanel
    var range: ClosedRange<Date>
    @Environment(\.colorScheme) private var colorScheme
    @State private var hoverDate: Date?

    var body: some View {
        let tools = store.plottedTools(in: panel, range: range)
        let buckets = store.buckets(range: range, tools: tools)
        let points = Aggregation.denseCumulative(from: buckets, range: range)
        let colorTool = tools.sorted { $0.title < $1.title }.first { tool in
            buckets.contains { $0.tool == tool && $0.tokens > 0 }
        } ?? tools.sorted { $0.title < $1.title }.first ?? .cursor
        let color = Palette.seriesColor(for: colorTool, index: 0, mode: panel.colorMode, settings: store.settings, scheme: colorScheme)
        Chart {
            ForEach(points, id: \.date) { point in
                AreaMark(
                    x: .value("Quando", point.date),
                    yStart: .value("Base", panel.logScale ? 1.0 : 0.0),
                    yEnd: .value("Acumulado", chartYValue(point.tokens, log: panel.logScale))
                )
                .foregroundStyle(color.opacity(0.07))
                LineMark(
                    x: .value("Quando", point.date),
                    y: .value("Acumulado", chartYValue(point.tokens, log: panel.logScale))
                )
                .foregroundStyle(color.opacity(0.65))
                .interpolationMethod(.linear)
            }
            if let hoverDate {
                RuleMark(x: .value("Quando", hoverDate))
                    .foregroundStyle(.secondary)
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
            }
        }
        .chartYScale(domain: chartYDomain(points.last?.tokens ?? 0, log: panel.logScale), type: panel.logScale ? .log : .linear)
        .chartXScale(domain: range)
        .modifier(ChartTimeAxis(range: range))
        .chartYAxis {
            AxisMarks(position: .leading) { value in
                AxisGridLine()
                AxisTick()
                AxisValueLabel { peopleAxisText(value) }
            }
        }
        .chartPlotStyle { plot in
            plot.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .modifier(TimeHoverOverlay(hoverDate: $hoverDate, dates: points.map(\.date)) { date in
            VStack(alignment: .leading, spacing: 3) {
                Text(Aggregation.hoverLabel(date, range: range))
                    .font(.caption2.weight(.semibold))
                if let point = points.first(where: { $0.date == date }) {
                    Text("Acumulado \(compact(point.tokens))")
                        .font(.caption2.monospacedDigit())
                }
            }
            .padding(8)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
            .shadow(radius: 2)
        })
    }
}

struct StackedToolChart: View {
    var store: UsageStore
    var panel: ChartPanel
    var range: ClosedRange<Date>
    @Environment(\.colorScheme) private var colorScheme
    @State private var hoverDate: Date?

    var body: some View {
        let tools = Array(store.plottedTools(in: panel, range: range)).sorted { $0.title < $1.title }
        let points = store.buckets(range: range, tools: Set(tools))
        Chart {
            ForEach(points) { point in
                if point.tokens > 0 {
                    if panel.logScale {
                        BarMark(
                            x: .value("Quando", max(point.date, range.lowerBound)),
                            yStart: .value("Base", 1.0),
                            yEnd: .value("Tokens", Double(point.tokens))
                        )
                        .position(by: .value("Ferramenta", point.tool.title))
                        .foregroundStyle(by: .value("Ferramenta", point.tool.title))
                    } else {
                        BarMark(
                            x: .value("Quando", max(point.date, range.lowerBound)),
                            y: .value("Tokens", point.tokens)
                        )
                        .foregroundStyle(by: .value("Ferramenta", point.tool.title))
                    }
                }
            }
            if let hoverDate {
                RuleMark(x: .value("Quando", hoverDate))
                    .foregroundStyle(.secondary)
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
            }
        }
        .chartForegroundStyleScale(domain: tools.map(\.title), range: tools.enumerated().map { index, tool in
            Palette.seriesColor(for: tool, index: index, mode: panel.colorMode, settings: store.settings, scheme: colorScheme)
        })
        .chartYScale(domain: chartYDomain(panel.logScale ? (points.map(\.tokens).max() ?? 0) : maxDailySum(points), log: panel.logScale), type: panel.logScale ? .log : .linear)
        .chartXScale(domain: range)
        .modifier(ChartTimeAxis(range: range))
        .chartYAxis {
            AxisMarks(position: .leading) { value in
                AxisGridLine()
                AxisTick()
                AxisValueLabel { peopleAxisText(value) }
            }
        }
        .chartLegend(position: .bottom, alignment: .leading)
        .chartPlotStyle { plot in
            plot.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .modifier(TimeHoverOverlay(hoverDate: $hoverDate, dates: points.map(\.date)) { date in
            toolHoverCard(
                date: date,
                points: points,
                tools: tools,
                colorMode: panel.colorMode,
                settings: store.settings,
                showPercent: true,
                range: range,
                scheme: colorScheme
            )
        })
    }
}

struct ModelBarChart: View {
    var store: UsageStore
    var panel: ChartPanel
    var range: ClosedRange<Date>
    var body: some View {
        let tools = store.plottedTools(in: panel, range: range)
        let rows = store.modelBars(range: range, tools: tools, limit: store.settings.modelBarLimit)
        let total = store.totals(range: range, tools: tools).total
        let shown = rows.reduce(0) { $0 + $1.tokens }
        let others = max(0, total - shown)
        VStack(alignment: .leading, spacing: 10) {
            Text("Modelos exibidos: \(TokenFormat.percent(shown, of: total)) do TOTAL | Outros: \(compact(others)) (\(TokenFormat.percent(others, of: total)))")
                .font(.caption)
                .foregroundStyle(.secondary)
                .help("Outros inclui modelos fora do limite ou corte e tokens sem modelo identificado.")
            if rows.isEmpty {
                Text("Nenhum modelo identificado atingiu o corte de 1% neste periodo.")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(rows, id: \.name) { row in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(row.name).lineLimit(1).truncationMode(.middle)
                            Spacer(minLength: 8)
                            Text("\(compact(row.tokens)) | \(TokenFormat.percent(row.tokens, of: total))")
                                .monospacedDigit()
                        }
                        .font(.caption)
                        GeometryReader { geo in
                            let fraction = panel.logScale
                                ? log1p(Double(row.tokens)) / log1p(Double(max(total, 1)))
                                : Double(row.tokens) / Double(max(total, 1))
                            Capsule().fill(store.settings.theme.accent.opacity(0.1))
                            Capsule().fill(store.settings.theme.accent)
                                .frame(width: geo.size.width * min(1, max(0, fraction)))
                        }
                        .frame(height: 7)
                    }
                    .help("\(row.name): \(row.tokens.formatted()) tokens, \(TokenFormat.percent(row.tokens, of: total)) do TOTAL")
                }
            }
        }
        .padding(.vertical, 4)
    }
}

struct ModelLineChart: View {
    var store: UsageStore
    var panel: ChartPanel
    var range: ClosedRange<Date>
    @State private var hoverDate: Date?

    var body: some View {
        let tools = store.plottedTools(in: panel, range: range)
        let points = store.denseModelBuckets(range: range, tools: tools, limit: store.settings.modelBarLimit)
        if points.isEmpty {
            Text("Nenhum modelo com tokens neste período.")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, minHeight: 160, alignment: .leading)
        } else {
            let dense = points
            let denseByModel = Dictionary(grouping: dense, by: \.model)
            Chart {
                ForEach(denseByModel.keys.sorted(), id: \.self) { model in
                    ForEach(denseByModel[model] ?? []) { point in
                        LineMark(
                            x: .value("Quando", point.date),
                            y: .value("Tokens", chartYValue(point.tokens, log: panel.logScale))
                        )
                        .foregroundStyle(by: .value("Modelo", model))
                        .interpolationMethod(.linear)
                        if point.tokens > 0 {
                            PointMark(
                                x: .value("Quando", point.date),
                                y: .value("Tokens", chartYValue(point.tokens, log: panel.logScale))
                            )
                            .foregroundStyle(by: .value("Modelo", model))
                            .symbolSize(12)
                        }
                    }
                }
                if let hoverDate {
                    RuleMark(x: .value("Quando", hoverDate))
                        .foregroundStyle(.secondary)
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                }
            }
            .chartYScale(domain: chartYDomain(dense.map(\.tokens).max() ?? 0, log: panel.logScale), type: panel.logScale ? .log : .linear)
            .chartXScale(domain: range)
            .modifier(ChartTimeAxis(range: range))
            .chartYAxis {
                AxisMarks(position: .leading) { value in
                    AxisGridLine()
                    AxisTick()
                    AxisValueLabel { peopleAxisText(value) }
                }
            }
            .chartLegend(position: .bottom, alignment: .leading)
            .chartPlotStyle { plot in
                plot.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .modifier(TimeHoverOverlay(hoverDate: $hoverDate, dates: Array(Set(dense.map(\.date))).sorted()) { date in
                modelDayCard(date: date, points: dense)
            })
        }
    }

    private func modelDayCard(date: Date, points: [ModelPoint]) -> some View {
        let rows = points.filter { $0.date == date && $0.tokens > 0 }
        let dayTotal = rows.reduce(0) { $0 + $1.tokens }
        return VStack(alignment: .leading, spacing: 3) {
            Text(Aggregation.hoverLabel(date, range: range))
                .font(.caption2.weight(.semibold))
            ForEach(rows) { point in
                HStack(spacing: 6) {
                    Text(point.model)
                        .font(.caption2)
                    Text(compact(point.tokens))
                        .font(.caption2.monospacedDigit())
                    if dayTotal > 0 {
                        Text(TokenFormat.percent(point.tokens, of: dayTotal))
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .padding(8)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
        .shadow(radius: 2)
    }
}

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
                                let x = CGFloat(item.weekIndex) * (cellSide + gap)
                                let y = CGFloat(item.rowIndex) * (cellSide + gap)
                                let rect = CGRect(x: x, y: y, width: cellSide, height: cellSide)
                                let color: Color
                                if item.tokens < 0 {
                                    color = empty.opacity(0.22)
                                } else {
                                    color = Palette.fill(tokens: item.tokens, maxTokens: grid.max, steps: steps, empty: empty)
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
            insightModelsBlock("Uso recente (\(info.recentWindowDays) dias)", info.recentModels)
        }
    }

    private func streakInsights(_ info: HeatmapInsights) -> some View {
        HStack(alignment: .top, spacing: 24) {
            insightBlock("Maior sequencia", "\(info.longestStreak) dias")
            insightBlock("Sequencia atual", "\(info.currentStreak) dias")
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

func compact(_ value: Int) -> String {
    TokenFormat.people(value)
}

func nearestDate(to date: Date, in dates: [Date]) -> Date? {
    dates.min { abs($0.timeIntervalSince(date)) < abs($1.timeIntervalSince(date)) }
}

struct TimeHoverOverlay<Card: View>: ViewModifier {
    @Binding var hoverDate: Date?
    var dates: [Date]
    @ViewBuilder var card: (Date) -> Card
    @State private var cardHeight: CGFloat = 0

    func body(content: Content) -> some View {
        content.chartOverlay { proxy in
            GeometryReader { geo in
                let selectAt: (CGPoint) -> Void = { location in
                    guard let plotAnchor = proxy.plotFrame else {
                        hoverDate = nil
                        return
                    }
                    let frame = geo[plotAnchor]
                    guard frame.contains(location),
                          let date = proxy.value(atX: location.x - frame.minX, as: Date.self) else {
                        hoverDate = nil
                        return
                    }
                    let snapped = nearestDate(to: date, in: dates)
                    if snapped != hoverDate { hoverDate = snapped }
                }
                ZStack(alignment: .topLeading) {
                    Rectangle()
                        .fill(.clear)
                        .contentShape(Rectangle())
                        .onTapGesture(coordinateSpace: .local, perform: selectAt)
                    if let hoverDate, let plotAnchor = proxy.plotFrame, let xPos = proxy.position(forX: hoverDate) {
                        let frame = geo[plotAnchor]
                        let width = min(300, geo.size.width)
                        let height = min(cardHeight, geo.size.height)
                        ScrollView {
                            card(hoverDate)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { cardHeight = $0 }
                        }
                        .frame(width: width, height: height)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
                        .position(
                            x: min(max(frame.minX + xPos, width / 2), geo.size.width - width / 2),
                            y: min(frame.minY + height / 2, geo.size.height - height / 2)
                        )
                    }
                }
                .onContinuousHover { phase in
                    switch phase {
                    case .active(let location):
                        selectAt(location)
                    case .ended:
                        hoverDate = nil
                    }
                }
            }
        }
    }

}

func toolHoverCard(
    date: Date,
    points: [TimeBucket],
    tools: [ToolID],
    colorMode: ColorMode,
    settings: AppSettings,
    showPercent: Bool,
    range: ClosedRange<Date>,
    scheme: ColorScheme
) -> some View {
    let rows = points.filter { $0.date == date && $0.tokens > 0 }
    let dayTotal = rows.reduce(0) { $0 + $1.tokens }
    return VStack(alignment: .leading, spacing: 3) {
        Text(Aggregation.hoverLabel(date, range: range))
            .font(.caption2.weight(.semibold))
        ForEach(rows) { point in
            HStack(spacing: 6) {
                Circle()
                    .fill(Palette.seriesColor(
                        for: point.tool,
                        index: tools.firstIndex(of: point.tool) ?? 0,
                        mode: colorMode,
                        settings: settings,
                        scheme: scheme
                    ))
                    .frame(width: 7, height: 7)
                Text(point.tool.title)
                    .font(.caption2)
                Text(compact(point.tokens))
                    .font(.caption2.monospacedDigit())
                if showPercent, dayTotal > 0 {
                    Text(TokenFormat.percent(point.tokens, of: dayTotal))
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
    .padding(8)
    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
    .shadow(radius: 2)
}

func peopleAxisText(_ value: AxisValue) -> Text {
    if let number = value.as(Int.self) {
        return Text(TokenFormat.people(number))
    }
    if let number = value.as(Double.self) {
        return Text(TokenFormat.people(Int(number.rounded())))
    }
    return Text("")
}

/// Domínio Y com 10% de folga acima do maior valor; log começa em 1.
func chartYDomain(_ maxValue: Int, log: Bool) -> ClosedRange<Double> {
    let upper = max(Double(maxValue) * 1.1, log ? 10.0 : 1.0)
    return log ? 1...upper : 0...upper
}

/// Em escala log, 0 vira 1 (chão do domínio); em linear permanece 0.
func chartYValue(_ tokens: Int, log: Bool) -> Double {
    log ? Double(max(tokens, 1)) : Double(tokens)
}

struct ChartTimeAxis: ViewModifier {
    var range: ClosedRange<Date>

    func body(content: Content) -> some View {
        content.chartXAxis {
            AxisMarks(values: Aggregation.axisTicks(for: range)) { value in
                AxisGridLine()
                AxisValueLabel {
                    if let date = value.as(Date.self) {
                        Text(Aggregation.axisLabel(date, range: range))
                    }
                }
            }
        }
    }
}

func maxDailySum(_ points: [TimeBucket]) -> Int {
    var byDate: [Date: Int] = [:]
    for point in points {
        byDate[point.date, default: 0] += point.tokens
    }
    return byDate.values.max() ?? 0
}
