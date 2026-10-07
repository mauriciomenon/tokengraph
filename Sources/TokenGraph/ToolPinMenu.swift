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
            PinReleaseSection(
                entries: store.toolPinEntries(
                    panel: panel, range: range, limit: VisibleLimits.tools(store.settings)),
                title: { ToolID(rawValue: $0)?.title ?? $0 },
                release: { raw in
                    if let tool = ToolID(rawValue: raw) { store.togglePinnedTool(tool, in: panel.id) }
                },
                releaseAll: { store.clearPins(in: panel.id) })
        } label: {
            Label("Adicionar ferramenta", systemImage: "plus.circle")
        }
        .fixedSize()
        .help("Inclui no gráfico ferramentas que o número de itens exibidos esconde")
    }
}

/// Secao "Soltar" dos menus de fixar: agrupa os fixados pelo efeito real no
/// grafico e oferece soltar todos de uma vez.
struct PinReleaseSection: View {
    let entries: [PinEntry]
    let title: (String) -> String
    let release: (String) -> Void
    let releaseAll: () -> Void

    var body: some View {
        if !entries.isEmpty {
            Divider()
            group("Fixados no gráfico", .needed, suffix: "")
            group("Já aparecem sem fixar", .alreadyShown, suffix: " (sem efeito)")
            group("Sem dados no período", .noData, suffix: " (sem dados)")
            Divider()
            Button("Soltar todos", action: releaseAll)
        }
    }

    @ViewBuilder private func group(_ header: String, _ state: PinState, suffix: String) -> some View {
        let names = entries.filter { $0.state == state }.map(\.name)
        if !names.isEmpty {
            Section(header) {
                ForEach(names, id: \.self) { name in
                    Button("Soltar \(title(name))\(suffix)") { release(name) }
                }
            }
        }
    }
}
