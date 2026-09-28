import Charts
import SwiftUI
import TokenGraphCore

/// Grafico de barras horizontais com a contagem de chamadas de cada skill.
/// Mesmo estilo do painel Barras por modelo: capsula 7pt com degradê
/// Palette.modelGradient, nome e valor na mesma linha, tooltip com detalhe.
struct SkillUsageChart: View {
    var store: UsageStore
    var panel: ChartPanel
    var range: ClosedRange<Date>
    @State private var events: [SkillEvent]?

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
                let hexes = Self.demotePinkFromTop(
                    Palette.distinctHexes(for: stats.map(\.name)),
                    names: stats.map(\.name)
                )
                let reference = max(stats.first?.calls ?? 0, 1)
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(stats) { stat in
                            let hex = hexes[stat.name] ?? Palette.fallbackModelHex
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text(stat.name)
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                    Spacer(minLength: 12)
                                    Text("\(stat.calls) \(stat.calls == 1 ? "chamada" : "chamadas")")
                                        .monospacedDigit()
                                        .lineLimit(1)
                                        .fixedSize(horizontal: true, vertical: false)
                                }
                                .font(.caption)
                                GeometryReader { geo in
                                    // Capsula relativa a maior skill, igual ao
                                    // Barras por modelo.
                                    let fraction = Double(stat.calls) / Double(reference)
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
                    }
                    .padding(.vertical, 4)
                }
            }
        }
    }

    /// As 3 primeiras posicoes NUNCA recebem rosa/pink.
    static func demotePinkFromTop(
        _ hexes: [String: UInt32], names: [String]
    ) -> [String: UInt32] {
        var result = hexes
        func isPink(_ hex: UInt32) -> Bool {
            let red = Double((hex >> 16) & 0xFF)
            let green = Double((hex >> 8) & 0xFF)
            let blue = Double(hex & 0xFF)
            return red > 150 && green < 120 && blue > 100
        }
        for name in names.prefix(3) {
            guard let hex = result[name], isPink(hex) else { continue }
            if let swapName = names.dropFirst(3).first(where: { candidate in
                guard let candidateHex = result[candidate], !isPink(candidateHex) else { return false }
                return true
            }), let swapHex = result[swapName] {
                result[name] = swapHex
                result[swapName] = hex
            } else {
                result[name] = 0x2563EB
            }
        }
        return result
    }

    private func aggregatedStats(_ events: [SkillEvent]) -> [SkillUsageLoader.SkillStat] {
        switch panel.kind {
        case .skillByTool: return SkillUsageLoader.statsByTool(events)
        case .skillByModel: return SkillUsageLoader.statsByModel(events)
        default: return SkillUsageLoader.statsBySkill(events)
        }
    }
}
