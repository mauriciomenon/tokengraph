import SwiftUI
import TokenGraphCore

struct PanelCard: View {
    /// Esquema em uso no app: o export precisa dele porque o `ImageRenderer`
    /// nao herda o esquema da janela.
    @Environment(\.colorScheme) private var colorScheme

    @Bindable var store: UsageStore
    @Binding var panel: ChartPanel

    @FocusState private var titleFocused: Bool
    /// Rascunho do titulo. O campo escreve AQUI e so grava no store ao sair do
    /// foco ou no Enter: antes cada tecla virava uma edicao do painel (undo,
    /// debounce de layout e gravacao) e campo e store podiam divergir no meio da
    /// digitacao, que e como nasceu um titulo colado como "Mapa de caloreixe".
    @State private var titleDraft = ""
    @State private var editingTitle = false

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
                // O titulo so vira campo de texto quando o usuario clica nele. Campo
                // sempre presente recebia o foco inicial da janela e qualquer tecla
                // digitada ao abrir o app reescrevia o titulo ("Mapa de", "ficando").
                if editingTitle {
                    TextField("Titulo", text: $titleDraft)
                        .focused($titleFocused)
                        .onSubmit { titleFocused = false }
                        .onChange(of: titleFocused) { _, focado in
                            if !focado {
                                commitTitle()
                                editingTitle = false
                            }
                        }
                        .onAppear {
                            titleDraft = panel.title
                            titleFocused = true
                        }
                        .onExitCommand {
                            titleDraft = panel.title
                            titleFocused = false
                        }
                        .font(.headline)
                        .textFieldStyle(.plain)
                        .frame(minWidth: 80, maxWidth: .infinity)
                } else {
                    Text(panel.title)
                        .font(.headline)
                        .lineLimit(1)
                        .frame(minWidth: 80, maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                        .onTapGesture { editingTitle = true }
                        .help("Clique para renomear o painel")
                }
                if panel.kind != .heatmap && !panel.kind.isSkills {
                    ViewThatFits(in: .horizontal) {
                        headerMetrics
                        headerMetric(
                            "TOTAL",
                            store.totals(range: panelRange, tools: store.plottedTools(in: panel, range: panelRange))
                                .total)
                    }
                }
                Menu {
                    Button("Exportar PNG (com o tema)", systemImage: "square.and.arrow.up") {
                        exportar(modo: .themed)
                    }
                    Button("Exportar PNG (sem o tema, transparente)") {
                        exportar(modo: .transparent)
                    }
                    Divider()
                    Menu("Organizar todos os painéis", systemImage: "rectangle.3.group") {
                        ForEach(PanelOrganization.allCases) { criterio in
                            Button(criterio.title) { store.organizePanels(by: criterio) }
                        }
                    }
                    Divider()
                    Button("Excluir este painel", systemImage: "trash", role: .destructive) {
                        store.removePanel(panel.id)
                    }
                    .help(
                        "Remove este painel de vez, com título, cores e período. Os dados de uso não são apagados. "
                            + "Para só esconder, use o X.")
                } label: {
                    Image(systemName: "ellipsis")
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .help("Exportar, organizar os painéis ou excluir este painel")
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
                    store.movePanelDown(panel.id)
                } label: {
                    Image(systemName: "arrow.down")
                }
                .buttonStyle(.borderless)
                .disabled(store.panels.last?.id == panel.id)
                .opacity(store.panels.last?.id == panel.id ? 0.3 : 1)
                .help("Mover grafico para baixo")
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
                    HStack(spacing: 12) {
                        panelPickers
                        visibleCountPicker
                        bucketIntervalPicker
                        Spacer(minLength: 0)
                        panelToggles
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 12) {
                            panelPickers; visibleCountPicker; bucketIntervalPicker
                        }
                        panelToggles
                    }
                    // Ultimo recurso: Visivel e Intervalo descem para a linha de
                    // baixo em vez de espremer o rotulo ate virar uma letra por linha.
                    VStack(alignment: .leading, spacing: 10) {
                        panelPickers
                        HStack(spacing: 12) { visibleCountPicker; bucketIntervalPicker }
                        panelToggles
                    }
                }
                if panel.usesCustomScale { scaleFields }
                intervalCaption
                chart
                    .frame(maxWidth: .infinity)
                    .onGeometryChange(for: CGFloat.self) {
                        $0.size.width
                    } action: {
                        larguraGrafico = $0
                    }
                    // Skills mede o proprio conteudo (poucos itens = painel
                    // curto, sem area vazia embaixo); heatmap e barras por
                    // modelo tambem dispensam altura minima.
                    .frame(minHeight: usaAlturaPropria ? nil : 320)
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

    /// Grava o titulo digitado (no fim da edicao, nao a cada tecla) e
    /// sincroniza o campo com o valor aceito.
    private func commitTitle() {
        guard titleDraft != panel.title else { return }
        store.editPanel(panel.id, keyPath: \.title, value: titleDraft, captureUndo: true)
        titleDraft = panel.title
    }

    /// Exporta o painel no modo pedido. Skills vem de carga assincrona: sem
    /// esperar aqui o PNG sairia sem os dados.
    private func exportar(modo: ExportMode) {
        Task { @MainActor in
            await store.ensureSkillEvents()
            ChartExport.png(
                from: exportBody, name: panel.title, theme: store.settings.theme,
                mode: modo, scheme: colorScheme)
        }
    }

    func edit<Value: Equatable>(_ keyPath: WritableKeyPath<ChartPanel, Value>) -> Binding<Value> {
        Binding(
            get: { panel[keyPath: keyPath] },
            set: { value in
                guard panel[keyPath: keyPath] != value else { return }
                store.editPanel(panel.id, keyPath: keyPath, value: value)
            })
    }

    /// Largura do container do grafico, medida: alimenta a decisao de
    /// intervalo (a mesma conta do desenho, para legenda e grafico baterem).
    @State private var larguraGrafico: CGFloat = 0

    /// Intervalo EFETIVO desenhado: UMA decisao por painel, usada pela legenda
    /// e pelo desenho, pela mesma conta do export (`SampleInterval.efetivo`).
    private var intervaloEfetivo: SampleInterval? {
        SampleInterval.efetivo(
            kind: panel.kind, escolhido: panel.bucketInterval, range: panelRange,
            preset: panel.usesCustomScale ? panel.scalePreset : store.preset,
            larguraContainer: Double(larguraGrafico),
            ferramentasPorBloco: store.drawnToolCount(
                panel: panel, range: panelRange, limit: VisibleLimits.tools(store.settings)))
    }

    /// Legenda do intervalo de cada amostra: sem isso o eixo nao diz se cada
    /// barra ou ponto cobre uma hora, meio dia, um dia ou uma semana.
    @ViewBuilder private var intervalCaption: some View {
        if panel.kind.isTimeSeries {
            let intervalo = intervaloEfetivo ?? SampleInterval.automatic(for: panelRange)
            Text(
                (panel.kind.usesBars ? "Cada barra cobre " : "Cada ponto cobre ")
                    + intervalo.description
            )
            .font(.caption)
            .foregroundStyle(.secondary)
            .help(
                """
                Intervalo escolhido no seletor Intervalo (ou o automatico do periodo). \
                Intervalos sem registros aparecem como zero.
                """
            )
        }
    }

    private var exportBody: some View {
        VStack(spacing: 12) {
            Text(panel.title).font(.title2.weight(.semibold))
            Text(periodoCaption)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            exportChart.frame(height: usaAlturaPropria ? nil : 360)
        }
        // Sem moldura, fundo ou esquema proprios: quem decide largura, fundo
        // (tema ou transparente) e esquema e o `ChartExport`, com a largura unica
        // de `ExportCanvas`. Aqui havia 1200 com 20 de margem: o conteudo era
        // desenhado para 1352 e passava da moldura, e o modo transparente saia
        // com um bloco opaco do tema.
    }

    /// Listas (mapa de calor, barras por modelo, skills) medem o proprio
    /// conteudo na tela e no PNG. No PNG a altura fixa de 360 deixava a lista
    /// de Barras por modelo transbordar por cima do titulo e do periodo.
    private var usaAlturaPropria: Bool {
        panel.kind == .heatmap || panel.kind == .models || panel.kind.isSkills
    }

    @ViewBuilder
    private var chart: some View {
        PanelChartBody(store: store, panel: panel, range: panelRange, intervaloEfetivo: intervaloEfetivo)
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
                colorMode: panel.colorMode, settings: store.settings,
                intervalo: intervaloEfetivo, isExport: true)
        case .modelsVertical:
            VerticalModelBarChart(store: store, panel: panel, range: panelRange)
        case .toolsVertical:
            VerticalToolBarChart(store: store, panel: panel, range: panelRange)
        case .skillUsage, .skillByTool, .skillByModel:
            SkillUsageChart(store: store, panel: panel, range: panelRange, isExport: true)
        default:
            PanelChartBody(store: store, panel: panel, range: panelRange, intervaloEfetivo: intervaloEfetivo)
        }
    }

    /// Periodo resolvido do painel, visivel no rodape do grafico e no PNG
    /// exportado: sem ele, a imagem solta nao diz a que periodo se refere.
    private var periodoCaption: String {
        "Per\u{00ED}odo: \(TokenFormat.periodo(panelRange))"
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
