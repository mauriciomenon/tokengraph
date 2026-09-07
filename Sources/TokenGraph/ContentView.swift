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
                                showToolPicker: panel.id == store.panels.first?.id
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
                DatePicker("De", selection: Binding(
                    get: { store.customFrom },
                    set: { newValue in
                        guard newValue != store.customFrom else { return }
                        store.captureBeforeEdit()
                        store.customFrom = newValue
                    }
                ), displayedComponents: [.date, .hourAndMinute])
                    .disabled(store.preset != .custom)
                    .opacity(store.preset == .custom ? 1 : 0.45)
                DatePicker("Até", selection: Binding(
                    get: { store.customTo },
                    set: { newValue in
                        guard newValue != store.customTo else { return }
                        store.captureBeforeEdit()
                        store.customTo = newValue
                    }
                ), displayedComponents: [.date, .hourAndMinute])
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

            if store.settings.showSidebarTools {
                SidebarToolsSection(store: store)
            }

            Section("Indicadores") {
                let totals = store.periodTotals
                VStack(alignment: .leading, spacing: 4) {
                    Text("Tokens das ferramentas ligadas")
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
                    Text(store.lastDiskRead?.formatted(date: .abbreviated, time: .shortened) ?? "nenhuma")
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
        .scrollContentBackground(.hidden)
        .background(store.settings.theme.background)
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
        guard let duration = store.lastScanDuration else { return "nenhuma" }
        let source = store.lastScanUsedCache ? "cache" : "disco"
        if duration < 1 {
            return "\(Int((duration * 1000).rounded())) ms (\(source))"
        }
        return String(format: "%.1f s (%@)", duration, source)
    }

    private var cacheSizeCaption: String {
        if store.cacheByteCount <= 0 {
            return "vazio"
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

struct SidebarToolsSection: View {
    @Bindable var store: UsageStore
    @State private var expanded = false

    var body: some View {
        let rows = visibleStatuses
        Section("Ferramentas neste Mac") {
            Text("Eventos são o inventário do disco. IN e OUT são tokens do período selecionado.")
                .font(.caption2)
                .foregroundStyle(.secondary)
            if rows.isEmpty {
                Text("Nenhuma ferramenta com eventos neste Mac.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else if !expanded {
                ForEach(rows.prefix(4), id: \.tool) { status in
                    statusRow(status)
                }
                if rows.count > 4 {
                    Button {
                        withAnimation(.snappy) { expanded = true }
                    } label: {
                        Label("Mais \(rows.count - 4) ferramentas", systemImage: "chevron.down")
                    }
                    .help("Expande a lista da barra lateral")
                }
            } else {
                ForEach(rows, id: \.tool) { status in
                    statusRow(status)
                }
                Button {
                    withAnimation(.snappy) { expanded = false }
                } label: {
                    Label("Recolher", systemImage: "chevron.up")
                }
            }
        }
    }

    private var visibleStatuses: [ToolStatus] {
        let rows = store.statuses.filter { status in
            if status.warning != nil {
                return true
            }
            if store.settings.showNotInstalled {
                return true
            }
            return status.available || status.eventCount > 0
        }
                let inventory = store.periodInventoryByTool
                let ordered = ToolOrder.sorted(
                    rows.map(\.tool),
                    mode: store.settings.toolSort,
                    custom: store.settings.customToolOrder
                ) { tool in
                    inventory[tool]?.total ?? 0
                }
                return ordered.compactMap { tool in
                    rows.first { $0.tool == tool }
                }
    }

    private func statusRow(_ status: ToolStatus) -> some View {
        let enabled = store.isToolEnabled(status.tool)
        let color = Palette.color(for: status.tool, settings: store.settings)
        let period = store.periodInventoryByTool[status.tool] ?? (0, 0, 0)
        return VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .center, spacing: 8) {
                Toggle("Ligar \(status.tool.title)", isOn: Binding(
                    get: { enabled },
                    set: { store.setToolEnabled(status.tool, enabled: $0) }
                ))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.mini)
                .tint(color)
                Circle()
                    .fill(color)
                    .frame(width: 8, height: 8)
                VStack(alignment: .leading, spacing: 1) {
                    Text(status.tool.title)
                    Text("\(status.eventCount.formatted(.number)) eventos")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 1) {
                    Text("IN \(compact(period.input))")
                    Text("OUT \(compact(period.output))")
                }
                .font(.caption.monospacedDigit().weight(.medium))
            }
            if let warning = status.warning {
                Text(warning).font(.caption2).foregroundStyle(.orange)
            }
        }
        .opacity(enabled ? 1 : 0.45)
        .help(enabled ? "Desliga \(status.tool.title) em todos os gráficos" : "\(status.tool.title) está desligada em todos os gráficos")
    }
}

struct PanelCard: View {
    @Bindable var store: UsageStore
    @Binding var panel: ChartPanel
    var showToolPicker = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 10) {
                TextField("Título", text: $panel.title)
                    .font(.headline)
                    .textFieldStyle(.plain)
                Picker("Tipo", selection: $panel.kind) {
                    ForEach(ChartKind.allCases) { kind in
                        Text(kind.title).tag(kind)
                    }
                }
                .labelsHidden()
                .frame(width: 170)
                Picker("Cores", selection: $panel.colorMode) {
                    ForEach(ColorMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .labelsHidden()
                .frame(width: 170)
                Button(role: .destructive) {
                    store.removePanel(panel.id)
                } label: {
                    Image(systemName: "trash")
                }
                .buttonStyle(.borderless)
                Spacer(minLength: 12)
                if panel.kind != .heatmap {
                    headerMetrics
                }
                Toggle("Escala customizada", isOn: Binding(
                    get: { panel.usesCustomScale },
                    set: { value in
                        store.captureBeforeEdit()
                        panel.usesCustomScale = value
                    }
                ))
                .toggleStyle(.checkbox)
                Toggle("Log", isOn: Binding(
                    get: { panel.logScale },
                    set: { value in
                        store.captureBeforeEdit()
                        panel.logScale = value
                    }
                ))
                .toggleStyle(.checkbox)
                .help("Escala logarítmica: útil quando uma ferramenta ou modelo domina e esmaga os demais.")
                Toggle("Esconder zerados", isOn: Binding(
                    get: { panel.hideZeroTools },
                    set: { value in
                        store.captureBeforeEdit()
                        panel.hideZeroTools = value
                    }
                ))
                .toggleStyle(.checkbox)
                .help("Tira do gráfico as ferramentas sem tokens neste período.")
                Button {
                    ChartExport.png(from: exportBody, name: panel.title)
                } label: {
                    Label("Exportar", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(.bordered)
            }

            if panel.usesCustomScale {
                scaleFields
            }

            if store.settings.showPanelTools, showToolPicker {
                ToolPicker(
                    store: store,
                    selected: Binding(
                        get: { panel.tools },
                        set: { store.setToolsOnAllPanels($0) }
                    ),
                    range: panelRange
                )
            }
            chart
                .frame(maxWidth: .infinity)
                .frame(minHeight: panel.kind == .heatmap ? nil : 320)
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 16).fill(store.settings.theme.card))
    }

    private var panelRange: ClosedRange<Date> {
        store.resolvedRange(panel: panel)
    }

    private var scaleFields: some View {
        HStack(alignment: .center, spacing: 12) {
            Picker("Período", selection: $panel.scalePreset) {
                ForEach(PeriodPreset.allCases) { preset in
                    Text(preset.title).tag(preset)
                }
            }
            .frame(width: 160)
            .onChange(of: panel.scalePreset) { _, preset in
                if preset != .custom {
                    let now = Date()
                    panel.scaleTo = now
                    panel.scaleFrom = Aggregation.range(preset: preset, from: now, to: now, now: now).lowerBound
                }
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
                }
            ))
            .help("Remove um período longo sem dados no começo. Não altera se houver só um ponto.")
            Spacer(minLength: 0)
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

    private var headerMetrics: some View {
        let totals = store.totals(range: panelRange, tools: store.sharedTools.isEmpty ? panel.tools : store.sharedTools)
        return HStack(alignment: .firstTextBaseline, spacing: 14) {
            headerMetric("IN", totals.input)
            headerMetric("OUT", totals.output)
            headerMetric("TOTAL", totals.total)
        }
        .help("Tokens das ferramentas selecionadas neste painel e período")
    }

    private func headerMetric(_ title: String, _ value: Int) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(title)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
            Text(compact(value))
                .font(.subheadline.monospacedDigit().weight(.semibold))
        }
    }

    @ViewBuilder
    private var chart: some View {
        switch panel.kind {
        case .heatmap:
            HeatmapView(store: store, range: panelRange, tools: store.plottedTools(in: panel, range: panelRange), colorMode: panel.colorMode, settings: store.settings)
        case .line:
            SeriesChart(store: store, panel: panel, range: panelRange, mark: .line)
        case .bar:
            SeriesChart(store: store, panel: panel, range: panelRange, mark: .bar)
        case .cumulative:
            CumulativeChart(store: store, panel: panel, range: panelRange)
        case .stackedTools:
            StackedToolChart(store: store, panel: panel, range: panelRange)
        case .models:
            ModelBarChart(store: store, panel: panel, range: panelRange)
        case .modelLines:
            ModelLineChart(store: store, panel: panel, range: panelRange)
        }
    }
}

