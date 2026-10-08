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
            let pinned = store.displayPinnedModels(in: panel)
            let shown = Set(
                store.modelBars(
                    range: range, tools: tools,
                    limit: VisibleLimits.models(for: panel.kind, store.settings),
                    pinned: pinned
                ).map(\.name)
            )
            let hidden = all.filter { !shown.contains($0.name) && !pinned.contains($0.name) }
            if hidden.isEmpty && pinned.isEmpty {
                Text("Todos os modelos do período já aparecem")
            } else {
                ForEach(hidden, id: \.name) { stat in
                    Button("Fixar \(stat.name) | \(compact(stat.tokens))") {
                        store.togglePinnedModel(stat.name, in: panel.id)
                    }
                }
            }
            // Fixados separados pelo efeito real: so quem aparece por estar
            // fixado muda o grafico ao soltar. Os outros ficam listados para
            // poderem ser soltos, com o motivo.
            PinReleaseSection(
                entries: store.modelPinEntries(
                    panel: panel, range: range, limit: VisibleLimits.models(for: panel.kind, store.settings)),
                title: { $0 },
                release: { store.togglePinnedModel($0, in: panel.id) },
                releaseAll: { store.clearPins(in: panel.id) })
        } label: {
            Label("Adicionar modelo", systemImage: "plus.circle")
        }
        .fixedSize()
        .help("Inclui no gráfico modelos do levantamento que o corte ou o limite escondem")
    }
}
