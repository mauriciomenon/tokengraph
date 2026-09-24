import SwiftUI
import TokenGraphCore

/// Menu de modelos do painel: fixa no grafico modelos do levantamento
/// escondidos pelo corte de 1% ou pelo limite de linhas, e permite soltar os
/// ja fixados. Mesmo lugar dos seletores de tipo e cores do painel.
struct ModelPinMenu: View {
    var store: UsageStore
    var panel: ChartPanel
    var range: ClosedRange<Date>

    var body: some View {
        Menu {
            let tools = store.plottedTools(in: panel, range: range)
            let all = store.allModelStats(range: range, tools: tools)
            let shown = Set(
                store.modelBars(
                    range: range, tools: tools,
                    limit: store.settings.modelBarLimit, pinned: panel.pinnedModels
                ).map(\.name)
            )
            let hidden = all.filter { !shown.contains($0.name) && !panel.pinnedModels.contains($0.name) }
            if hidden.isEmpty && panel.pinnedModels.isEmpty {
                Text("Todos os modelos do período já aparecem")
            } else {
                ForEach(hidden, id: \.name) { stat in
                    Button("Fixar \(stat.name) | \(compact(stat.tokens))") {
                        store.togglePinnedModel(stat.name, in: panel.id)
                    }
                }
            }
            // Solta qualquer fixado, inclusive o que ficou sem evento no
            // periodo: sem isto, fixado que sai do periodo ficaria preso no
            // layout sem caminho de remocao.
            if !panel.pinnedModels.isEmpty {
                Divider()
                ForEach(panel.pinnedModels.sorted(), id: \.self) { name in
                    Button("Soltar \(name)") {
                        store.togglePinnedModel(name, in: panel.id)
                    }
                }
            }
        } label: {
            Label("Adicionar modelo", systemImage: "plus.circle")
        }
        .fixedSize()
        .help("Inclui no gráfico modelos do levantamento que o corte ou o limite escondem")
    }
}
