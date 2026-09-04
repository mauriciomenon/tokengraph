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
                let kinds = Array(ChartKind.allCases)
                Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 8) {
                    let pairCount = kinds.count / 2
                    ForEach(0..<pairCount, id: \.self) { row in
                        GridRow {
                            addChartButton(kinds[row * 2])
                            addChartButton(kinds[row * 2 + 1])
                        }
                    }
                    if kinds.count % 2 == 1, let last = kinds.last {
                        GridRow {
                            addChartButton(last)
                                .gridCellColumns(2)
                        }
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

    private func addChartButton(_ kind: ChartKind) -> some View {
        Button {
            store.addPanel(kind: kind)
        } label: {
            Label(kind.title, systemImage: kind.symbol)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(.bordered)
    }
}

struct PanelCard: View {
    @Bindable var store: UsageStore
    @Binding var panel: ChartPanel

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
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
                    Button(role: .destructive) {
                        store.removePanel(panel.id)
                    } label: {
                        Image(systemName: "trash")
                    }
                    .buttonStyle(.borderless)
                }

                ToolPicker(store: store, selected: $panel.tools, range: panelRange)

                metricsBar

                chart
                    .frame(maxWidth: .infinity, minHeight: panel.kind == .heatmap ? 320 : 260)
            }

            scaleRail
                .frame(width: 220)
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 16).fill(store.settings.theme.card))
    }

    private var panelRange: ClosedRange<Date> {
        Aggregation.resolvedRange(global: store.range, panel: panel, events: store.events)
    }

    private var scaleRail: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle("Escala customizada", isOn: Binding(
                get: { panel.usesCustomScale },
                set: { value in
                    store.captureBeforeEdit()
                    panel.usesCustomScale = value
                    store.redraw()
                }
            ))
            if panel.usesCustomScale {
                Picker("Período", selection: $panel.scalePreset) {
                    ForEach(PeriodPreset.allCases) { preset in
                        Text(preset.title).tag(preset)
                    }
                }
                .onChange(of: panel.scalePreset) { _, preset in
                    if preset != .custom {
                        let now = Date()
                        panel.scaleTo = now
                        panel.scaleFrom = Aggregation.range(preset: preset, from: now, to: now, now: now).lowerBound
                    }
                    store.redraw()
                }
                DatePicker("De", selection: $panel.scaleFrom, displayedComponents: [.date, .hourAndMinute])
                    .disabled(panel.scalePreset != .custom)
                    .opacity(panel.scalePreset == .custom ? 1 : 0.45)
                DatePicker("Até", selection: $panel.scaleTo, displayedComponents: [.date, .hourAndMinute])
                    .disabled(panel.scalePreset != .custom)
                    .opacity(panel.scalePreset == .custom ? 1 : 0.45)
                Toggle("Best fit", isOn: Binding(
                    get: { panel.bestFit },
                    set: { value in
                        store.captureBeforeEdit()
                        panel.bestFit = value
                        store.redraw()
                    }
                ))
                .help("Remove um período longo sem dados no começo. Não altera se houver só um ponto.")
            }
            Button {
                ChartExport.png(from: exportBody, name: panel.title)
            } label: {
                Label("Exportar", systemImage: "square.and.arrow.up")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
        }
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
        let totals = Aggregation.totals(events: store.events, range: panelRange, tools: panel.tools)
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
            HeatmapView(events: store.events, range: panelRange, tools: panel.tools, colorMode: panel.colorMode, settings: store.settings)
        case .line:
            SeriesChart(store: store, panel: panel, range: panelRange, mark: .line)
        case .bar:
            SeriesChart(store: store, panel: panel, range: panelRange, mark: .bar)
        case .cumulative:
            CumulativeChart(store: store, panel: panel, range: panelRange)
        case .stackedTools:
            StackedToolChart(store: store, panel: panel, range: panelRange)
        }
    }
}

struct ToolPicker: View {
    @Bindable var store: UsageStore
    @Binding var selected: Set<ToolID>
    var range: ClosedRange<Date>
    private static let minCell: CGFloat = 168
    private static let gap: CGFloat = 12
    @State private var width: CGFloat = 720

