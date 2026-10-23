import AppKit
import SwiftUI
import TokenGraphCore

struct SettingsView: View {
    @Bindable var store: UsageStore

    /// Rotulo do intervalo: minutos ate 60; horas acima (2 h, 6 h, 24 h).
    static func autoRefreshLabel(_ minutes: Int) -> String {
        if minutes < 60 {
            return "\(minutes) min"
        }
        let hours = minutes / 60
        return hours == 1 ? "1 h" : "\(hours) h"
    }
    static func toolDetectionLabel(_ days: Int) -> String {
        switch days {
        case 0: "A cada abertura"
        case 1: "Uma vez por dia"
        case 7: "Uma vez por semana"
        case 30: "Uma vez por mês"
        case let d where d % 30 == 0: "A cada \(d / 30) meses"
        case let d where d % 7 == 0: "A cada \(d / 7) semanas"
        default: "A cada \(days) dias"
        }
    }
    @Environment(\.colorScheme) private var colorScheme
    @State private var collectionName = "Minha coleção"
    /// Rascunhos e erros de HEX por (colecao, ferramenta): trocar de colecao
    /// nao mostra rascunho de outra, sem limpeza manual.
    @State private var hexDrafts: [String: String] = [:]
    @State private var invalidHex: Set<String> = []
    @State private var showsDetection = false

    var body: some View {
        VStack(spacing: 0) {
            Picker("Seção", selection: $showsDetection) {
                Text("Geral").tag(false)
                Text("Detecção").tag(true)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 260)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            Divider()
            if showsDetection {
                SettingsDetectionView(store: store)
            } else {
                generalSettings
            }
        }
        .navigationTitle("Configurações")
        .background(store.settings.theme.background)
        .preferredColorScheme(store.settings.theme.colorScheme)
        .frame(
            minWidth: 640, idealWidth: 860, maxWidth: .infinity,
            minHeight: 460, idealHeight: 600, maxHeight: .infinity
        )
    }

}

