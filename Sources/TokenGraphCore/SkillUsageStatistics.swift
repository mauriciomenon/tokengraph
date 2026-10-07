import Foundation

extension SkillUsageLoader {
    public static func statsBySkill(_ events: [SkillEvent]) -> [SkillStat] {
        var counts: [String: Int] = [:]
        for event in events { counts[event.skill, default: 0] += 1 }
        return counts.map { SkillStat(name: $0.key, calls: $0.value) }
            .sorted { $0.calls > $1.calls || ($0.calls == $1.calls && $0.name < $1.name) }
    }

    public static func statsByTool(_ events: [SkillEvent]) -> [SkillStat] {
        var counts: [String: Int] = [:]
        for event in events { counts[event.tool, default: 0] += 1 }
        return counts.map { SkillStat(name: $0.key, calls: $0.value) }
            .sorted { $0.calls > $1.calls || ($0.calls == $1.calls && $0.name < $1.name) }
    }

    public static func statsByModel(_ events: [SkillEvent]) -> [SkillStat] {
        // Sem modelo conhecido nao entra: rotulo vazio virava barra sem nome no
        // painel, ao contrario de toda agregacao de modelo do app.
        var normalizados: [String: Int] = [:]
        for event in events where !event.model.isEmpty {
            let nome = DeepSeekModelResolution.displayName(event.model, date: event.date)
            guard !nome.isEmpty else { continue }
            normalizados[nome, default: 0] += 1
        }
        return normalizados.map { SkillStat(name: $0.key, calls: $0.value) }
            .sorted { $0.calls > $1.calls || ($0.calls == $1.calls && $0.name < $1.name) }
    }
}
