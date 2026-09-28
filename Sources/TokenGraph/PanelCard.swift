import SwiftUI
import TokenGraphCore

struct PanelCard: View {
    @Bindable var store: UsageStore
    @Binding var panel: ChartPanel

    @FocusState private var titleFocused: Bool
    @State private var titleEditCaptured = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Button {
                    edit(\.isCollapsed).wrappedValue = !panel.isCollapsed
                } label: {
                    Image(systemName: panel.isCollapsed ? "chevron.right" : "chevron.down")
                }
                .buttonStyle(.borderless)
                .help(panel.isCollapsed ? "Expandir painel" : "Recolher painel")
                TextField("Titulo", text: Binding(
                    get: { panel.title },
                    set: { value in
                        guard value != panel.title else { return }
                        store.editPanel(panel.id, keyPath: \.title, value: value, captureUndo: !titleEditCaptured)
                        titleEditCaptured = true
                    }
                ))
                .focused($titleFocused)
                .onChange(of: titleFocused) { _, _ in titleEditCaptured = false }
                .onSubmit { titleFocused = false }
                .font(.headline)
                .textFieldStyle(.plain)
                .frame(minWidth: 80, maxWidth: .infinity)
                if panel.kind != .heatmap && ![.skillUsage, .skillByTool, .skillByModel].contains(panel.kind) {
                    ViewThatFits(in: .horizontal) {
                        headerMetrics
                        headerMetric(
                            "TOTAL",
                            store.totals(range: panelRange, tools: store.plottedTools(in: panel, range: panelRange))
                                .total)
                    }
                }
                Menu {
                    Button("Exportar PNG", systemImage: "square.and.arrow.up") {
                        Task { @MainActor in
                            // Skills vem de carga assincrona: sem esperar aqui o
                            // PNG sairia sem os dados.
                            await store.ensureSkillEvents()
                            ChartExport.png(from: exportBody, name: panel.title)
                        }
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
                    store.movePanelUp(panel.id)
                } label: {
                    Image(systemName: "arrow.up")
                }
                .buttonStyle(.borderless)
                .disabled(store.panels.first?.id == panel.id)
                .opacity(store.panels.first?.id == panel.id ? 0.3 : 1)
                .help("Mover grafico para cima")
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
                if panel.kind == .line || panel.kind == .modelLines {
                    Text(Aggregation.granularity(for: panelRange) == .hour ? "Tokens por hora" : "Tokens por dia")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .help(
                            """
                                Pontos marcam intervalos com consumo registrado. Intervalos sem \
                                registros aparecem como zero.
                                """
                        )
                }
                chart
                    .frame(maxWidth: .infinity)
                    // Skills mede o proprio conteudo (poucos itens = painel
                    // curto, sem area vazia embaixo); heatmap e barras por
                    // modelo tambem dispensam altura minima.
                    .frame(
                        minHeight: panel.kind == .heatmap || panel.kind == .models
                            || panel.kind.isSkills ? nil : 320)
                Text(periodoCaption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 16).fill(store.settings.theme.card))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(store.settings.theme.cardBorder, lineWidth: 1))
    }

    private func edit<Value: Equatable>(_ keyPath: WritableKeyPath<ChartPanel, Value>) -> Binding<Value> {
        Binding(get: { panel[keyPath: keyPath] }, set: { value in
            guard panel[keyPath: keyPath] != value else { return }
            titleEditCaptured = false
            store.editPanel(panel.id, keyPath: keyPath, value: value)
        })
    }

    private var panelPickers: some View {
        HStack(spacing: 12) {
            Picker("Tipo", selection: edit(\.kind)) {
                ForEach(ChartKind.allCases) { Text($0.title).tag($0) }
            }
            if !panel.kind.usesModels && ![.skillUsage, .skillByTool, .skillByModel].contains(panel.kind) {
                Picker("Cores", selection: edit(\.colorMode)) {
                    ForEach(ColorMode.allCases) { Text($0.title).tag($0) }
                }
            }
            if panel.kind.usesModels {
                ModelPinMenu(store: store, panel: panel, range: panelRange)
            }
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private var panelToggles: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) { rangeToggles; displayToggles }
                .fixedSize(horizontal: true, vertical: false)
            VStack(alignment: .leading, spacing: 8) { rangeToggles; displayToggles }
        }
        .toggleStyle(.checkbox)
    }

    private var rangeToggles: some View {
        HStack(spacing: 12) {
            if ![.skillUsage, .skillByTool, .skillByModel].contains(panel.kind) {
                Toggle("Periodo proprio", isOn: edit(\.usesCustomScale))
            }
            if ![.skillUsage, .skillByTool, .skillByModel].contains(panel.kind) {
                Toggle("Cortar inicio vazio", isOn: edit(\.bestFit))
                    .help("Remove o trecho inicial sem dados. Mantem o periodo quando ha menos de dois eventos.")
            }
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private var displayToggles: some View {
        HStack(spacing: 12) {
            if panel.kind != .heatmap && ![.skillUsage, .skillByTool, .skillByModel].contains(panel.kind) {
                Toggle("Log", isOn: edit(\.logScale))
                    .help("Escala logaritmica. Barras positivas agrupadas com base em 1.")
            }
            Toggle("Esconder zerados", isOn: edit(\.hideZeroTools))
        }
        .fixedSize(horizontal: true, vertical: false)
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
        Picker("Periodo", selection: edit(\.scalePreset)) {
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
    }

    private var exportBody: some View {
        VStack(spacing: 12) {
            Text(panel.title).font(.title2.weight(.semibold))
            Text(periodoCaption)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            exportChart.frame(
                height: [.heatmap, .skillUsage, .skillByTool, .skillByModel].contains(panel.kind)
                    ? nil : 360)
        }
        .padding(20)
        .frame(width: 1200)
        .background(store.settings.theme.background)
        .preferredColorScheme(store.settings.theme.colorScheme)
    }

    @ViewBuilder
    private var chart: some View {
        PanelChartBody(store: store, panel: panel, range: panelRange)
    }
}

extension PanelCard {
    /// Grafico do PNG: variantes sem ScrollView/material, que o ImageRenderer
    /// nao renderiza (a grade do heatmap e as legendas dos verticais sairiam
    /// vazias).
    @ViewBuilder
    private var exportChart: some View {
        switch panel.kind {
        case .heatmap:
            HeatmapView(
                store: store, range: panelRange, tools: store.plottedTools(in: panel, range: panelRange),
                colorMode: panel.colorMode, settings: store.settings, isExport: true)
        case .modelsVertical:
            VerticalModelBarChart(store: store, panel: panel, range: panelRange, isExport: true)
        case .toolsVertical:
            VerticalToolBarChart(store: store, panel: panel, range: panelRange, isExport: true)
        case .skillUsage, .skillByTool, .skillByModel:
            SkillUsageChart(store: store, panel: panel, range: panelRange, isExport: true)
        default:
            PanelChartBody(store: store, panel: panel, range: panelRange)
        }
    }

    /// Periodo resolvido do painel, visivel no rodape do grafico e no PNG
    /// exportado: sem ele, a imagem solta nao diz a que periodo se refere.
    private var periodoCaption: String {
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        formatter.timeStyle = .short
        let range = panelRange
        return "Período: \(formatter.string(from: range.lowerBound)) → \(formatter.string(from: range.upperBound))"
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
}
