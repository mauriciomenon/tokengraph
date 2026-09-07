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
                    Text(store.loadedFromCache ? "cache" : "disco e APIs")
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
                            Text("\(status.tool.title): \(status.warning ?? status.detail ?? "")")
                                .font(.caption)
                                .foregroundStyle(.orange)
                        }
                    }
                }
                if let error = store.lastError {
                    Text(error).font(.caption).foregroundStyle(.orange)
                }
                if store.isRefreshingDisk {
                    Text("Lendo disco e APIs em segundo plano...")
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
        return "alteracoes locais e Cursor"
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
            Text("TOTAL do periodo selecionado")
                .font(.caption2)
                .foregroundStyle(.secondary)
            Picker("Ordenar", selection: $store.settings.toolSort) {
                ForEach(ToolSortMode.allCases) { mode in
                    Text(mode == .usage ? "TOTAL do periodo" : mode.title).tag(mode)
                }
            }
            .help("Ordem por uso considera o TOTAL do periodo selecionado")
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
                Text(status.tool.title)
                    .lineLimit(1)
                Spacer()
                VStack(alignment: .trailing, spacing: 1) {
                    Text("TOTAL").font(.caption2).foregroundStyle(.secondary)
                    Text(compact(period.total)).font(.headline.monospacedDigit())
                    Text("IN \(compact(period.input))")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                    Text("OUT \(compact(period.output))")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                .font(.caption.monospacedDigit().weight(.medium))
            }
            if let detail = status.detail {
                Text(detail)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let warning = status.warning {
                Text(warning).font(.caption2).foregroundStyle(.orange)
            }
        }
        .opacity(enabled ? 1 : 0.45)
        .help("\(status.eventCount.formatted(.number)) eventos no disco")
    }
}

struct PanelCard: View {
    @Bindable var store: UsageStore
    @Binding var panel: ChartPanel
    var showToolPicker = false

