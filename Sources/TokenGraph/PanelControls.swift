import AppKit
import Charts
import SwiftUI
import TokenGraphCore

extension PanelCard {
    var panelPickers: some View {
        HStack(spacing: 12) {
            Picker("Tipo", selection: edit(\.kind)) {
                // So tipos que nenhum outro painel usa: nao existem dois paineis do mesmo tipo.
                ForEach(store.kindsAvailable(for: panel.id)) { Text($0.title).tag($0) }
            }
            // Modelos mais utilizados considera todos os modelos: fixar nao muda o grafico.
            if panel.kind == .skillByTool || panel.kind == .skillByModel {
                skillFocusPicker
            }
            if panel.kind.usesModels && panel.kind != .leaderModel {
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

    /// Seletor dos paineis de skill por ferramenta ou por modelo: "Todas" mostra
    /// as chamadas de cada ferramenta (ou modelo); escolher uma mostra as skills
    /// dela em ordem decrescente. As opcoes sao as que tem chamadas no periodo.
    var skillFocusPicker: some View {
        let opcoes = SkillUsageChart.focusOptions(store: store, panel: panel, range: panelRange)
        let porFerramenta = panel.kind == .skillByTool
        return Picker(
            porFerramenta ? "Ferramenta" : "Modelo",
            selection: Binding(
                get: { opcoes.contains { $0.name == panel.skillFocus } ? panel.skillFocus : nil },
                set: { valor in edit(\.skillFocus).wrappedValue = valor }
            )
        ) {
            Text(porFerramenta ? "Todas" : "Todos").tag(String?.none)
            ForEach(opcoes, id: \.name) { opcao in
                Text("\(SkillUsageChart.focusTitle(opcao.name, kind: panel.kind)) (\(opcao.calls))")
                    .tag(String?.some(opcao.name))
            }
        }
        .fixedSize()
        .help(porFerramenta
            ? "Escolha uma ferramenta para ver as skills dela, da mais usada para a menos usada."
            : "Escolha um modelo para ver as skills dele, da mais usada para a menos usada.")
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
            // Bloco de calendario guardado num painel que mudou de tipo aparece como Automatico, que e o
            // que o grafico desenha (`SampleInterval.efetivo`); sem isso o seletor ficava em branco.
            let opcoes = SampleInterval.options(for: panel.kind)
            let intervalo = edit(\.bucketInterval)
            Picker("Intervalo", selection: Binding(
                get: { intervalo.wrappedValue.flatMap { opcoes.contains($0) ? $0 : nil } },
                set: { intervalo.wrappedValue = $0 })) {
                Text("Automático").tag(SampleInterval?.none)
                ForEach(opcoes, id: \.self) { intervalo in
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
        case .models, .modelsVertical, .modelLines, .stackedModels, .cumulativeModels:
            // O campo editado e o mesmo que o grafico le (VisibleLimits.modelSetting).
            let campo = VisibleLimits.modelSetting(for: panel.kind)
            let minimo = VisibleLimits.minimumModels(for: panel.kind)
            let origem = campo == \AppSettings.modelBarLimit
                ? "o mesmo ajuste de Modelos visíveis, em Settings" : "o mesmo ajuste da lista de modelos da sidebar"
            VisibleCountControl(
                count: Binding(
                    get: { VisibleLimits.models(for: panel.kind, store.settings) },
                    set: { let value = $0; store.perform { store.settings[keyPath: campo] = value } }
                ),
                help: """
                    Limite da lista de modelos, de \(minimo) a \(VisibleCountControl.maxVisible). \
                    Desenha os N modelos com mais consumo; os fixados aparecem \
                    alem do limite; o numero ao lado mostra quantos o grafico desenha. E \(origem).
                    """,
                minimum: minimo,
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
            if !panel.kind.isSkills {
                Toggle("Período próprio", isOn: edit(\.usesCustomScale))
            }
            if !panel.kind.isSkills {
                Toggle("Cortar início vazio", isOn: edit(\.bestFit))
                    .help("Remove o trecho inicial sem dados. Mantém o período quando há menos de dois eventos.")
            }
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    var displayToggles: some View {
        HStack(spacing: 12) {
            if panel.kind != .heatmap && !panel.kind.isSkills {
                Toggle("Log", isOn: edit(\.logScale))
                    .help("Escala logarítmica. Barras positivas agrupadas com base em 1.")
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
        Picker("Período", selection: edit(\.scalePreset)) {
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
