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
                let hexes = Self.safeHexes(for: stats.map(\.name))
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

    /// Hexes por item SEM rosa/pink nas 5 primeiras posicoes (regra do
    /// usuario: nunca rosa em destaque). Se a paleta natural der rosa para
    /// uma das 5 maiores, troca com a primeira nao-rosa fora do topo.
    static func safeHexes(for names: [String]) -> [String: UInt32] {
        var hexes = Palette.distinctHexes(for: names)
        let safeCount = 5
        func isPink(_ hex: UInt32) -> Bool {
            let red = Double((hex >> 16) & 0xFF)
            let green = Double((hex >> 8) & 0xFF)
            let blue = Double(hex & 0xFF)
            // Rosa/magenta: red alto, green baixo, blue medio-alto
            return red > 140 && green < 130 && blue > 90
        }
        for name in names.prefix(safeCount) {
            guard let hex = hexes[name], isPink(hex) else { continue }
            if let swapName = names.dropFirst(safeCount).first(where: { candidate in
                guard let candidateHex = hexes[candidate] else { return false }
                return !isPink(candidateHex)
            }), let swapHex = hexes[swapName] {
                hexes[name] = swapHex
                hexes[swapName] = hex
            } else {
                hexes[name] = 0x2563EB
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
