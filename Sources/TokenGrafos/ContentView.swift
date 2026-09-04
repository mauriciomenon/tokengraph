import AppKit
import Charts
import SwiftUI
import TokenGrafosCore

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
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 20) {
                    ForEach($store.panels) { $panel in
                        PanelCard(store: store, panel: $panel)
                    }
                }
                .padding(24)
                .id(store.redrawToken)
            }
            .background(store.settings.theme.background)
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
                Button("Redesenhar") {
                    store.redraw()
                }
                .help("Redesenha os gráficos com os dados já em memória")
            }
            ToolbarItem(placement: .primaryAction) {
                Button {
                    Task { await store.refreshFromDisk(force: true) }
                } label: {
                    if store.isRefreshingDisk {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Text("Atualizar dados")
                    }
                }
                .help("Relê disco e APIs. A interface continua usável enquanto carrega.")
            }
            ToolbarItem(placement: .primaryAction) {
                Button("Novo painel") {
                    store.addPanel()
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .task {
            await store.bootstrap()
        }
        .sheet(isPresented: $store.showingAbout) {
            AboutView()
        }
    }
}

struct SidebarView: View {
    @Bindable var store: UsageStore

    var body: some View {
        Form {
            Section("Período") {
                Picker("Preset", selection: Binding(
                    get: { store.preset },
                    set: { store.applyPreset($0) }
                )) {
                    ForEach(PeriodPreset.allCases) { preset in
                        Text(preset.title).tag(preset)
                    }
                }
                DatePicker("De", selection: $store.customFrom, displayedComponents: [.date, .hourAndMinute])
                    .disabled(store.preset != .custom)
                    .opacity(store.preset == .custom ? 1 : 0.45)
                DatePicker("Até", selection: $store.customTo, displayedComponents: [.date, .hourAndMinute])
                    .disabled(store.preset != .custom)
                    .opacity(store.preset == .custom ? 1 : 0.45)
                Text(rangeCaption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Adicionar") {
                ForEach(ChartKind.allCases) { kind in
                    Button {
                        store.addPanel(kind: kind)
                    } label: {
                        Label(kind.title, systemImage: kind.symbol)
                    }
                }
            }

            Section("Ferramentas neste Mac") {
                Text("O número grande é quantidade de eventos no disco, não tokens. Abaixo: IN e OUT.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                ForEach(store.statuses, id: \.tool) { status in
                    if status.eventCount > 0 || status.warning != nil {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack {
                                Circle()
                                    .fill(Palette.color(for: status.tool, settings: store.settings))
                                    .frame(width: 8, height: 8)
                                Text(status.tool.title)
                                Spacer()
                                Text("\(status.eventCount.formatted(.number)) eventos")
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                            HStack {
                                Text("IN \(compact(status.input))")
                                Text("OUT \(compact(status.output))")
                            }
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                            if let warning = status.warning {
                                Text(warning).font(.caption2).foregroundStyle(.orange)
                            }
                        }
                    }
                }
            }

            Section("Indicadores") {
                let totals = store.periodTotals
                VStack(alignment: .leading, spacing: 4) {
                    Text("Tokens no período")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    HStack(spacing: 12) {
                        labeledMetric("IN", totals.input)
                        labeledMetric("OUT", totals.output)
                        labeledMetric("TOTAL", totals.total)
                    }
                }
                LabeledContent("Fonte") {
                    Text(store.loadedFromCache ? "cache" : "disco")
                }
                LabeledContent("Última leitura") {
                    Text(store.lastDiskRead?.formatted(date: .abbreviated, time: .shortened) ?? "—")
                }
                LabeledContent("Duração") {
                    Text(scanDurationCaption)
                }
                LabeledContent("Cache") {
                    Text(cacheSizeCaption)
                }
                LabeledContent("Próxima leitura") {
                    Text(nextReadCaption)
                }
                if store.warningStatuses.isEmpty {
                    LabeledContent("Avisos") {
                        Text("nenhum")
                    }
                } else {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Avisos")
                            .foregroundStyle(.secondary)
                        ForEach(store.warningStatuses, id: \.tool) { status in
                            Text("\(status.tool.title): \(status.warning ?? "")")
                                .font(.caption)
                                .foregroundStyle(.orange)
                        }
                    }
                }
                if store.isRefreshingDisk {
                    Text("Lendo disco em segundo plano…")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .padding(.top, 8)
    }

    private var rangeCaption: String {
        let range = store.range
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        formatter.timeStyle = .short
        return "\(formatter.string(from: range.lowerBound)) → \(formatter.string(from: range.upperBound))"
    }

    private var scanDurationCaption: String {
        guard let duration = store.lastScanDuration else { return "—" }
        let source = store.lastScanUsedCache ? "cache" : "disco"
        if duration < 1 {
            return "\(Int((duration * 1000).rounded())) ms (\(source))"
        }
        return String(format: "%.1f s (%@)", duration, source)
    }

    private var cacheSizeCaption: String {
        if store.cacheByteCount <= 0 {
            return "—"
        }
        return store.cacheByteCount.formatted(.byteCount(style: .file))
    }

    private var nextReadCaption: String {
        if store.isRefreshingDisk {
            return "em andamento"
        }
        if store.lastDiskRead == nil {
            return "disco completo"
        }
        return "incremental, se o disco não mudou"
    }

    private func labeledMetric(_ title: String, _ value: Int) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(compact(value))
                .font(.headline.monospacedDigit())
        }
    }
}

struct PanelCard: View {
    @Bindable var store: UsageStore
    @Binding var panel: ChartPanel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                TextField("Título", text: $panel.title)
                    .font(.headline)
                    .textFieldStyle(.plain)
                Spacer()
                Picker("Tipo", selection: $panel.kind) {
                    ForEach(ChartKind.allCases) { kind in
                        Text(kind.title).tag(kind)
                    }
                }
                .labelsHidden()
                .frame(width: 190)
                .onChange(of: panel.kind) { _, _ in
                    store.redraw()
                }
                Picker("Cores", selection: $panel.colorMode) {
                    ForEach(ColorMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .labelsHidden()
                .frame(width: 190)
                Button {
                    ChartExport.png(from: exportBody, name: panel.title)
                } label: {
                    Image(systemName: "square.and.arrow.up")
                }
                .buttonStyle(.borderless)
                .help("Exportar este gráfico")
                Button(role: .destructive) {
                    store.removePanel(panel.id)
                } label: {
                    Image(systemName: "trash")
                }
                .buttonStyle(.borderless)
            }

            ToolPicker(store: store, selected: $panel.tools)

            metricsBar

            chart
                .frame(minHeight: panel.kind == .heatmap ? 120 : 260)
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 16).fill(store.settings.theme.card))
    }

    private var exportBody: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(panel.title).font(.title2.weight(.semibold))
            chart.frame(height: 360)
        }
        .padding(20)
        .frame(width: 1200)
        .background(store.settings.theme.background)
        .preferredColorScheme(store.settings.theme.colorScheme)
    }

    private var metricsBar: some View {
        let totals = Aggregation.totals(events: store.events, range: store.range, tools: panel.tools)
        return HStack(spacing: 18) {
            metric("Input", totals.input)
            metric("Output", totals.output)
            metric("Total", totals.total)
            Spacer()
        }
    }

    private func metric(_ title: String, _ value: Int) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title.uppercased())
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(compact(value))
                .font(.title3.monospacedDigit().weight(.semibold))
        }
    }

    @ViewBuilder
    private var chart: some View {
        switch panel.kind {
        case .heatmap:
            HeatmapView(events: store.events, range: store.range, tools: panel.tools, colorMode: panel.colorMode, settings: store.settings)
        case .line:
            SeriesChart(store: store, panel: panel, mark: .line)
        case .bar:
            SeriesChart(store: store, panel: panel, mark: .bar)
        case .cumulative:
            CumulativeChart(store: store, panel: panel)
        case .stackedTools:
            StackedToolChart(store: store, panel: panel)
        }
    }
}