    var body: some View {
        let tools = visibleTools
        let columns = max(1, Int((width + Self.gap) / (Self.minCell + Self.gap)))
        let columnWidth = max(Self.minCell, (width - Self.gap * CGFloat(max(columns - 1, 0))) / CGFloat(columns))
        LazyVGrid(
            columns: Array(repeating: GridItem(.fixed(columnWidth), spacing: Self.gap), count: columns),
            alignment: .leading,
            spacing: Self.gap
        ) {
            ForEach(tools) { tool in
                let on = selected.contains(tool)
                let totals = Aggregation.totals(events: store.events, range: range, tools: [tool])
                let color = Palette.color(for: tool, settings: store.settings)
                HStack(alignment: .center, spacing: 8) {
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
                    .tint(color)
                    .frame(width: 36, alignment: .leading)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(color)
                                .frame(width: 8, height: 8)
                            Text(tool.title)
                                .lineLimit(1)
                        }
                        Text("IN \(compact(totals.input)) - OUT \(compact(totals.output))")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                    Spacer(minLength: 0)
                }
                .padding(8)
                .frame(width: columnWidth, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 8)
                        .fill(color.opacity(on ? 0.12 : 0.04))
                )
            }
        }
        .background(
            GeometryReader { geo in
                Color.clear
                    .onAppear { width = geo.size.width }
                    .onChange(of: geo.size.width) { _, newWidth in
                        width = newWidth
                    }
            }
        )
    }

    private var visibleTools: [ToolID] {
        let inPeriod: [ToolID] = ToolID.allCases.filter { tool in
            Aggregation.totals(events: store.events, range: range, tools: [tool]).total > 0
        }
        let onDisk = ToolID.allCases.filter { tool in
            !inPeriod.contains(tool) && (tool.isPresentOnDisk || (store.statuses.first { $0.tool == tool }?.eventCount ?? 0) > 0)
        }
        let selectedOnly = ToolID.allCases.filter { tool in
            selected.contains(tool) && !inPeriod.contains(tool) && !onDisk.contains(tool)
        }
        return inPeriod + onDisk + selectedOnly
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

    var body: some View {
        let points = Aggregation.buckets(events: store.events, range: range, tools: panel.tools)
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
    var range: ClosedRange<Date>

    var body: some View {
        let points = Aggregation.cumulative(
            from: Aggregation.buckets(events: store.events, range: range, tools: panel.tools)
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
    var range: ClosedRange<Date>

    var body: some View {
        let points = Aggregation.buckets(events: store.events, range: range, tools: panel.tools)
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
    @State private var size: CGSize = CGSize(width: 900, height: 320)

    var body: some View {
        let grid = Aggregation.heatmapCells(events: events, range: range, tools: tools)
        let steps = Palette.heatmapSteps(for: tools, mode: colorMode, settings: settings, scheme: colorScheme)
        let empty = Palette.empty(scheme: colorScheme)
        let labelWidth = CGFloat(HeatmapLayout.labelWidth)
        let gap = CGFloat(HeatmapLayout.gap)
        let usableWidth = max(160, size.width - labelWidth - 6)
        let usableHeight = max(HeatmapLayout.minHeight - 24, size.height - 24)
        let cell = HeatmapLayout.cell(
            availableWidth: Double(usableWidth),
            availableHeight: Double(usableHeight),
            columns: grid.columns,
            rows: grid.rows
        )
        let cellW = CGFloat(cell.width)
        let cellH = CGFloat(cell.height)
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 6) {
                VStack(alignment: .trailing, spacing: gap) {
                    ForEach(Array(grid.rowLabels.enumerated()), id: \.offset) { _, label in
                        Text(label)
                            .font(.system(size: 9))
                            .foregroundStyle(.secondary)
                            .frame(width: labelWidth, height: cellH, alignment: .trailing)
                    }
                }
                Canvas { context, _ in
                    for item in grid.cells {
                        let x = CGFloat(item.weekIndex) * (cellW + gap)
                        let y = CGFloat(item.rowIndex) * (cellH + gap)
                        let rect = CGRect(x: x, y: y, width: cellW, height: cellH)
                        let color: Color
                        if item.tokens < 0 {
                            color = empty.opacity(0.25)
                        } else {
                            color = Palette.fill(tokens: item.tokens, maxTokens: grid.max, steps: steps, empty: empty)
                        }
                        context.fill(Path(roundedRect: rect, cornerRadius: 2), with: .color(color))
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            HStack(spacing: 4) {
                Text("Menos").font(.caption2).foregroundStyle(.secondary)
                ForEach(Array(steps.enumerated()), id: \.offset) { _, color in
                    RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 10, height: 10)
                }
                Text("Mais").font(.caption2).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, minHeight: CGFloat(HeatmapLayout.minHeight), maxHeight: .infinity)
        .background(
            GeometryReader { geo in
                Color.clear
                    .onAppear { size = geo.size }
                    .onChange(of: geo.size) { _, newSize in
                        size = newSize
                    }
            }
        )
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
