import Foundation
@testable import TokenGraphCore

/// Atalhos de teste para montar estado como uma acao do usuario (com desfazer
/// e persistencia), sem API morta no app.
@MainActor
extension UsageStore {
    func replacePanels(_ newPanels: [ChartPanel]) {
        perform { panels = newPanels }
    }

    func setToolsOnAllPanels(_ tools: Set<ToolID>) {
        perform {
            for index in panels.indices { panels[index].tools = tools }
        }
    }
}
