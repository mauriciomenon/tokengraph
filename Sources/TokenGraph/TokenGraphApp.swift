import SwiftUI
import TokenGraphCore

@main
struct TokenGraphApp: App {
    @State private var store = UsageStore()
    @Environment(\.openWindow) private var openWindow

    var body: some Scene {
        WindowGroup("TokenGraph") {
            ContentView(store: store)
                .frame(minWidth: 1100, minHeight: 720)
        }
        .defaultSize(width: 1280, height: 840)
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button("Sobre TokenGraph") {
                    store.showingAbout = true
                }
            }
            CommandGroup(after: .undoRedo) {
                Button("Desfazer painéis") {
                    store.undo()
                }
                .disabled(!store.canUndo)
                Button("Exportar gráficos…") {
                    openWindow(id: "exports")
                }
            }
            CommandMenu("Gráfico") {
                Button("Novo mapa de calor") { store.addPanelOnce(kind: .heatmap) }
                Button("Nova linha por ferramenta") { store.addPanelOnce(kind: .line) }
                Button("Novas barras por ferramenta") { store.addPanelOnce(kind: .bar) }
                Button("Novo acumulado") { store.addPanelOnce(kind: .cumulative) }
                Button("Novo empilhamento por ferramenta") { store.addPanelOnce(kind: .stackedTools) }
                Button("Novas barras por modelo") { store.addPanelOnce(kind: .models) }
                Button("Novas barras verticais por modelo") { store.addPanelOnce(kind: .modelsVertical) }
                Button("Novas barras verticais por ferramenta") { store.addPanelOnce(kind: .toolsVertical) }
                Button("Novas linhas por modelo") { store.addPanelOnce(kind: .modelLines) }
                Button("Novo acumulado por modelo") { store.addPanelOnce(kind: .cumulativeModels) }
                Button("Novos modelos mais utilizados") { store.addPanelOnce(kind: .leaderModel) }
                Button("Nova skills por chamada") { store.addPanelOnce(kind: .skillUsage) }
                Button("Nova skills por ferramenta") { store.addPanelOnce(kind: .skillByTool) }
                Button("Nova skills por modelo") { store.addPanelOnce(kind: .skillByModel) }
                Divider()
                Button("Exportar todos os gráficos…") { ExportAllCharts.perguntarEExportar(store: store) }
                Button("Novo empilhamento por modelo") { store.addPanelOnce(kind: .stackedModels) }
                Button("Novo empilhamento por origem") { store.addPanelOnce(kind: .stackedOrigins) }
                Button("Novo empilhamento por origem detalhada") { store.addPanelOnce(kind: .stackedOriginDetails) }
                Divider()
                Button("Organizar painéis") { store.organizePanels() }
                    .disabled(store.panels.isEmpty)
                    .help(

                        """
                        Reordena os paineis: heatmap, verticais, barras por modelo, skills, empilhamento e \
                        linha no fim
                        """

                    )
                Button("Abrir gráficos principais") { store.openMainPanels() }
                    .help("Heatmap, barras verticais por ferramenta e por modelo e barras por modelo")
                Divider()
                Button("Recolher todos os painéis") { store.setPanelsCollapsed(true) }
                    .disabled(store.panels.isEmpty)
                Button("Expandir todos os painéis") { store.setPanelsCollapsed(false) }
                    .disabled(store.panels.isEmpty)
                Menu("Reabrir painel") {
                    ForEach(store.closedPanelsInOrganizationOrder) { panel in
                        Button(panel.title) { store.reopenPanel(panel.id) }
                    }
                }
                .disabled(store.closedPanels.isEmpty)
                Divider()
                Button("Redesenhar") { store.redraw() }
                Button("Atualizar dados") {
                    Task { await store.refreshFromDisk(force: false, refreshRemote: true) }
                }
                Button("Reler todas as fontes") {
                    Task { await store.refreshFromDisk(force: true, refreshRemote: true) }
                }
                Button("Procurar ferramentas instaladas") {
                    Task { await store.scanForTools() }
                }
                Button("Procurar fontes de uso no sistema") {
                    Task { await store.runDeepScan() }
                }
                .help(
                    "Varredura agressiva por históricos de consumo na home, no Application Support "
                        + "e nas raízes XDG, inclusive de ferramentas desinstaladas."
                )
                Divider()
                Button("Ferramentas e origens...") {
                    openWindow(id: "tools")
                }
            }
            CommandGroup(replacing: .help) {
                Button("Indicadores") {
                    openWindow(id: "indicators")
                }
                Button("Dados e privacidade") {
                    openWindow(id: "help-data")
                }
            }
        }

        Settings {
            SettingsView(store: store)
        }
        .windowResizability(.contentMinSize)

        Window("Ferramentas", id: "tools") {
            ToolsWindow(store: store)
        }
        .windowResizability(.contentMinSize)

        Window("Exportar gráficos", id: "exports") {
            ExportChartsWindow(store: store)
        }
        .windowResizability(.contentMinSize)

        Window("Indicadores", id: "indicators") {
            IndicatorsView(store: store)
        }
        .windowResizability(.contentMinSize)

        Window("Dados e privacidade", id: "help-data") {
            HelpDataView()
        }
        .windowResizability(.contentMinSize)

        Window("Sobre TokenGraph", id: "about") {
            AboutView()
        }
        .handlesExternalEvents(matching: ["about"])
    }
}
