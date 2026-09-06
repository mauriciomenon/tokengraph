import SwiftUI
import TokenGraphCore

@main
struct TokenGraphApp: App {
    @State private var store = UsageStore()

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
                Button("Desfazer") {
                    store.undo()
                }
                .keyboardShortcut("z", modifiers: [.command])
                .disabled(!store.canUndo)
            }
            CommandMenu("Gráfico") {
                Button("Novo mapa de calor") { store.addPanel(kind: .heatmap) }
                Button("Nova linha") { store.addPanel(kind: .line) }
                Button("Novas barras") { store.addPanel(kind: .bar) }
                Button("Novo acumulado") { store.addPanel(kind: .cumulative) }
                Button("Novas barras por ferramenta") { store.addPanel(kind: .stackedTools) }
                Button("Novas barras por modelo") { store.addPanel(kind: .models) }
                Button("Novas linhas por modelo") { store.addPanel(kind: .modelLines) }
                Divider()
                Button("Redesenhar") { store.redraw() }
                Button("Atualizar dados do disco") {
                    Task { await store.refreshFromDisk(force: true) }
                }
            }
        }

        Settings {
            SettingsView(store: store)
        }

        Window("Sobre TokenGraph", id: "about") {
            AboutView()
        }
        .handlesExternalEvents(matching: ["about"])
    }
}
