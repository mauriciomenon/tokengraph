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
            SkillEvent(skill: "deslop", model: "mimo-auto", date: Date(), tool: "deslop-extra")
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

    @Test func statsPorModeloAgrupamVariantesDeEventosAntigos() {
        let modelos = [
            "gpt-6-sol-high", "gpt-6-sol", "gpt-6-sol-low", "gpt-6-sol-high",
            "gemini-3.8-flash-high", "gemini-3.8-pro-low", "gemini-3.9-flash",
            "claude-sonnet-4.6", "claude-sonnet-4.7", ""
        ]
        let data = Date(timeIntervalSince1970: 1_790_000_000)
        let eventos = modelos.map { SkillEvent(skill: "commit", model: $0, date: data, tool: "codex") }
        let stats = SkillUsageLoader.statsByModel(eventos)
        let chamadas = Dictionary(uniqueKeysWithValues: stats.map { ($0.name, $0.calls) })
        #expect(chamadas["gpt-6-sol"] == 4)
        #expect(chamadas["gpt-6-sol-high"] == nil)
        #expect(chamadas["gpt-6-sol-low"] == nil)
        #expect(chamadas["gemini-3.8-flash"] == 1)
        #expect(chamadas["gemini-3.8-pro"] == 1)
        #expect(chamadas["gemini-3.9-flash"] == 1)
        #expect(chamadas["claude-sonnet-4.6"] == 1)
        #expect(chamadas["claude-sonnet-4.7"] == 1)
        #expect(stats.count == 6)
        #expect(stats.reduce(0) { $0 + $1.calls } == 9)
        #expect(stats.first?.name == "gpt-6-sol")
        #expect(eventos.map(\.model) == modelos)
    }

    @Test func statsPorModeloIgnoramNomeVazioAposNormalizacao() {
        let data = Date(timeIntervalSince1970: 1_790_000_000)
        let eventos = ["", "  ", "\n"].map { SkillEvent(skill: "commit", model: $0, date: data) }
        #expect(SkillUsageLoader.statsByModel(eventos).isEmpty)
    }

    /// mimo e opencode: cada um no seu banco em ~/.local/share. O opencode le a
    /// tabela nova (`session_message`); o mimo exclui sessoes importadas do Claude.
    @Test func fontesNoFormatoOpencodeApontamParaOBancoDeCada() {
        let home = URL(fileURLWithPath: "/casa", isDirectory: true)
        let fontes = SkillUsageLoader.sources()
        #expect(fontes.filter { $0.id == "mimocode" || $0.id == "opencode" }.count == 2)
        let mimo = SkillUsageLoader.mimocodeSource(home: home)
        let opencode = SkillUsageLoader.opencodeSource(home: home)
        #expect(mimo.databases.map(\.path) == ["/casa/.local/share/mimocode/mimocode.db"])
        #expect(opencode.databases.map(\.path) == ["/casa/.local/share/opencode/opencode.db"])
        #expect(mimo.tool == "mimocode")
        #expect(opencode.tool == "opencode")
        #expect(mimo.query.contains("external_import"))
        #expect(opencode.query.contains("session_message"))
    }
}
