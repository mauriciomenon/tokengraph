import AppKit
import Charts
import SwiftUI
import TokenGraphCore

extension PanelCard {
    var panelPickers: some View {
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
    @ViewBuilder var bucketIntervalPicker: some View {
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
            .help(

                """
                Intervalo de cada amostra do painel. Automatico usa o passo mais fino que cabe \
                amostras legiveis na largura atual; nas barras o passo engrossa sozinho quando a \
                barra ficaria fina demais.
                """

            )
        }
    }

    @ViewBuilder var visibleCountPicker: some View {
        switch panel.kind {
        case .models, .modelsVertical:
            VisibleCountControl(
                count: Binding(
                    get: { VisibleLimits.modelBars(store.settings) },
                    set: {
                        let value = $0; store.perform { store.settings.modelVisibleCount = value }
                    }
                ),
                help:
                    """
                    Limite da lista de modelos, de 0 a \(VisibleCountControl.maxVisible). \
                    Modelos abaixo de 1% do total do periodo nao aparecem, e os fixados aparecem \
                    alem do limite; o numero ao lado mostra quantos o grafico desenha. \
                    E o mesmo ajuste da lista de modelos da sidebar.
                    """,
                drawn: store.drawnModelCount(
                    panel: panel, range: panelRange, limit: VisibleLimits.models(for: panel.kind, store.settings))
            )
        case .modelLines, .stackedModels:
            // Estes dois desenham pelo ajuste "Modelos visiveis" (Settings), entao
            // o seletor do cabecalho mexe no MESMO numero, com o mesmo piso de 5.
            VisibleCountControl(
                count: Binding(
                    get: { VisibleLimits.modelSeries(store.settings) },
                    set: {
                        let value = $0; store.perform { store.settings.modelBarLimit = value }
                    }
                ),
                help: """
                    Limite da lista de modelos, de \(VisibleLimits.minimumModelSeries) a \
                    \(VisibleCountControl.maxVisible). E o mesmo ajuste de Modelos visiveis, \
                    em Settings. Modelos abaixo de 1% do total do periodo nao aparecem, e os \
                    fixados aparecem alem do limite; o numero ao lado mostra quantos o grafico desenha.
                    """,
                minimum: VisibleLimits.minimumModelSeries,
                drawn: store.drawnModelCount(
                    panel: panel, range: panelRange, limit: VisibleLimits.models(for: panel.kind, store.settings))
            )
        case .line, .bar, .cumulative, .stackedTools, .toolsVertical:
            VisibleCountControl(
                count: Binding(
                    get: { VisibleLimits.tools(store.settings) },
                    set: {
                        let value = $0; store.perform { store.settings.toolVisibleCount = value }
                    }
                ),
                help:
                    """
                    Limite da lista de ferramentas, de 0 a \(VisibleCountControl.maxVisible). \
                    Ferramentas fixadas aparecem alem desse limite; o numero ao lado mostra \
                    quantas o grafico desenha. E o mesmo ajuste da lista de ferramentas da sidebar.
                    """,
                drawn: store.drawnToolCount(
                    panel: panel, range: panelRange, limit: VisibleLimits.tools(store.settings))
            )
        case .skillUsage, .skillByTool, .skillByModel:
            VisibleCountControl(
                count: Binding(
                    get: { VisibleLimits.skills(store.settings) },
                    set: {
                        let value = $0; store.perform { store.settings.skillVisibleCount = value }
                    }
                ),
                help:

                    """
                    Quantidade de linhas desenhadas no painel. O botao de exibir mais soma 12 a cada \
                    clique, e o seletor acompanha o total desenhado.
                    """
                ,
                maximum: max(VisibleCountControl.maxVisible, VisibleLimits.skills(store.settings))
            )
        default:
            EmptyView()
        }
    }

    var panelToggles: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                rangeToggles; displayToggles
            }
            .fixedSize(horizontal: true, vertical: false)
            VStack(alignment: .leading, spacing: 8) {
                rangeToggles; displayToggles
            }
        }
        .toggleStyle(.checkbox)
    }

    var rangeToggles: some View {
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

    var displayToggles: some View {
        HStack(spacing: 12) {
            if panel.kind != .heatmap && ![.skillUsage, .skillByTool, .skillByModel].contains(panel.kind) {
                Toggle("Log", isOn: edit(\.logScale))
                    .help("Escala logaritmica. Barras positivas agrupadas com base em 1.")
            }
            // Ferramenta zerada nao entra em painel de modelo: o controle seria inerte.
            if panel.kind.usesTools {
                Toggle("Esconder zerados", isOn: edit(\.hideZeroTools))
            }
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    var panelRange: ClosedRange<Date> {
        store.resolvedRange(panel: panel)
    }

    var scaleFields: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) { scaleControls }
            VStack(alignment: .leading, spacing: 10) { scaleControls }
        }
    }

    @ViewBuilder var scaleControls: some View {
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

}