struct ToolPicker: View {
    @Bindable var store: UsageStore
    @Binding var selected: Set<ToolID>
    private static let columnGap: CGFloat = 16
    private static let switchWidth: CGFloat = 36
    private static let dotWidth: CGFloat = 8
    private static let innerGap: CGFloat = 6

    var body: some View {
        let nameWidth = Self.uniformNameWidth(for: visibleTools)
        let columnWidth = Self.dotWidth + Self.innerGap + nameWidth + Self.innerGap + Self.switchWidth
        LazyVGrid(
            columns: [GridItem(.adaptive(minimum: columnWidth, maximum: columnWidth), spacing: Self.columnGap)],
            alignment: .leading,
            spacing: 12
        ) {
            ForEach(visibleTools) { tool in
                let on = selected.contains(tool)
                let totals = Aggregation.totals(events: store.events, range: store.range, tools: [tool])
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: Self.innerGap) {
                        Circle()
                            .fill(Palette.color(for: tool, settings: store.settings))
                            .frame(width: Self.dotWidth, height: Self.dotWidth)
                        Text(tool.title)
                            .lineLimit(1)
                            .frame(width: nameWidth, alignment: .leading)
                        Toggle("Selecionar \(tool.title)", isOn: Binding(
                            get: { on },
                            set: { enabled in
                                store.captureBeforeEdit()
                                if enabled {
                                    selected.insert(tool)
                                } else if selected.count > 1 {
                                    selected.remove(tool)
                                }
                            }
                        ))
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.small)
                        .frame(width: Self.switchWidth, alignment: .trailing)
                    }
                    HStack(spacing: 8) {
                        Text("IN \(compact(totals.input))")
                        Text("OUT \(compact(totals.output))")
                    }
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .frame(width: nameWidth, alignment: .leading)
                    .padding(.leading, Self.dotWidth + Self.innerGap)
                }
                .frame(width: columnWidth, alignment: .leading)
            }
        }
    }

    private static func uniformNameWidth(for tools: [ToolID]) -> CGFloat {
        let font = NSFont.systemFont(ofSize: NSFont.systemFontSize)
        let widest = tools.map { tool in
            (tool.title as NSString).size(withAttributes: [.font: font]).width
        }.max() ?? 80
        return ceil(widest)
    }

    private var visibleTools: [ToolID] {
        let available = store.availableTools
        if available.isEmpty {
            return Array(ToolID.allCases.prefix(8))
        }
        return ToolID.allCases.filter { available.contains($0) || selected.contains($0) }
    }
}

