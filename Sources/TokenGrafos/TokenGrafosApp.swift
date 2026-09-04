import SwiftUI
import TokenGrafosCore

@main
struct TokenGrafosApp: App {
    @State private var store = UsageStore()

    var body: some Scene {
        WindowGroup("TokenGrafos") {
            ContentView(store: store)
                .frame(minWidth: 1100, minHeight: 720)
        }
        .defaultSize(width: 1280, height: 840)
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button("Sobre TokenGrafos") {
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

        Window("Sobre TokenGrafos", id: "about") {
            AboutView()
        }
        .handlesExternalEvents(matching: ["about"])
    }
}
