import Charts
import SwiftUI
import TokenGraphCore

/// Grafico de barras horizontais com a contagem de chamadas de cada skill.
/// Sem eixo temporal: a posicao e sempre por numero de chamadas.
struct SkillUsageChart: View {
    var store: UsageStore
    var panel: ChartPanel
    var range: ClosedRange<Date>
    @State private var loaded: [SkillUsageLoader.SkillStat]?

    var body: some View {
        // cachedStats cobre o export (ImageRenderer nao roda .task); na UI o
        // .task preenche em background — o body nunca pode ler o disco.
        let skills = loaded ?? SkillUsageLoader.cachedStats()
        Group {
            content(skills)
        }
        .task(id: store.redrawToken) {
            loaded = await Task.detached(priority: .userInitiated) {
                (try? SkillUsageLoader.load()) ?? []
            }.value
        }
    }

    @ViewBuilder
    private func content(_ skills: [SkillUsageLoader.SkillStat]?) -> some View {
        if skills == nil {
            Text("Lendo rollouts do zcode…")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, minHeight: 240, alignment: .leading)
        } else if let skills, skills.isEmpty {
            Text("Nenhuma invocação de skill encontrada nos rollouts do zcode.")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, minHeight: 240, alignment: .leading)
        } else if let skills {
            let maxCalls = skills.map(\.calls).max() ?? 0
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(skills) { skill in
                        HStack(spacing: 12) {
                            Text(skill.name)
                                .font(.caption)
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .frame(width: 220, alignment: .leading)
                            GeometryReader { geo in
                                let reference = Double(max(maxCalls, 1))
                                let fraction = Double(skill.calls) / reference
                                Capsule()
                                    .fill(store.settings.theme.accent.opacity(0.15))
                                Capsule()
                                    .fill(store.settings.theme.accent)
                                    .frame(width: geo.size.width * min(1, fraction))
                            }
                            .frame(height: 14)
                            Text("\(skill.calls)")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                                .frame(width: 50, alignment: .trailing)
                        }
                    }
                }
                .padding(.vertical, 4)
            }
        }
    }
}
