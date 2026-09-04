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
            CommandGroup(replacing: .newItem) {}
        }
    }
}
