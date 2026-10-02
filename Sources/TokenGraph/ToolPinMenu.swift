import SwiftUI
import TokenGraphCore

/// Menu de ferramentas do painel: mesma mecanica do "Adicionar modelo" dos
/// paineis de modelo. Fixa ferramentas que o numero de itens exibidos esconde e
/// solta as fixadas. Fica no lugar do antigo seletor de cores, que mudava a
/// paleta de todas as ferramentas de uma vez.
struct ToolPinMenu: View {
    var store: UsageStore
    var panel: ChartPanel
    var range: ClosedRange<Date>

    var body: some View {
        Menu {
            let totals = store.totalsByTool(range: range)
            let all = store.plottedTools(in: panel, range: range)
                .filter { (totals[$0]?.total ?? 0) > 0 }
                .sorted {
                    let left = totals[$0]?.total ?? 0
                    let right = totals[$1]?.total ?? 0
                    return left != right ? left > right : $0.title < $1.title
                }
            let shown = Set(
                store.visibleTools(
                    range: range, panel: panel, limit: VisibleLimits.tools(store.settings)
                )
            )
            let hidden = all.filter { !shown.contains($0) && !panel.pinnedTools.contains($0) }
            if hidden.isEmpty && panel.pinnedTools.isEmpty {
                Text("Todas as ferramentas do período já aparecem")
            } else {
                ForEach(hidden, id: \.rawValue) { tool in
                    Button("Fixar \(tool.title) | \(compact(totals[tool]?.total ?? 0))") {
                        store.togglePinnedTool(tool, in: panel.id)
                    }
                }
            }
            // Solta qualquer fixada, inclusive a que ficou sem consumo no
            // periodo: sem isto, fixada fora do periodo ficaria presa no layout
            // sem caminho de remocao.
            if !panel.pinnedTools.isEmpty {
                Divider()
                ForEach(panel.pinnedTools.sorted { $0.title < $1.title }, id: \.rawValue) { tool in
                    Button("Soltar \(tool.title)") {
                        store.togglePinnedTool(tool, in: panel.id)
                    }
                }
            }
        } label: {
            Label("Adicionar ferramenta", systemImage: "plus.circle")
        }
        .fixedSize()
        .help("Inclui no gráfico ferramentas que o número de itens exibidos esconde")
    }
}