enum SeriesMark {
    case line
    case bar
}

struct SeriesChart: View {
    var store: UsageStore
    var panel: ChartPanel
    var mark: SeriesMark

    var body: some View {
        let points = Aggregation.buckets(events: store.events, range: store.range, tools: panel.tools)
        let tools = Array(panel.tools).sorted { $0.title < $1.title }
        Chart(points) { point in
            switch mark {
            case .line:
                LineMark(
                    x: .value("Quando", point.date),
                    y: .value("Tokens", point.tokens)
                )
                .foregroundStyle(by: .value("Ferramenta", point.tool.title))
                .interpolationMethod(.catmullRom)
            case .bar:
                BarMark(
                    x: .value("Quando", point.date),
                    y: .value("Tokens", point.tokens)
                )
                .foregroundStyle(by: .value("Ferramenta", point.tool.title))
            }
        }
        .chartForegroundStyleScale(domain: tools.map(\.title), range: tools.enumerated().map { index, tool in
            Palette.seriesColor(for: tool, index: index, mode: panel.colorMode, settings: store.settings)
        })
        .chartLegend(.visible)
    }
}

struct CumulativeChart: View {
    var store: UsageStore
    var panel: ChartPanel

    var body: some View {
        let points = Aggregation.cumulative(
            from: Aggregation.buckets(events: store.events, range: store.range, tools: panel.tools)
        )
        let color = Palette.seriesColor(for: panel.tools.sorted { $0.title < $1.title }.first ?? .cursor, index: 0, mode: panel.colorMode, settings: store.settings)
        Chart(points, id: \.date) { point in
            AreaMark(
                x: .value("Quando", point.date),
                y: .value("Acumulado", point.tokens)
            )
            .foregroundStyle(color.opacity(0.18))
            LineMark(
                x: .value("Quando", point.date),
                y: .value("Acumulado", point.tokens)
            )
            .foregroundStyle(color)
        }
    }
}

