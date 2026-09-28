import Foundation
import Testing
@testable import TokenGraphCore

/// Fontes de skills (0.84): a ferramenta passa a ser a origem real da chamada
/// (zcode, devin, mimocode, opencode) e o cache guarda um stamp por fonte.
struct SkillsMultiFonteTests {
    @Test func eventoGuardaAFerramentaDeOrigemEoBundle() {
        let evento = SkillEvent(
            skill: "superpowers:brainstorming", model: "glm-5.3", date: Date(), tool: "devin")
        #expect(evento.tool == "devin")
        #expect(evento.bundle == "superpowers")
        // Sem prefixo, o bundle e o proprio nome.
        let simples = SkillEvent(skill: "commit", model: "", date: Date(), tool: "zcode")
        #expect(simples.bundle == "commit")
        // Compatibilidade: init antigo assume zcode.
        #expect(SkillEvent(skill: "x", model: "", date: Date()).tool == "zcode")
    }

    @Test func statsAgrupamPorFerramentaDeOrigem() {
        let eventos = [
            SkillEvent(skill: "commit", model: "gpt-5.6-sol", date: Date(), tool: "zcode"),
            SkillEvent(skill: "commit", model: "gpt-5.6-sol", date: Date(), tool: "zcode"),
            SkillEvent(skill: "deslop", model: "mimo-auto", date: Date(), tool: "mimocode"),
            SkillEvent(skill: "deslop", model: "mimo-auto", date: Date(), tool: "deslop-extra"),
        ]
        let porFerramenta = SkillUsageLoader.statsByTool(eventos)
        #expect(porFerramenta.first { $0.name == "zcode" }?.calls == 2)
        #expect(porFerramenta.first { $0.name == "mimocode" }?.calls == 1)
        let porSkill = SkillUsageLoader.statsBySkill(eventos)
        #expect(porSkill.first?.name == "commit")
        #expect(porSkill.first?.calls == 2)
        let porModelo = SkillUsageLoader.statsByModel(eventos)
        #expect(porModelo.first { $0.name == "gpt-5.6-sol" }?.calls == 2)
    }
}