private extension SettingsView {
    var generalSettings: some View {
        Form {
            Section("Tema") {
                Picker("Aparência", selection: $store.settings.theme) {
                    ForEach(AppTheme.allCases) { theme in
                        Text(theme.title).tag(theme)
                    }
                }
            }
            Section("Ferramentas") {
                Toggle("Exibir lista na barra lateral", isOn: $store.settings.showSidebarTools)
                Toggle("Esconder zerados nos painéis novos", isOn: $store.settings.hideZeroTools)
                Text(
                    """
                    Zeradas no período nascem desligadas e aparecem desvanecidas. Desligadas na \
                    barra lateral somem de todos os gráficos.
                    """
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            Section("Atualização automática") {
                Picker(
                    "Intervalo",
                    selection: Binding(
                        get: { store.settings.autoRefreshMinutes ?? UsageStore.defaultAutoRefreshMinutes },
                        set: { value in
                            store.settings.autoRefreshMinutes = value
                        }
                    )
                ) {
                    Text("Desligada").tag(0)
                    ForEach([10, 15, 30, 60, 120, 360, 1440], id: \.self) { minutes in
                        Text(Self.autoRefreshLabel(minutes)).tag(minutes)
                    }
                }
                Text(
                    "Recarga leve por stamps em segundo plano (baixa prioridade, sem Cursor remoto). "
                        + "Intervalo mínimo efetivo: \(store.effectiveAutoRefreshFloor()) min."
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            Section("Procura de ferramentas instaladas") {
                Picker(
                    "Procurar",
                    selection: Binding(
                        get: { store.settings.toolDetectionDays },
                        set: { value in store.settings.toolDetectionDays = value }
                    )
                ) {
                    ForEach(AppSettings.toolDetectionDayOptions, id: \.self) { days in
                        Text(Self.toolDetectionLabel(days)).tag(days)
                    }
                }
                Text(
                    "Confere só se programas e pastas de dados existem; não abre históricos. "
                        + (store.lastToolDetection.map {
                            "Última procura: \($0.formatted(date: .numeric, time: .shortened))."
                        } ?? "")
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            Section("Itens exibidos (sidebar e painéis)") {
                Stepper(
                    "Ferramentas: \(VisibleLimits.tools(store.settings))",
                    value: Binding(
                        get: { store.settings.toolVisibleCount },
                        set: {
                            let value = $0; store.perform { store.settings.toolVisibleCount = value }
                        }
                    ), in: 0...VisibleLimits.maximum)
                Stepper(
                    "Modelos: \(VisibleLimits.modelBars(store.settings))",
                    value: Binding(
                        get: { store.settings.modelVisibleCount },
                        set: {
                            let value = $0; store.perform { store.settings.modelVisibleCount = value }
                        }
                    ), in: 0...VisibleLimits.maximum)
                // Teto acompanha o "Exibir mais" das skills: sem isto o campo
                // mostrava 24 e qualquer clique devolvia o desenho para 12.
                Stepper(
                    "Skills: \(store.settings.skillVisibleCount)",
                    value: Binding(
                        get: { store.settings.skillVisibleCount },
                        set: {
                            let value = $0; store.perform { store.settings.skillVisibleCount = value }
                        }
                    ), in: 0...max(VisibleLimits.maximum, store.settings.skillVisibleCount))
                Text(
                    """
                    Quantidade desenhada em toda superfície (sidebar, cabeçalho do painel, gráfico e menu \
                    de fixar), com teto de \(VisibleLimits.maximum). Nas skills o botão de exibir mais \
                    continua somando 12 por clique. 0 esconde a lista.
                    """
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            Section("Ordem das ferramentas") {
                Picker("Ordenar", selection: Binding(
                    get: { store.settings.toolSort },
                    set: { let value = $0; store.perform { store.settings.toolSort = value } }
                )) {
                    Text("Total").tag(ToolSortMode.usage)
                    Text("Alfabético").tag(ToolSortMode.alphabetical)
                }
                .pickerStyle(.segmented)
                Text(sortCaption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Section("Padrões dos painéis") {
                Picker("Tipo de painel novo", selection: $store.settings.defaultChartKind) {
                    ForEach(ChartKind.allCases) { kind in
                        Text(kind.title).tag(kind)
                    }
                }
                Picker("Cores", selection: $store.settings.defaultColorMode) {
                    ForEach(ColorMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                Toggle("Cortar início vazio nos painéis novos", isOn: $store.settings.defaultBestFit)
                    .help("Corta o trecho vazio no começo do período. Cada painel pode mudar o dele.")
                Text(
                    """
                    Padroes aplicados na abertura e em paineis novos. Os paineis abertos mantem \
                    seus ajustes. Graficos de modelos usam paleta propria.
                    """
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            Section("Ordem dos gráficos") {
                ForEach(Array(store.organizationOrder.enumerated()), id: \.element) { index, kind in
                    HStack(spacing: 8) {
                        Text("\(index + 1).")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                            .frame(width: 22, alignment: .trailing)
                        Text(kind.title)
                        Spacer(minLength: 8)
                        Button {
                            store.movePanelKind(kind, up: true)
                        } label: {
                            Image(systemName: "arrow.up")
                        }
                        .buttonStyle(.borderless)
                        .disabled(index == 0)
                        .help("Subir")
                        Button {
                            store.movePanelKind(kind, up: false)
                        } label: {
                            Image(systemName: "arrow.down")
                        }
                        .buttonStyle(.borderless)
                        .disabled(index == store.organizationOrder.count - 1)
                        .help("Descer")
                    }
                }
                Button("Restaurar ordem padrão") {
                    store.setCustomPanelOrder([])
                }
                .disabled(store.settings.customPanelOrder.isEmpty)
                Text(
                    """
                    Ordem usada por Organizar paineis e Abrir graficos principais, no menu Grafico. \
                    Vazia vale a ordem padrao; a lista salva persiste entre sessoes e nunca deixa um \
                    tipo de grafico de fora.
                    """
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            Section("Gráfico de modelos") {
                Stepper(
                    "Modelos visíveis: \(store.settings.modelBarLimit)",
                    value: Binding(
                        get: { store.settings.modelBarLimit },
                        set: { let value = $0; store.perform { store.settings.modelBarLimit = value } }
                    ),
                    in: VisibleLimits.minimumModelSeries...VisibleLimits.maximum)
                Text("Os gráficos desenham exatamente esse número de modelos, os de maior consumo.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Section("Mapa de calor") {
                Stepper(
                    "Itens no mouse over: \(store.settings.heatmapHoverTop)",
                    value: Binding(
                        get: { store.settings.heatmapHoverTop },
                        set: {
                            store.settings.heatmapHoverTop = $0
                        }
                    ),
                    in: 0...8)
                Text(
                    """
                    Quantos modelos e ferramentas aparecem no cartão ao passar o mouse sobre um dia \
                    (0 desliga). Ordem por uso do dia.
                    """
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            Section("Coleção de cores") {
                Picker("Ativa", selection: $store.settings.activeCollectionID) {
                    ForEach(store.settings.collections) { collection in
                        Text(collection.name).tag(collection.id)
                    }
                }
                HStack {
                    TextField("Nome da nova coleção", text: $collectionName)
                    Button("Salvar coleção") {
                        store.saveCurrentColors(name: collectionName)
                    }
                }
            }
            Section("Cor por ferramenta") {
                Text("Digite 6 caracteres HEX (0-9, A-F) e pressione Enter para aplicar.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                ForEach(colorOrderedTools, id: \.self) { tool in
                    let present = store.statuses.first { $0.tool == tool }?.available ?? false
                    VStack(alignment: .leading) {
                        HStack {
                            // A cor que a sidebar e os graficos DESENHAM
                            // (Palette.toolColors sobre as ferramentas com dados,
                            // modo brand). Ferramenta sem dado no periodo nao e
                            // desenhada: mostra o hex base configurado.
                            Circle().fill(
                                coresDoGrafico[tool]
                                    ?? Palette.color(
                                        for: tool, settings: store.settings)
                            ).frame(
                                width: 10, height: 10)
                            Text(tool.title)
                            Spacer()
                            if !present {
                                Text("sem dados locais")
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                            }
                            TextField("HEX", text: hexBinding(for: tool))
                                .frame(width: 90)
                                .onSubmit { applyHex(for: tool) }
                        }
                        if invalidHex.contains(hexKey(tool)) {
                            Text("Cor inválida. Use 6 caracteres HEX (0-9, A-F).")
                                .font(.caption)
                                .foregroundStyle(store.settings.theme.errorColor)
                        }
                    }
                    .opacity(present ? 1 : 0.5)
                }
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
    }

}

private extension SettingsView {
    private var sortCaption: String {
        switch store.settings.toolSort {
        case .usage:
            "Mais tokens primeiro, no seletor e na barra lateral."
        case .alphabetical:
            "A a Z pelo nome da ferramenta."
        case .custom:
            "A ordem que você montar abaixo. Use as setas para subir ou descer."
        }
    }

    /// Cor desenhada por sidebar e graficos: MESMAS entradas do toggle da
    /// sidebar (ferramentas com consumo no periodo, ordem alfabetica, modo
    /// brand). A variante por posicao depende do conjunto e da ordem, entao o
    /// swatch tem de repetir as entradas, nao inventar outra lista.
    private var coresDoGrafico: [ToolID: Color] {
        Palette.toolColors(
            for: store.sidebarTools(range: store.range), mode: .brand,
            settings: store.settings, scheme: colorScheme)
    }

    private var colorOrderedTools: [ToolID] {
        let periodTotals = store.periodInventoryByTool
        return ToolOrder.sorted(
            Array(ToolID.allCases),
            mode: store.settings.toolSort,
            custom: store.settings.customToolOrder
        ) { tool in
            periodTotals[tool]?.total ?? 0
        }
    }

    private func hexKey(_ tool: ToolID) -> String {
        "\(store.settings.activeCollectionID)|\(tool.rawValue)"
    }

    private func hexBinding(for tool: ToolID) -> Binding<String> {
        Binding(
            get: {
                hexDrafts[hexKey(tool)] ?? store.settings.activeCollection.hexByTool[tool.rawValue]
                    ?? String(format: "%06X", tool.defaultHex)
            },
            set: { newValue in
                hexDrafts[hexKey(tool)] = newValue
            }
        )
    }

    private func applyHex(for tool: ToolID) {
        let value = hexBinding(for: tool).wrappedValue
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .uppercased()
        let hex = value.hasPrefix("#") ? String(value.dropFirst()) : value
        guard hex.utf8.count == 6, hex.utf8.allSatisfy({ (48...57).contains($0) || (65...70).contains($0) }) else {
            invalidHex.insert(hexKey(tool))
            return
        }
        guard
            let index = store.settings.collections.firstIndex(where: {
                $0.id == store.settings.activeCollectionID
            })
        else {
            return
        }
        store.settings.collections[index].hexByTool[tool.rawValue] = hex
        hexDrafts.removeValue(forKey: hexKey(tool))
        invalidHex.remove(hexKey(tool))
    }
}