    @FocusState private var titleFocused: Bool
    @State private var titleEditCaptured = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Button {
                    store.setPanelCollapsed(panel.id, collapsed: !panel.isCollapsed)
                } label: {
                    Image(systemName: panel.isCollapsed ? "chevron.right" : "chevron.down")
                }
                .buttonStyle(.borderless)
                .help(panel.isCollapsed ? "Expandir painel" : "Recolher painel")
                TextField("Titulo", text: Binding(
                    get: { panel.title },
                    set: { value in
                        guard value != panel.title else { return }
                        if !titleEditCaptured {
                            store.captureBeforeEdit()
                            titleEditCaptured = true
                        }
                        panel.title = value
                    }
                ))
                .focused($titleFocused)
                .onChange(of: titleFocused) { _, _ in titleEditCaptured = false }
                .onSubmit { titleFocused = false }
                .font(.headline)
                .textFieldStyle(.plain)
                .frame(minWidth: 80, maxWidth: .infinity)
                if panel.kind != .heatmap {
                    ViewThatFits(in: .horizontal) {
                        headerMetrics
                        headerMetric("TOTAL", store.totals(range: panelRange, tools: store.plottedTools(in: panel, range: panelRange)).total)
                    }
                }
                Menu {
                    Button("Exportar PNG", systemImage: "square.and.arrow.up") {
                        ChartExport.png(from: exportBody, name: panel.title)
                    }
                    Divider()
                    Button("Excluir configuracao do painel", systemImage: "trash", role: .destructive) {
                        store.removePanel(panel.id)
                    }
                    .help("Exclui apenas a configuracao deste painel. Dados de uso sao preservados.")
                } label: {
                    Image(systemName: "ellipsis")
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .help("Exportar ou excluir apenas a configuracao do painel")
                Button {
                    store.closePanel(panel.id)
                } label: {
                    Image(systemName: "xmark")
                }
                .buttonStyle(.borderless)
                .help("Fechar painel preservando configuracao. Reabra no menu Paineis.")
            }
            if !panel.isCollapsed {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) { panelPickers; Spacer(minLength: 0); panelToggles }
                    VStack(alignment: .leading, spacing: 10) { panelPickers; panelToggles }
                }
                if panel.usesCustomScale { scaleFields }
                if store.settings.showPanelTools, showToolPicker {
                    ToolPicker(
                        store: store,
                        selected: Binding(get: { store.sharedTools }, set: { store.setToolsOnAllPanels($0) }),
                        range: panelRange
                    )
                }
                chart
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: panel.kind == .heatmap || panel.kind == .models ? nil : 320)
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 16).fill(store.settings.theme.card))
    }

    private func edit<Value: Equatable>(_ keyPath: WritableKeyPath<ChartPanel, Value>) -> Binding<Value> {
        Binding(get: { panel[keyPath: keyPath] }, set: { value in
            guard panel[keyPath: keyPath] != value else { return }
            titleEditCaptured = false
            store.captureBeforeEdit()
            panel[keyPath: keyPath] = value
        })
    }

    private var panelPickers: some View {
        HStack(spacing: 12) {
            Picker("Tipo", selection: edit(\.kind)) {
                ForEach(ChartKind.allCases) { Text($0.title).tag($0) }
            }
            Picker("Cores", selection: edit(\.colorMode)) {
                ForEach(ColorMode.allCases) { Text($0.title).tag($0) }
            }
        }
        .frame(maxWidth: 440)
    }

    private var panelToggles: some View {
        HStack(spacing: 12) {
            Toggle("Periodo proprio", isOn: edit(\.usesCustomScale))
            if panel.kind != .heatmap {
                Toggle("Log", isOn: edit(\.logScale))
                    .help("Escala logaritmica. Barras positivas agrupadas com base em 1.")
            }
            Toggle("Esconder zerados", isOn: edit(\.hideZeroTools))
        }
        .toggleStyle(.checkbox)
        .fixedSize()
    }

    private var panelRange: ClosedRange<Date> {
        store.resolvedRange(panel: panel)
    }

    private var scaleFields: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) { scaleControls }
            VStack(alignment: .leading, spacing: 10) { scaleControls }
        }
    }

    @ViewBuilder private var scaleControls: some View {
        Picker("Periodo", selection: Binding(
            get: { panel.scalePreset },
            set: { preset in
                guard preset != panel.scalePreset else { return }
                titleEditCaptured = false
                store.captureBeforeEdit()
                panel.scalePreset = preset
                if preset != .custom {
                    let now = Date()
                    panel.scaleTo = now
                    panel.scaleFrom = Aggregation.range(preset: preset, from: now, to: now, now: now).lowerBound
                }
            }
        )) {
            ForEach(PeriodPreset.allCases) { preset in
                Text(preset.title).tag(preset)
            }
        }
        .frame(width: 160)
        DatePicker("De", selection: edit(\.scaleFrom), displayedComponents: [.date, .hourAndMinute])
            .disabled(panel.scalePreset != .custom)
            .opacity(panel.scalePreset == .custom ? 1 : 0.45)
        DatePicker("Até", selection: edit(\.scaleTo), displayedComponents: [.date, .hourAndMinute])
            .disabled(panel.scalePreset != .custom)
            .opacity(panel.scalePreset == .custom ? 1 : 0.45)
        Toggle("Best fit", isOn: edit(\.bestFit))
        .help("Remove um período longo sem dados no começo. Não altera se houver só um ponto.")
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
        let totals = store.totals(range: panelRange, tools: store.plottedTools(in: panel, range: panelRange))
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
        let installed = store.isToolInstalled(tool)
        let globallyOff = !store.isToolEnabled(tool, range: range)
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
            if store.settings.disabledTools.contains(tool.rawValue) {
                return "\(tool.title) foi desligada na barra lateral"
            }
            return "\(tool.title) sem tokens neste periodo. Pode ser ligada na barra lateral."
        }
        return tool.title
    }

    private func visibleTools(totals: [ToolID: (input: Int, output: Int, total: Int)]) -> [ToolID] {
        let usage: (ToolID) -> Int = { totals[$0]?.total ?? 0 }
        let present = ToolID.allCases.filter { store.isToolInstalled($0) }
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