struct ToolPicker: View {
    @Bindable var store: UsageStore
    @Binding var selected: Set<ToolID>
    var range: ClosedRange<Date>
    @State private var expanded = false
    @State private var rowWidth: CGFloat = 900

    var body: some View {
        let totals = store.inventoryByTool(range: range)
        let tools = visibleTools(totals: totals)
        collapsedRow(tools: tools, totals: totals)
            .frame(height: 46)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(8)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
            .overlay(alignment: .top) {
                if expanded {
                    expandedCard(tools: tools, totals: totals)
                }
            }
            .onGeometryChange(for: CGFloat.self) { proxy in
                proxy.size.width
            } action: { newWidth in
                rowWidth = newWidth
            }
            .animation(.snappy, value: expanded)
            .zIndex(expanded ? 2 : 0)
    }

    private func collapsedRow(tools: [ToolID], totals: [ToolID: (input: Int, output: Int, total: Int)]) -> some View {
        HStack(spacing: 8) {
            ForEach(Array(tools.prefix(fitCount(totalCount: tools.count)))) { tool in
                toolChip(tool, totals: totals)
            }
            let hidden = tools.count - fitCount(totalCount: tools.count)
            if hidden > 0 {
                Button {
                    withAnimation(.snappy) { expanded = true }
                } label: {
                    Label("Mais \(hidden)", systemImage: "chevron.down")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help("Mostra o restante das ferramentas por cima do gráfico.")
            }
            Spacer(minLength: 0)
        }
    }

    private func expandedCard(tools: [ToolID], totals: [ToolID: (input: Int, output: Int, total: Int)]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Spacer()
                Button {
                    withAnimation(.snappy) { expanded = false }
                } label: {
                    Label("Recolher", systemImage: "chevron.up")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 210, maximum: 300), spacing: 8)],
                alignment: .leading,
                spacing: 8
            ) {
                ForEach(tools) { tool in
                    toolChip(tool, totals: totals)
                }
            }
        }
        .padding(10)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
    }

    private func fitCount(totalCount: Int) -> Int {
        let fitsWithoutMais = max(1, Int(max(200, rowWidth - 20) / 220))
        if totalCount <= fitsWithoutMais {
            return totalCount
        }
        return max(1, Int(max(200, rowWidth - 100 - 20) / 220))
    }

    private func toolChip(_ tool: ToolID, totals: [ToolID: (input: Int, output: Int, total: Int)]) -> some View {
        let on = selected.contains(tool)
        let installed = store.statuses.first { $0.tool == tool }?.available ?? false
        let globallyOff = !store.isToolEnabled(tool)
        let usable = installed && !globallyOff
        let hasData = (totals[tool]?.total ?? 0) > 0
        let toolTotals = totals[tool] ?? (0, 0, 0)
        let color = Palette.color(for: tool, settings: store.settings)
        return HStack(alignment: .center, spacing: 8) {
            Toggle("Selecionar \(tool.title)", isOn: Binding(
                get: { on },
                set: { enabled in
                    store.beginChipEdit()
                    if enabled {
                        selected.insert(tool)
                    } else if selected.count > 1 {
                        selected.remove(tool)
                    }
                }
            ))
            .labelsHidden()
            .toggleStyle(.switch)
            .controlSize(.mini)
            .tint(color)
            .disabled(!usable)
            VStack(alignment: .leading, spacing: 1) {
                Text(tool.title)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
                    .truncationMode(.tail)
                Text("IN \(compact(toolTotals.input))  ·  OUT \(compact(toolTotals.output))")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(width: 150, alignment: .leading)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(color.opacity(on ? 0.20 : 0.10))
        )
        .opacity(usable && hasData ? 1 : 0.45)
        .help(chipHelp(tool, installed: installed, globallyOff: globallyOff))
    }

    private func chipHelp(_ tool: ToolID, installed: Bool, globallyOff: Bool) -> String {
        if !installed {
            return "\(tool.title) não está instalada neste Mac"
        }
        if globallyOff {
            return "\(tool.title) está desligada na barra lateral"
        }
        return tool.title
    }

    private func visibleTools(totals: [ToolID: (input: Int, output: Int, total: Int)]) -> [ToolID] {
        let usage: (ToolID) -> Int = { store.periodInventoryByTool[$0]?.total ?? 0 }
        let present = ToolID.allCases.filter { tool in
            let status = store.statuses.first { $0.tool == tool }
            return (status?.available ?? false) || (status?.eventCount ?? 0) > 0
        }
        var tools = store.settings.showNotInstalled ? Array(ToolID.allCases) : present
        for tool in selected where !tools.contains(tool) {
            tools.append(tool)
        }
        return ToolOrder.sorted(tools, mode: store.settings.toolSort, custom: store.settings.customToolOrder, usage: usage)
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
        let sparse = store.buckets(range: range, tools: Set(tools))
        let points = mark == .line
            ? Aggregation.denseBuckets(from: sparse, range: range, tools: Set(tools))
            : sparse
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
                    case .bar:
                        BarMark(
                            x: .value("Quando", point.date),
                            y: .value("Tokens", point.tokens)
                        )
                        .foregroundStyle(by: .value("Ferramenta", tool.title))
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
        .chartYScale(domain: chartYDomain(mark == .bar ? maxDailySum(points) : (points.map(\.tokens).max() ?? 0), log: panel.logScale), type: panel.logScale ? .log : .linear)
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
                    y: .value("Acumulado", chartYValue(point.tokens, log: panel.logScale))
                )
                .foregroundStyle(color.opacity(0.18))
                LineMark(
                    x: .value("Quando", point.date),
                    y: .value("Acumulado", chartYValue(point.tokens, log: panel.logScale))
                )
                .foregroundStyle(color)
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
                BarMark(
                    x: .value("Quando", point.date),
                    y: .value("Tokens", point.tokens)
                )
                .foregroundStyle(by: .value("Ferramenta", point.tool.title))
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
        .chartYScale(domain: chartYDomain(maxDailySum(points), log: panel.logScale), type: panel.logScale ? .log : .linear)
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
    @State private var hoverName: String?

    var body: some View {
        let tools = store.plottedTools(in: panel, range: range)
        let rows = store.modelBars(range: range, tools: tools, limit: store.settings.modelBarLimit)
        let namedTotal = store.modelGrandTotal(range: range, tools: tools)
        if rows.isEmpty {
            Text("Nenhum modelo com tokens neste período.")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, minHeight: 160, alignment: .leading)
        } else {
            Chart {
                ForEach(rows, id: \.name) { row in
                    BarMark(
                        x: .value("Modelo", row.name),
                        y: .value("Tokens", row.tokens)
                    )
                    .foregroundStyle(barColor.opacity(hoverName == nil || hoverName == row.name ? 1 : 0.35))
                    .annotation(position: .top) {
                        Text("\(TokenFormat.people(row.tokens)) · \(TokenFormat.percent(row.tokens, of: namedTotal))")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .chartXAxis {
                AxisMarks { value in
                    AxisGridLine()
                    AxisValueLabel(anchor: rows.count > 8 ? .topTrailing : .top) {
                        if let name = value.as(String.self) {
                            Text(name)
                                .font(.caption)
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .rotationEffect(.degrees(rows.count > 8 ? -40 : 0))
                        }
                    }
                }
            }
            .chartYScale(domain: chartYDomain(rows.first?.tokens ?? 0, log: panel.logScale), type: panel.logScale ? .log : .linear)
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
            .chartOverlay { proxy in
                GeometryReader { geo in
                    if let plotAnchor = proxy.plotFrame {
                        let frame = geo[plotAnchor]
                        let band = frame.width / CGFloat(max(rows.count, 1))
                        Rectangle()
                            .fill(.clear)
                            .contentShape(Rectangle())
                            .onContinuousHover { phase in
                                switch phase {
                                case .active(let location):
                                    let offset = location.x - frame.origin.x
                                    let index = offset < 0 ? -1 : Int((offset / band).rounded(.down))
                                    let newName = (index >= 0 && index < rows.count) ? rows[index].name : nil
                                    if newName != hoverName {
                                        hoverName = newName
                                    }
                                case .ended:
                                    hoverName = nil
                                }
                            }
                        if let hoverName, let row = rows.first(where: { $0.name == hoverName }) {
                            let index = rows.firstIndex(where: { $0.name == hoverName }) ?? 0
                            let xPos = frame.origin.x + (CGFloat(index) + 0.5) * band
                            modelHoverCard(row, total: namedTotal)
                                .position(x: min(max(xPos, frame.minX + 90), frame.maxX - 90), y: frame.minY + 26)
                        }
                    }
                }
            }
        }
    }

    private func modelHoverCard(_ row: ModelStat, total: Int) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(row.name)
                .font(.caption.weight(.semibold))
            HStack(spacing: 8) {
                Text(TokenFormat.people(row.tokens))
                    .font(.caption2.monospacedDigit())
                Text(TokenFormat.percent(row.tokens, of: total))
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .padding(8)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
        .shadow(radius: 2)
    }

    private var barColor: Color {
        switch panel.colorMode {
        case .brand: store.settings.theme.accent
        case .discreteBlue: Color(hex: 0x3B82F6)
        case .discreteGreen: Color(hex: 0x22C55E)
        case .github: Color(hex: 0x26A641)
        case .fire: Color(hex: 0xF97316)
        case .ice: Color(hex: 0x22D3EE)
        case .mono: .secondary
        }
    }
}

struct ModelLineChart: View {
    var store: UsageStore
    var panel: ChartPanel
    var range: ClosedRange<Date>
    @State private var hoverDate: Date?

    var body: some View {
        let tools = store.plottedTools(in: panel, range: range)
        let points = store.modelBuckets(range: range, tools: tools, limit: store.settings.modelBarLimit)
        if points.isEmpty {
            Text("Nenhum modelo com tokens neste período.")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, minHeight: 160, alignment: .leading)
        } else {
            let pointsByModel = Dictionary(grouping: points, by: \.model)
            let models = Set(pointsByModel.keys)
            let dense = Aggregation.denseModelPoints(from: points, range: range, models: models)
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
            HStack(spacing: 6) {
                Text("Menos").font(.caption2).foregroundStyle(.secondary)
                ForEach(Array(steps.enumerated()), id: \.offset) { _, color in
                    RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 11, height: 11)
                }
                Text("Mais").font(.caption2).foregroundStyle(.secondary)
                Spacer()
            }
            HStack(alignment: .top, spacing: 24) {
                insightModelsBlock("Mais usados", info.topModels)
                insightModelsBlock("Uso recente (\(info.recentWindowDays) dias)", info.recentModels)
                Spacer(minLength: 12)
                insightBlock("Maior sequência", "\(info.longestStreak) dias")
                insightBlock("Sequência atual", "\(info.currentStreak) dias")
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

    func body(content: Content) -> some View {
        content.chartOverlay { proxy in
            GeometryReader { geo in
                Rectangle()
                    .fill(.clear)
                    .contentShape(Rectangle())
                    .onContinuousHover { phase in
                        switch phase {
                        case .active(let location):
                            if let plotAnchor = proxy.plotFrame {
                                let origin = geo[plotAnchor].origin.x
                                if let date = proxy.value(atX: location.x - origin, as: Date.self),
                                   let snapped = nearestDate(to: date, in: dates),
                                   snapped != hoverDate {
                                    hoverDate = snapped
                                }
                            }
                        case .ended:
                            hoverDate = nil
                        }
                    }
                if let hoverDate, let plotAnchor = proxy.plotFrame, let xPos = proxy.position(forX: hoverDate) {
                    let frame = geo[plotAnchor]
                    card(hoverDate)
                        .position(
                            x: min(max(frame.minX + xPos, frame.minX + 90), frame.maxX - 90),
                            y: frame.minY + 30
                        )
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
    let upper = max(Double(maxValue) * 1.1, 1.0)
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
