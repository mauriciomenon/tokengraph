import AppKit
import SwiftUI
import TokenGraphCore

struct SettingsView: View {
    @Bindable var store: UsageStore
    @Environment(\.openWindow) private var openWindow
    @State private var collectionName = "Minha coleção"
    @State private var hexDrafts: [ToolID: String] = [:]
    @State private var invalidHex: Set<ToolID> = []
    @State private var showsDetection = false

    var body: some View {
        VStack(spacing: 0) {
            Picker("Secao", selection: $showsDetection) {
                Text("Geral").tag(false)
                Text("Deteccao").tag(true)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 260)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            Divider()
            if showsDetection {
                detectionSettings
            } else {
                generalSettings
            }
        }
        .navigationTitle("Configuracoes")
        .background(store.settings.theme.background)
        .preferredColorScheme(store.settings.theme.colorScheme)
        .frame(minWidth: 640, idealWidth: 860, maxWidth: .infinity,
               minHeight: 460, idealHeight: 600, maxHeight: .infinity)
        .onChange(of: store.settings) { _, _ in
            store.saveSettings()
        }
        .onChange(of: store.settings.activeCollectionID) { _, _ in
            hexDrafts.removeAll()
            invalidHex.removeAll()
        }
        .onChange(of: store.settings.toolSort) { _, mode in
            if mode == .custom {
                store.settings.customToolOrder = customTools.map(\.rawValue)
            }
        }
    }

    private var generalSettings: some View {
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
                Toggle("Cortar inicio vazio nos paineis novos", isOn: $store.settings.defaultBestFit)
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
            Section("Gráfico de modelos") {
                Stepper(
                    "Modelos visiveis: \(store.settings.modelBarLimit)", value: $store.settings.modelBarLimit,
                    in: 5...12)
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
                Text("Digite 6 caracteres HEX (0-9, A-F) e pressione Enter para aplicar.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                ForEach(colorOrderedTools) { tool in
                    let present = store.statuses.first { $0.tool == tool }?.available ?? false
                    VStack(alignment: .leading) {
                        HStack {
                            Circle().fill(Palette.color(for: tool, settings: store.settings)).frame(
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
                        if invalidHex.contains(tool) {
                            Text("Cor invalida. Use 6 caracteres HEX (0-9, A-F).")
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
    var detectionSettings: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Caminhos detectados, somente leitura. Selecione para copiar.")
                        .foregroundStyle(.secondary)
                        .help("""
                            Programas: PATH, locais comuns e Applications. Dados: raizes conhecidas de \
                            historico e configuracao.
                            """
                              + " Dados encontrados nao comprovam instalacao.")
                    Spacer(minLength: 12)
                    Button("Ferramentas e origens...") {
                        openWindow(id: "tools")
                    }
                    .help("Abre a janela com todas as ferramentas suportadas e as origens adicionais")
                }
                if store.toolDetections.isEmpty {
                    ProgressView("Verificando caminhos...")
                }
                ForEach(store.toolDetections) { detection in
                    HStack(alignment: .top, spacing: 16) {
                        Text(detection.tool.title)
                            .fontWeight(.medium)
                            .frame(width: 130, alignment: .leading)
                        Grid(alignment: .topLeading, horizontalSpacing: 12, verticalSpacing: 6) {
                            GridRow {
                                Text("Programa").foregroundStyle(.secondary)
                                Text(verbatim: detection.programPaths.isEmpty
                                     ? "Nao detectado"
                                     : detection.programPaths.joined(separator: "\n"))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            GridRow {
                                Text("Dados").foregroundStyle(.secondary)
                                Text(verbatim: detection.dataPaths.isEmpty
                                     ? "Nao detectados"
                                     : detection.dataPaths.joined(separator: "\n"))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Divider()
                }
                if !store.unsupportedAgents.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Encontrados sem integracao")
                            .fontWeight(.medium)
                        Text(verbatim: store.unsupportedAgents.joined(separator: ", "))
                            .foregroundStyle(.secondary)
                        Text("Programas de agente conhecidos, instalados, sem leitura de historico no TokenGraph.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Divider()
                }
            }
            .textSelection(.enabled)
            .lineLimit(nil)
            .fixedSize(horizontal: false, vertical: true)
            .padding()
        }
        .task {
            await store.refreshToolDetection()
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
            custom: store.settings.customToolOrder.isEmpty
                ? ToolID.allCases.map(\.rawValue)
                : store.settings.customToolOrder,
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
                hexDrafts[tool] ?? store.settings.activeCollection.hexByTool[tool.rawValue]
                    ?? String(format: "%06X", tool.defaultHex)
            },
            set: { newValue in
                hexDrafts[tool] = newValue
            }
        )
    }

    private func applyHex(for tool: ToolID) {
        let value = hexBinding(for: tool).wrappedValue
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .uppercased()
        let hex = value.hasPrefix("#") ? String(value.dropFirst()) : value
        guard hex.utf8.count == 6, hex.utf8.allSatisfy({ (48...57).contains($0) || (65...70).contains($0) }) else {
            invalidHex.insert(tool)
            return
        }
        guard let index = store.settings.collections.firstIndex(where: {
            $0.id == store.settings.activeCollectionID
        }) else {
            return
        }
        store.settings.collections[index].hexByTool[tool.rawValue] = hex
        hexDrafts.removeValue(forKey: tool)
        invalidHex.remove(tool)
    }
}

struct AboutView: View {
    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "desenvolvimento"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("TokenGraph")
                .font(.title.weight(.semibold))
            Text("Versao \(version)")
                .foregroundStyle(.secondary)
            Text("""
                Gráficos de uso de tokens das ferramentas de código neste Mac. Leitura local, cache em \
                ~/Library/Application Support/TokenGraph e cópia portátil em ~/.tokengraph.
                """)
                .foregroundStyle(.secondary)
            Text("Versionamento 0.x.")
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
        }
        .padding(24)
        .frame(width: 440, height: 240)
    }
}
