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
                TextField("Titulo", text: $titleDraft)
                    .focused($titleFocused)
                    .onSubmit {
                        commitTitle()
                        titleFocused = false
                    }
                    .onChange(of: titleFocused) { _, focado in
                        if !focado { commitTitle() }
                    }
                    .onAppear { titleDraft = panel.title }
                    .onChange(of: panel.title) { antigo, novo in
                        // O guard `acceptedTitle` pode recusar o rascunho e o
                        // store voltar ao nome do tipo: o campo acompanha. Com o
                        // campo em foco, so acompanha se o rascunho ainda for o
                        // titulo anterior (renomeacao externa nao pode ser
                        // sobrescrita pela digitacao em andamento).
                        if !titleFocused || titleDraft == antigo { titleDraft = novo }
                    }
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
                    Button("Exportar PNG (com o tema)", systemImage: "square.and.arrow.up") {
                        exportar(modo: .themed)
                    }
                    Button("Exportar PNG (sem o tema, transparente)") {
                        exportar(modo: .transparent)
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
                    HStack(spacing: 12) {
                        panelPickers
                        visibleCountPicker
                        bucketIntervalPicker
                        Spacer(minLength: 0)
                        panelToggles
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 12) { panelPickers; visibleCountPicker; bucketIntervalPicker }
                        panelToggles
                    }
                }
                if panel.usesCustomScale { scaleFields }
                intervalCaption
                chart
                    .frame(maxWidth: .infinity)
                    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { larguraGrafico = $0 }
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

    private func edit<Value: Equatable>(_ keyPath: WritableKeyPath<ChartPanel, Value>) -> Binding<Value> {
        Binding(get: { panel[keyPath: keyPath] }, set: { value in
            guard panel[keyPath: keyPath] != value else { return }
            store.editPanel(panel.id, keyPath: keyPath, value: value)
        })
    }

    /// Largura do container do grafico, medida: alimenta a decisao de
    /// intervalo (a mesma conta do desenho, para legenda e grafico baterem).
    @State private var larguraGrafico: CGFloat = 0

    /// Intervalo EFETIVO desenhado: o escolhido no painel, engrossado pela
    /// escada de legibilidade quando a barra ficaria abaixo do piso. UMA
    /// decisao por painel, usada pela legenda e pelo desenho — antes cada
    /// grafico decidia sozinho e a legenda divergia do desenho.
    private var intervaloEfetivo: SampleInterval? {
        // Mapa de calor: o seletor PURO. Nil (Automatico) precisa chegar nil —
        // materializar em .days1 fazia a semana padrao virar 7 colunas de dia
        // em vez das 42 de 4 h da escada por largura.
        if panel.kind == .heatmap { return panel.bucketInterval }
        let escolhido = panel.bucketInterval ?? SampleInterval.automatic(for: panelRange)
        // Linhas: o escolhido vale; no AUTOMATICO o passo e o mais fino que cabe
        // na largura — a linha LIGA ponto a ponto e o passo por duracao (um dia
        // numa semana) desenhava 7 retas, sem o formato real do dia.
        guard panel.kind.usesBars else {
            if panel.bucketInterval != nil { return escolhido }
            return SampleInterval.automaticoParaLinha(
                range: panelRange,
                largura: larguraGrafico > 70 ? Double(larguraGrafico - 65) : 1_500)
        }
        let porBloco = panel.kind == .bar
            ? max(1, store.visibleTools(
                range: panelRange, panel: panel,
                limit: VisibleLimits.tools(store.settings)).count)
            : 1
        return SampleInterval.legivelParaBarras(
            escolhido: escolhido,
            janela: panelRange.upperBound.timeIntervalSince(panelRange.lowerBound),
            ferramentas: porBloco,
            // Piso por tipo: empilhado desenha 70% da faixa (3/0,7 = 4,3);
            // barra agrupada deriva do LAYOUT DO GRUPO (barra >= 5 pt com
            // vaos e ocupacao de 75%) — o piso da barra nua deixava ~3,7 pt.
            largura: larguraGrafico > 70 ? Double(larguraGrafico - 65) : 1_500,
            piso: panel.kind == .bar
                ? Aggregation.pisoEscadaAgrupada(ferramentas: porBloco)
                : 4.3)
    }

    /// Legenda do intervalo de cada amostra: sem isso o eixo nao diz se cada
    /// barra ou ponto cobre uma hora, meio dia, um dia ou uma semana.
    @ViewBuilder private var intervalCaption: some View {
        if panel.kind.isTimeSeries {
            let intervalo = intervaloEfetivo ?? SampleInterval.automatic(for: panelRange)
            Text(
                (panel.kind.usesBars ? "Cada barra cobre " : "Cada ponto cobre ")
                    + intervalo.description)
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

    private var panelPickers: some View {
        HStack(spacing: 12) {
            Picker("Tipo", selection: edit(\.kind)) {
                ForEach(ChartKind.allCases) { Text($0.title).tag($0) }
            }
            if panel.kind.usesModels {
                ModelPinMenu(store: store, panel: panel, range: panelRange)
            } else if panel.kind.usesTools {
                // Mesma mecanica do Adicionar modelo, adaptada para ferramenta.
                // O seletor de cores saiu: ele mudava a paleta de TODAS as
                // ferramentas de uma vez, sem desfazer.
                ToolPinMenu(store: store, panel: panel, range: panelRange)
            }
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    /// Controle "Visivel: N" dos paineis de barras: fica na linha do cabecalho,
    /// a direita do ultimo seletor e a esquerda dos botoes, e usa o MESMO numero
    /// da lista correspondente na sidebar (mudar num lugar vale no outro).
    /// Seletor do intervalo de cada barra: so nos paineis empilhados, que sao os
    /// que sofrem com intervalo apertado. "Automatico" e o valor que produz o
    /// grafico legivel (hora em janela curta, dia no resto, semana em periodos
    /// longos).
    @ViewBuilder private var bucketIntervalPicker: some View {
        // O seletor Intervalo define a grade do mapa de calor tambem (uma so
        // coisa define o painel inteiro).
        if panel.kind.isTimeSeries || panel.kind == .heatmap {
            Picker("Intervalo", selection: edit(\.bucketInterval)) {
                Text("Automatico").tag(SampleInterval?.none)
                ForEach(SampleInterval.allCases, id: \.self) { intervalo in
                    Text(intervalo.description).tag(SampleInterval?.some(intervalo))
                }
            }
            .fixedSize()
            .help("Intervalo de cada amostra do painel. Automatico usa o passo mais fino que cabe amostras legiveis na largura atual; nas barras o passo engrossa sozinho quando a barra ficaria fina demais.")
        }
    }

    @ViewBuilder private var visibleCountPicker: some View {
        switch panel.kind {
        case .models, .modelsVertical:
            VisibleCountControl(
                count: Binding(
                    get: { VisibleLimits.modelBars(store.settings) },
                    set: { store.settings.modelVisibleCount = $0; store.saveSettings() }
                ),
                help: "Quantidade de modelos desenhados no painel, de 0 a \(VisibleCountControl.maxVisible). E o mesmo numero da lista de modelos da sidebar."
            )
        case .modelLines, .stackedModels:
            // Estes dois desenham pelo ajuste "Modelos visiveis" (Settings), entao
            // o seletor do cabecalho mexe no MESMO numero, com o mesmo piso de 5.
            VisibleCountControl(
                count: Binding(
                    get: { VisibleLimits.modelSeries(store.settings) },
                    set: { store.settings.modelBarLimit = $0; store.saveSettings() }
                ),
                help: """
                    Quantidade de modelos desenhados no painel, de 5 a \
                    \(VisibleCountControl.maxVisible). E o mesmo ajuste de Modelos visiveis, \
                    em Settings. Modelos abaixo de 1% do total do periodo nao aparecem.
                    """,
                minimum: 5
            )
        case .line, .bar, .cumulative, .stackedTools, .toolsVertical:
            VisibleCountControl(
                count: Binding(
                    get: { VisibleLimits.tools(store.settings) },
                    set: { store.settings.toolVisibleCount = $0; store.saveSettings() }
                ),
                help: "Quantidade de ferramentas desenhadas no painel, de 0 a \(VisibleCountControl.maxVisible). E o mesmo numero da lista de ferramentas da sidebar."
            )
        case .skillUsage, .skillByTool, .skillByModel:
            VisibleCountControl(
                count: Binding(
                    get: { VisibleLimits.skills(store.settings) },
                    set: { store.settings.skillVisibleCount = $0; store.saveSettings() }
                ),
                help: "Quantidade de linhas desenhadas no painel. O botao de exibir mais soma 12 a cada clique, e o seletor acompanha o total desenhado.",
                maximum: max(VisibleCountControl.maxVisible, VisibleLimits.skills(store.settings))
            )
        default:
            EmptyView()
        }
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
        // Sem moldura, fundo ou esquema proprios: quem decide largura, fundo
        // (tema ou transparente) e esquema e o `ChartExport`, com a largura unica
        // de `ExportCanvas`. Aqui havia 1200 com 20 de margem: o conteudo era
        // desenhado para 1352 e passava da moldura, e o modo transparente saia
        // com um bloco opaco do tema.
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
            VerticalModelBarChart(store: store, panel: panel, range: panelRange, isExport: true)
        case .toolsVertical:
            VerticalToolBarChart(store: store, panel: panel, range: panelRange, isExport: true)
        case .skillUsage, .skillByTool, .skillByModel:
            SkillUsageChart(store: store, panel: panel, range: panelRange, isExport: true)
        default:
            PanelChartBody(store: store, panel: panel, range: panelRange, intervaloEfetivo: intervaloEfetivo)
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
