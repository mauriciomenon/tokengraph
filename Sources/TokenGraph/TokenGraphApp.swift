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
                Button("Novo mapa de calor") { store.requestPanel(kind: .heatmap) }
                Button("Nova linha por ferramenta") { store.requestPanel(kind: .line) }
                Button("Novas barras por ferramenta") { store.requestPanel(kind: .bar) }
                Button("Novo acumulado") { store.requestPanel(kind: .cumulative) }
                Button("Novo empilhamento por ferramenta") { store.requestPanel(kind: .stackedTools) }
                Button("Novas barras por modelo") { store.requestPanel(kind: .models) }
                Button("Novas barras verticais por modelo") { store.requestPanel(kind: .modelsVertical) }
                Button("Novas barras verticais por ferramenta") { store.requestPanel(kind: .toolsVertical) }
                Button("Novas linhas por modelo") { store.requestPanel(kind: .modelLines) }
                Button("Nova skills por chamada") { store.requestPanel(kind: .skillUsage) }
                Button("Nova skills por ferramenta") { store.requestPanel(kind: .skillByTool) }
                Button("Nova skills por modelo") { store.requestPanel(kind: .skillByModel) }
                Button("Novo empilhamento por modelo") { store.requestPanel(kind: .stackedModels) }
                Divider()
                Button("Organizar paineis") { store.organizePanels() }
                    .disabled(store.panels.isEmpty)
                    .help(

                        """
                        Reordena os paineis: heatmap, verticais, barras por modelo, skills, empilhamento e \
                        linha no fim
                        """

                    )
                Button("Abrir graficos principais") { store.openMainPanels() }
                    .help("Heatmap, barras verticais por ferramenta e por modelo e barras por modelo")
                Divider()
                Button("Recolher todos os paineis") { store.setPanelsCollapsed(true) }
                    .disabled(store.panels.isEmpty)
                Button("Expandir todos os paineis") { store.setPanelsCollapsed(false) }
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
                    "Varredura agressiva por historicos de consumo na home, no Application Support "
                        + "e nas raizes XDG, inclusive de ferramentas desinstaladas."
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

        Window("Sobre TokenGraph", id: "about") {
            AboutView()
        }
        .handlesExternalEvents(matching: ["about"])
    }
}
