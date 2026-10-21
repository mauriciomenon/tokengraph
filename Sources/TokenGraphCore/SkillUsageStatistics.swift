import Foundation

extension SkillUsageLoader {
    /// Mesma skill com e sem o prefixo do plugin: o Claude grava
    /// `superpowers:brainstorming`, o Codex e o pi gravam `brainstorming` (nome da
    /// pasta). O nome sem prefixo passa ao prefixado quando um unico plugin tem a
    /// skill nos eventos; `code-review`, que existe em varios plugins, fica como
    /// esta. Skill que e o proprio plugin (`ponytail:ponytail`) vira `ponytail`.
    /// So a exibicao muda: o cache guarda o nome como a ferramenta gravou.
    public static func unifyingPluginPrefixes(_ events: [SkillEvent]) -> [SkillEvent] {
        func partes(_ nome: String) -> (plugin: String, skill: String)? {
            guard let doisPontos = nome.firstIndex(of: ":") else { return nil }
            return (String(nome[..<doisPontos]), String(nome[nome.index(after: doisPontos)...]))
        }
        var plugins: [String: Set<String>] = [:]
        for nome in Set(events.map(\.skill)) {
            guard let par = partes(nome), par.plugin != par.skill else { continue }
            plugins[par.skill, default: []].insert(par.plugin)
        }
        return events.map { event in
            var unificado = event
            if let par = partes(event.skill) {
                if par.plugin == par.skill { unificado.skill = par.skill }
            } else if let unico = plugins[event.skill], unico.count == 1, let plugin = unico.first {
                unificado.skill = "\(plugin):\(event.skill)"
            }
            return unificado
        }
    }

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
