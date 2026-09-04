import Charts
import SwiftUI
import TokenGrafosCore

public struct ContentView: View {
    @Bindable var store: UsageStore
    @Environment(\.colorScheme) private var colorScheme

    public init(store: UsageStore) {
        self.store = store
    }

    public var body: some View {
        NavigationSplitView {
            SidebarView(store: store)
                .navigationSplitViewColumnWidth(min: 280, ideal: 320, max: 380)
        } detail: {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 24) {
                    ForEach($store.panels) { $panel in
                        PanelCard(store: store, panel: $panel)
                    }
                }
                .padding(24)
            }
            .background(Color(nsColor: .windowBackgroundColor))
        }
        .navigationTitle("TokenGrafos")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Atualizar") {
                    Task { await store.reload() }
                }
                .disabled(store.isLoading)
            }
            ToolbarItem(placement: .primaryAction) {
                Button("Novo painel") {
                    store.addPanel()
                }
            }
        }
        .overlay {
            if store.isLoading {
                ProgressView("Lendo uso local…")
                    .padding()
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
            }
        }
        .task {
            await store.reload()
        }
    }
}

struct SidebarView: View {
    @Bindable var store: UsageStore

    var body: some View {
        Form {
            Section("Período") {
                Picker("Preset", selection: $store.preset) {
                    ForEach(PeriodPreset.allCases) { preset in
                        Text(preset.title).tag(preset)
                    }
                }
                .onChange(of: store.preset) { _, newValue in
                    store.applyPreset(newValue)
                }
                DatePicker("De", selection: $store.customFrom, displayedComponents: [.date, .hourAndMinute])
                    .onChange(of: store.customFrom) { _, _ in
                        store.preset = .custom
                    }
                DatePicker("Até", selection: $store.customTo, displayedComponents: [.date, .hourAndMinute])
                    .onChange(of: store.customTo) { _, _ in
                        store.preset = .custom
                    }
                Text(rangeCaption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Ferramentas neste Mac") {
                ForEach(store.statuses, id: \.tool) { status in
                    HStack {
                        Circle()
                            .fill(Palette.brand(for: status.tool))
                            .frame(width: 8, height: 8)
                        Text(status.tool.title)
                        Spacer()
                        Text(status.eventCount.formatted(.number))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    if let warning = status.warning {
                        Text(warning)
                            .font(.caption2)
                            .foregroundStyle(.orange)
                    }
                }
            }

            Section("Painéis") {
                Text("Cada painel escolhe o tipo de gráfico e quantas ferramentas entram. 2 e 3 no layout inicial são só exemplo. Os painéis ficam empilhados na mesma janela.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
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
}

struct PanelCard: View {
    @Bindable var store: UsageStore
    @Binding var panel: ChartPanel
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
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
                .frame(width: 210)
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

            ToolPicker(selected: $panel.tools, available: store.availableTools)

            metricsBar

            chart
                .frame(minHeight: panel.kind == .heatmap ? 240 : 280)
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 16).fill(Color(nsColor: .controlBackgroundColor)))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(Color.primary.opacity(0.06), lineWidth: 1)
        )
    }

    private var metricsBar: some View {
        let totals = Aggregation.totals(events: store.events, range: store.range, tools: panel.tools)
        return HStack(spacing: 18) {
            metric("Input", totals.input)
            metric("Output", totals.output)
            metric("Total", totals.total)
            Text("\(panel.tools.count) ferramenta(s)")
                .font(.caption)
                .foregroundStyle(.secondary)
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
            HeatmapView(
                events: store.events,
                range: store.range,
                tools: panel.tools,
                colorMode: panel.colorMode
            )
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
    @Binding var selected: Set<ToolID>
    var available: Set<ToolID>

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Ferramentas neste gráfico")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Stepper(
                    "Quantidade: \(selected.count)",
                    onIncrement: { grow() },
                    onDecrement: { shrink() }
                )
                .fixedSize()
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 130), spacing: 8)], alignment: .leading, spacing: 8) {
                ForEach(ToolID.allCases) { tool in
                    let on = selected.contains(tool)
                    Button {
                        if on {
                            selected.remove(tool)
                        } else {
                            selected.insert(tool)
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Circle().fill(Palette.brand(for: tool)).frame(width: 8, height: 8)
                            Text(tool.title)
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(
                            Capsule().fill(on ? Palette.brand(for: tool).opacity(0.18) : Color.primary.opacity(0.05))
                        )
                    }
                    .buttonStyle(.plain)
                    .opacity(available.contains(tool) || available.isEmpty ? 1 : 0.45)
                }
            }
        }
    }

    private func grow() {
        let remaining = ToolID.allCases.filter { !selected.contains($0) }
        if let next = remaining.first {
            selected.insert(next)
        }
    }

    private func shrink() {
        if let last = selected.sorted(by: { $0.rawValue < $1.rawValue }).last, selected.count > 1 {
            selected.remove(last)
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
            Palette.seriesColor(for: tool, index: index, mode: panel.colorMode)
        })
        .chartLegend(.visible)
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 6))
        }
    }
}

struct CumulativeChart: View {
    var store: UsageStore
    var panel: ChartPanel

    var body: some View {
        let points = Aggregation.cumulative(
            from: Aggregation.buckets(events: store.events, range: store.range, tools: panel.tools)
        )
        Chart(points, id: \.date) { point in
            AreaMark(
                x: .value("Quando", point.date),
                y: .value("Acumulado", point.tokens)
            )
            .foregroundStyle(Palette.discreteHigh.opacity(0.18))
            LineMark(
                x: .value("Quando", point.date),
                y: .value("Acumulado", point.tokens)
            )
            .foregroundStyle(panel.colorMode == .brand ? Palette.brand(for: panel.tools.sorted { $0.title < $1.title }.first ?? .cursor) : Palette.discreteHigh)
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
            Palette.seriesColor(for: tool, index: index, mode: panel.colorMode)
        })
    }
}

struct HeatmapView: View {
    var events: [TokenEvent]
    var range: ClosedRange<Date>
    var tools: Set<ToolID>
    var colorMode: ColorMode
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let grid = Aggregation.heatmapCells(events: events, range: range, tools: tools)
        let steps = Palette.heatmapSteps(for: tools, mode: colorMode, scheme: colorScheme)
        let empty = colorScheme == .dark ? Palette.emptyDark : Palette.emptyLight
        VStack(alignment: .leading, spacing: 8) {
            GeometryReader { geo in
                let cell = max(8, min(14, geo.size.width / CGFloat(max(grid.columns, 1)) - 2))
                HStack(alignment: .top, spacing: 6) {
                    VStack(alignment: .trailing, spacing: 2) {
                        ForEach(Array(grid.rowLabels.enumerated()), id: \.offset) { _, label in
                            Text(label)
                                .font(.system(size: 8))
                                .foregroundStyle(.secondary)
                                .frame(height: cell)
                        }
                    }
                    Canvas { context, _ in
                        for item in grid.cells {
                            let x = CGFloat(item.weekIndex) * (cell + 2)
                            let y = CGFloat(item.rowIndex) * (cell + 2)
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
                    .frame(width: CGFloat(grid.columns) * (cell + 2), height: CGFloat(grid.rows) * (cell + 2))
                }
            }
            .frame(height: max(160, CGFloat(grid.rows) * 16))
            HStack(spacing: 4) {
                Text("Menos").font(.caption2).foregroundStyle(.secondary)
                ForEach(Array(steps.enumerated()), id: \.offset) { _, color in
                    RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 10, height: 10)
                }
                Text("Mais").font(.caption2).foregroundStyle(.secondary)
            }
        }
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