struct StackedToolChart: View {
    var store: UsageStore
    var panel: ChartPanel

    var body: some View {
        let points = Aggregation.buckets(events: store.events, range: store.range, tools: panel.tools)
        let tools = Array(panel.tools).sorted { $0.title < $1.title }
        Chart(points) { point in
            BarMark(
                x: .value("Quando", point.date),
                y: .value("Tokens", point.tokens)
            )
            .foregroundStyle(by: .value("Ferramenta", point.tool.title))
        }
        .chartForegroundStyleScale(domain: tools.map(\.title), range: tools.enumerated().map { index, tool in
            Palette.seriesColor(for: tool, index: index, mode: panel.colorMode, settings: store.settings)
        })
    }
}

struct HeatmapView: View {
    var events: [TokenEvent]
    var range: ClosedRange<Date>
    var tools: Set<ToolID>
    var colorMode: ColorMode
    var settings: AppSettings
    @Environment(\.colorScheme) private var colorScheme
    @State private var width: CGFloat = 640

    var body: some View {
        let grid = Aggregation.heatmapCells(events: events, range: range, tools: tools)
        let steps = Palette.heatmapSteps(for: tools, mode: colorMode, settings: settings, scheme: colorScheme)
        let empty = Palette.empty(scheme: colorScheme)
        let labelWidth = CGFloat(HeatmapLayout.labelWidth)
        let gap = CGFloat(HeatmapLayout.gap)
        let usable = max(120, width - labelWidth - 6)
        let cell = CGFloat(HeatmapLayout.cellSize(availableWidth: Double(usable), columns: grid.columns))
        let canvasWidth = CGFloat(grid.columns) * (cell + gap)
        let canvasHeight = CGFloat(grid.rows) * (cell + gap)
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 6) {
                VStack(alignment: .trailing, spacing: gap) {
                    ForEach(Array(grid.rowLabels.enumerated()), id: \.offset) { _, label in
                        Text(label)
                            .font(.system(size: 8))
                            .foregroundStyle(.secondary)
                            .frame(width: labelWidth, height: cell, alignment: .trailing)
                    }
                }
                Canvas { context, _ in
                    for item in grid.cells {
                        let x = CGFloat(item.weekIndex) * (cell + gap)
                        let y = CGFloat(item.rowIndex) * (cell + gap)
                        let rect = CGRect(x: x, y: y, width: cell, height: cell)
                        let color: Color
                        if item.tokens < 0 {
                            color = empty.opacity(0.25)
                        } else {
                            color = Palette.fill(tokens: item.tokens, maxTokens: grid.max, steps: steps, empty: empty)
                        }
                        context.fill(Path(roundedRect: rect, cornerRadius: 2), with: .color(color))
                    }
                }
                .frame(width: canvasWidth, height: canvasHeight)
            }
            .frame(height: canvasHeight, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                GeometryReader { geo in
                    Color.clear
                        .onAppear { width = geo.size.width }
                        .onChange(of: geo.size.width) { _, newWidth in
                            width = newWidth
                        }
                }
            )
            HStack(spacing: 4) {
                Text("Menos").font(.caption2).foregroundStyle(.secondary)
                ForEach(Array(steps.enumerated()), id: \.offset) { _, color in
                    RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 10, height: 10)
                }
                Text("Mais").font(.caption2).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

func compact(_ value: Int) -> String {
    let number = Double(value)
    let sign = number < 0 ? "-" : ""
    let absValue = abs(number)
    if absValue >= 1_000_000_000 {
        return sign + String(format: "%.1fB", absValue / 1_000_000_000)
    }
    if absValue >= 1_000_000 {
        return sign + String(format: "%.1fM", absValue / 1_000_000)
    }
    if absValue >= 1_000 {
        return sign + String(format: "%.1fk", absValue / 1_000)
    }
    return sign + value.formatted(.number)
}
