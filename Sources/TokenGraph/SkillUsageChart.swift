import Charts
import SwiftUI
import TokenGraphCore

/// Grafico de barras horizontais com a contagem de chamadas de cada skill.
/// Mesmo estilo do Barras por modelo: capsula 7pt, modelGradient, tooltip.
/// Paginado em 25 itens com botao "Exibir mais 25".
struct SkillUsageChart: View {
    var store: UsageStore
    var panel: ChartPanel
    var range: ClosedRange<Date>
    @State private var events: [SkillEvent]?
    @State private var visibleCount = 25

    private let pageSize = 25

    var body: some View {
        Group {
            if let events {
                chart(for: events)
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity, minHeight: 240, alignment: .center)
            }
        }
        .task(id: store.redrawToken) {
            let loaded = await Task.detached(priority: .utility) {
                (try? SkillUsageLoader.load()) ?? []
            }.value
            events = loaded
        }
    }

    private func chart(for events: [SkillEvent]) -> some View {
        let stats = aggregatedStats(events)
        return Group {
            if stats.isEmpty {
                Text("Nenhuma invocação de skill encontrada no banco do zcode.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 240, alignment: .leading)
            } else {
                let hexes = Self.hexes(for: stats.map(\.name), kind: panel.kind, store: store)
                let shown = Array(stats.prefix(visibleCount))
                let reference = max(stats.first?.calls ?? 0, 1)
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(shown) { stat in
                            barRow(stat: stat, hexes: hexes, reference: reference)
                        }
                        if stats.count > visibleCount {
                            Button {
                                visibleCount += pageSize
                            } label: {
                                Label(
                                    "Exibir mais \(min(pageSize, stats.count - visibleCount))",
                                    systemImage: "chevron.down"
                                )
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .padding(.top, 8)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
        }
    }

    private func barRow(
        stat: SkillUsageLoader.SkillStat,
        hexes: [String: UInt32],
        reference: Int
    ) -> some View {
        let hex = hexes[stat.name] ?? Palette.fallbackModelHex
        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(stat.name)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 12)
                Text("\(stat.calls)")
                    .monospacedDigit()
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .font(.caption)
            GeometryReader { geo in
                // Capsula relativa a maior skill, igual ao Barras por modelo.
                let fraction = Double(stat.calls) / Double(max(reference, 1))
                Capsule().fill(Color(hex: hex).opacity(0.12))
                Capsule().fill(
                    Palette.modelGradient(
                        hex: hex,
                        from: .trailing,
                        to: .leading
                    )
                )
                .frame(width: geo.size.width * min(1, max(0, fraction)))
            }
            .frame(height: 7)
        }
        .help("\(stat.name): \(stat.calls) invocações")
    }

    /// Mapa nome -> hex do painel. Skills por modelo usa o mapa canonico dos
    /// paineis de modelo (mesmo modelo, mesma cor em qualquer superficie); os
    /// demais usam a paleta deterministica da lista.
    static func hexes(for names: [String], kind: ChartKind, store: UsageStore) -> [String: UInt32] {
        var hexes: [String: UInt32]
        if kind == .skillByModel {
            hexes = store.canonicalModelHexes()
            let missing = names.filter { hexes[$0] == nil }
            if !missing.isEmpty {
                hexes.merge(Palette.distinctHexes(for: missing)) { current, _ in current }
            }
        } else {
            hexes = Palette.distinctHexes(for: names)
        }
        return protectedHexes(hexes, names: names)
    }

    /// Segunda barreira da regra "nunca rosa em destaque": a paleta ja nasce
    /// sem a faixa rosa (Palette.dePinked), e aqui qualquer rosa vindo de fora
    /// troca com a primeira cor valida fora do topo.
    static func protectedHexes(_ hexes: [String: UInt32], names: [String]) -> [String: UInt32] {
        var hexes = hexes
        let safeCount = 5
        for name in names.prefix(safeCount) {
            guard let hex = hexes[name], Palette.isPinkHex(hex) else { continue }
            if let swapName = names.dropFirst(safeCount).first(where: { candidate in
                guard let candidateHex = hexes[candidate] else { return false }
                return !Palette.isPinkHex(candidateHex)
            }), let swapHex = hexes[swapName] {
                hexes[name] = swapHex
                hexes[swapName] = hex
            } else {
                hexes[name] = Palette.dePinked(hex)
            }
        }
        return hexes
    }

    private func aggregatedStats(_ events: [SkillEvent]) -> [SkillUsageLoader.SkillStat] {
        switch panel.kind {
        case .skillByTool: return SkillUsageLoader.statsByTool(events)
        case .skillByModel: return SkillUsageLoader.statsByModel(events)
        default: return SkillUsageLoader.statsBySkill(events)
        }
    }
}
