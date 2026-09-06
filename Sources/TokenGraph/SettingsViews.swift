import AppKit
import SwiftUI
import TokenGraphCore

struct SettingsView: View {
    @Bindable var store: UsageStore
    @State private var collectionName = "Minha coleção"

    var body: some View {
        Form {
            Section("Tema") {
                Picker("Aparência", selection: $store.settings.theme) {
                    ForEach(AppTheme.allCases) { theme in
                        Text(theme.title).tag(theme)
                    }
                }
            }
            Section("Ferramentas") {
                Toggle("Exibir seletor acima do primeiro gráfico", isOn: $store.settings.showPanelTools)
                Toggle("Mostrar ferramentas não instaladas", isOn: $store.settings.showNotInstalled)
                    .help("Desligado por padrão: quem não está neste Mac some da barra lateral e dos seletores. A lista de cores abaixo sempre mostra todas.")
                Toggle("Exibir lista na barra lateral", isOn: $store.settings.showSidebarTools)
                Toggle("Esconder zerados nos painéis novos", isOn: $store.settings.hideZeroTools)
                Text("Zeradas no período nascem desligadas e aparecem desvanecidas. Desligadas na barra lateral somem de todos os gráficos.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Section("Ordem das ferramentas") {
                Picker("Ordenar", selection: $store.settings.toolSort) {
                    ForEach(ToolSortMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                Text(sortCaption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if store.settings.toolSort == .custom {
                    ForEach(Array(customTools.enumerated()), id: \.element) { index, tool in
                        HStack {
                            Text(tool.title)
                            Spacer()
                            Button {
                                moveCustomTool(at: index, by: -1)
                            } label: {
                                Image(systemName: "chevron.up")
                            }
                            .disabled(index == 0)
                            .buttonStyle(.borderless)
                            .help("Sobe na ordem")
                            Button {
                                moveCustomTool(at: index, by: 1)
                            } label: {
                                Image(systemName: "chevron.down")
                            }
                            .disabled(index == customTools.count - 1)
                            .buttonStyle(.borderless)
                            .help("Desce na ordem")
                        }
                    }
                }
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
                Toggle("Best fit nos painéis novos", isOn: $store.settings.defaultBestFit)
                    .help("Corta o trecho vazio no começo do período. Cada painel pode mudar o dele.")
                Text("Valem para painéis criados daqui em diante. Cada painel continua podendo mudar tipo, cores e escala no próprio cabeçalho.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Section("Gráfico de modelos") {
                Stepper("Colunas visíveis: \(store.settings.modelBarLimit)", value: $store.settings.modelBarLimit, in: 5...12)
                Text("Modelos abaixo de 1% do total do período nunca aparecem.")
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
                ForEach(colorOrderedTools) { tool in
                    let present = store.statuses.first { $0.tool == tool }?.available ?? false
                    HStack {
                        Circle().fill(Palette.color(for: tool, settings: store.settings)).frame(width: 10, height: 10)
                        Text(tool.title)
                        Spacer()
                        if !present {
                            Text("não instalada")
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                        }
                        TextField("HEX", text: hexBinding(for: tool))
                            .frame(width: 90)
                    }
                    .opacity(present ? 1 : 0.5)
                }
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .background(store.settings.theme.background)
        .preferredColorScheme(store.settings.theme.colorScheme)
        .padding(20)
        .frame(minWidth: 520, minHeight: 420)
        .onChange(of: store.settings) { _, _ in
            store.saveSettings()
        }
        .onChange(of: store.settings.toolSort) { _, mode in
            if mode == .custom {
                store.settings.customToolOrder = customTools.map(\.rawValue)
            }
        }
    }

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

    private var customTools: [ToolID] {
        ToolOrder.sorted(
            Array(ToolID.allCases),
            mode: .custom,
            custom: store.settings.customToolOrder.isEmpty ? ToolID.allCases.map(\.rawValue) : store.settings.customToolOrder,
            usage: { _ in 0 }
        )
    }

    private func moveCustomTool(at index: Int, by offset: Int) {
        var order = customTools
        let destination = index + offset
        guard order.indices.contains(index), order.indices.contains(destination) else { return }
        order.swapAt(index, destination)
        store.settings.customToolOrder = order.map(\.rawValue)
    }

    private func hexBinding(for tool: ToolID) -> Binding<String> {
        Binding(
            get: {
                store.settings.activeCollection.hexByTool[tool.rawValue] ?? String(format: "%06X", tool.defaultHex)
            },
            set: { newValue in
                guard let index = store.settings.collections.firstIndex(where: { $0.id == store.settings.activeCollectionID }) else { return }
                var settings = store.settings
                settings.collections[index].hexByTool[tool.rawValue] = newValue
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    .replacingOccurrences(of: "#", with: "")
                store.settings = settings
            }
        )
    }
}

struct AboutView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("TokenGraph")
                .font(.title.weight(.semibold))
            Text("Versão 0.16")
                .foregroundStyle(.secondary)
            Text("Gráficos de uso de tokens das ferramentas de código neste Mac. Leitura local, cache em ~/Library/Application Support/TokenGraph e cópia portátil em ~/.tokengraph.")
                .foregroundStyle(.secondary)
            Text("Versionamento 0.x: esta rodada é 0.16. Não vai a 1.0.")
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
        }
        .padding(24)
        .frame(width: 440, height: 240)
    }
}
