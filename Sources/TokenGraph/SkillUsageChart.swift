import Charts
import SwiftUI
import TokenGraphCore

/// Grafico de barras horizontais com a contagem de chamadas de cada skill.
/// Cores por skill (paleta deterministica), tres variantes: puro, por
/// ferramenta (prefixo) e por modelo.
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
                Text("Nenhuma invocação de skill encontrada nos rollouts do zcode.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 240, alignment: .leading)
            } else {
                let hexes = Palette.distinctHexes(for: stats.map(\.name))
                let maxCalls = stats.map(\.calls).max() ?? 1
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(stats) { stat in
                            barRow(stat: stat, maxCalls: maxCalls, hex: hexes[stat.name] ?? Palette.fallbackModelHex)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
        }
    }

    /// Garante que as 3 primeiras entradas nao recebam tom rosa/pink.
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
            // Procurar a primeira cor nao-rosa fora do topo para trocar
            if let swapIndex = names.dropFirst(3).first(where: { candidate in
                guard let candidateHex = result[candidate], !isPink(candidateHex) else { return false }
                return true
            }), let swapHex = result[swapIndex] {
                result[name] = swapHex
                result[swapIndex] = hex
            } else {
                // Sem candidato: forcar um azul/verde deterministico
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

    private func barRow(stat: SkillUsageLoader.SkillStat, maxCalls: Int, hex: UInt32) -> some View {
        HStack(spacing: 12) {
            Text(stat.name)
                .font(.caption)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(width: 220, alignment: .leading)
            GeometryReader { geo in
                let reference = Double(max(maxCalls, 1))
                let fraction = Double(stat.calls) / reference
                Capsule()
                    .fill(Color(hex: hex).opacity(0.15))
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [Color(hex: hex), Color(hex: hex).opacity(0.6)],
                            startPoint: .leading, endPoint: .trailing
                        )
                    )
                    .frame(width: geo.size.width * min(1, fraction))
            }
            .frame(height: 14)
            Text("\(stat.calls)")
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 50, alignment: .trailing)
        }
    }
}
