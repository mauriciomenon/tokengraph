import SwiftUI
import TokenGraphCore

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
                    DisclosureGroup {
                        ForEach(store.warningStatuses, id: \.tool) { status in
                            DisclosureGroup(status.tool.title) {
                                VStack(alignment: .leading, spacing: 4) {
                                    let message = status.detail ?? status.warning ?? ""
                                    let prefix = status.tool.title + ": "
                                    Text(message.hasPrefix(prefix) ? String(message.dropFirst(prefix.count)) : message)
                                    if let warning = status.warning, status.detail != nil, warning != status.detail {
                                        Text(warning)
                                    }
                                }
                                .textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    } label: {
                        HStack {
                            Text("Avisos")
                            Spacer()
                            Text("\(store.warningStatuses.count)")
                                .monospacedDigit()
                        }
                    }
                    .foregroundStyle(.secondary)
                }
                if let error = store.lastError {
                    DisclosureGroup("Falha na leitura") {
                        Text(error).textSelection(.enabled)
                    }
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
            Label {
                Text(kind.title)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: kind.symbol)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(.bordered)
    }
}

struct SidebarToolsSection: View {
    @Bindable var store: UsageStore
    @State private var expansion = ToolExpansion.compact

    var body: some View {
        let groups = store.toolGroups(range: store.range)
        let tools = expansion == .compact ? Array(groups.installed.prefix(4)) : groups.installed
        let counts = Dictionary(uniqueKeysWithValues: store.statuses.map { ($0.tool, $0.eventCount) })
        Section("Ferramentas neste Mac") {
            Picker("Ordenar", selection: Binding(
                get: { store.settings.toolSort },
                set: { store.settings.toolSort = $0; store.saveSettings() }
            )) {
                ForEach(ToolSortMode.allCases) { mode in
                    Text(mode == .usage ? "TOTAL do periodo" : mode.title).tag(mode)
                }
            }
            .help("Ordem por uso considera o TOTAL do periodo selecionado")
            if tools.isEmpty {
                Text("Nenhuma ferramenta detectada neste Mac.")
                    .foregroundStyle(.secondary)
            }
            ForEach(tools) { tool in
                toolRow(tool, eventCount: counts[tool] ?? 0)
            }
            if expansion == .all, !groups.other.isEmpty {
                Text("Outras ferramentas")
                    .foregroundStyle(.secondary)
                ForEach(groups.other) { tool in
                    toolRow(tool, eventCount: counts[tool] ?? 0)
                }
            }
            if expansion == .compact, groups.installed.count > 4 {
                Button {
                    expansion = .installed
                } label: {
                    Label("Mais \(groups.installed.count - 4) instaladas", systemImage: "chevron.down")
                }
                .help("Mostra as demais ferramentas detectadas neste Mac")
            } else if expansion != .all, !groups.other.isEmpty {
                Button("Todas as ferramentas") { expansion = .all }
            }
            if expansion == .all {
                Button("Somente instaladas") { expansion = .installed }
            }
            if expansion != .compact {
                Button {
                    expansion = .compact
                } label: {
                    Label("Recolher", systemImage: "chevron.up")
                }
            }
        }
    }

    private func toolRow(_ tool: ToolID, eventCount: Int) -> some View {
        let enabled = store.isToolEnabled(tool)
        let color = Palette.color(for: tool, settings: store.settings)
        let period = store.periodInventoryByTool[tool] ?? TokenTotals()
        return HStack(alignment: .center, spacing: 8) {
            Toggle("Ligar \(tool.title)", isOn: Binding(
                get: { enabled },
                set: { store.setToolEnabled(tool, enabled: $0) }
            ))
            .labelsHidden()
            .toggleStyle(.switch)
            .controlSize(.mini)
            .tint(color)
            .disabled(!store.isToolAvailable(tool))
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(tool.title).lineLimit(1)
                    Spacer(minLength: 0)
                    Text("TOTAL \(compact(period.total))")
                        .font(.subheadline.monospacedDigit().weight(.medium))
                        .fixedSize()
                }
                Text("\(period.eventCount.formatted(.number)) eventos")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                Text("IN \(compact(period.input))  |  OUT \(compact(period.output))")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .opacity(enabled && store.isToolInstalled(tool) && period.total > 0 ? 1 : 0.45)
        .help("\(eventCount.formatted(.number)) eventos no disco")
    }
}
