import AppKit
import SwiftUI
import TokenGrafosCore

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
                ForEach(ToolID.allCases) { tool in
                    HStack {
                        Circle().fill(Palette.color(for: tool, settings: store.settings)).frame(width: 10, height: 10)
                        Text(tool.title)
                        Spacer()
                        TextField("HEX", text: hexBinding(for: tool))
                            .frame(width: 90)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .padding(20)
        .frame(minWidth: 520, minHeight: 420)
        .onChange(of: store.settings) { _, _ in
            store.saveSettings()
        }
    }

    private func hexBinding(for tool: ToolID) -> Binding<String> {
        Binding(
            get: {
                store.settings.activeCollection.hexByTool[tool.rawValue] ?? String(format: "%06X", tool.defaultHex)
            },
            set: { newValue in
                if let index = store.settings.collections.firstIndex(where: { $0.id == store.settings.activeCollectionID }) {
                    store.settings.collections[index].hexByTool[tool.rawValue] = newValue.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "#", with: "")
                }
            }
        )
    }
}

struct AboutView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("TokenGrafos")
                .font(.title.weight(.semibold))
            Text("Versão 0.11")
                .foregroundStyle(.secondary)
            Text("Gráficos de uso de tokens das ferramentas de código neste Mac. Leitura local, cache em ~/Library/Application Support/TokenGrafos e cópia portátil em ~/.tokengrafos.")
                .foregroundStyle(.secondary)
            Text("Versionamento 0.x: esta rodada é 0.11. Não vai a 1.0.")
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
        }
        .padding(24)
        .frame(width: 440, height: 240)
    }
}
