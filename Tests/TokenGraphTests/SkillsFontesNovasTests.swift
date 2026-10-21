import Foundation
import Testing
@testable import TokenGraphCore

/// Fontes de skill da 0.230: transcricoes em arquivo (Claude, Copilot, Grok,
/// DSH, MiniMax, Antigravity, pi, omp), Cursor e regras corrigidas do Codex.
struct SkillsFontesNovasTests {
    private func arquivo(_ linhas: [String], nome: String = "sessao.jsonl") throws -> URL {
        let pasta = FileManager.default.temporaryDirectory.appendingPathComponent("skills-\(UUID())")
        try FileManager.default.createDirectory(at: pasta, withIntermediateDirectories: true)
        let url = pasta.appendingPathComponent(nome)
        try (linhas.joined(separator: "\n") + "\n").write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    private typealias Leitor = @Sendable (URL, SkillUsageLoader.FileSkillSource) throws -> [SkillEvent]

    private func fonte(_ id: String, _ parse: @escaping Leitor)
        -> SkillUsageLoader.FileSkillSource {
        SkillUsageLoader.FileSkillSource(id: id, tool: id, roots: [], extensions: ["jsonl"], needle: nil, parse: parse)
    }

    @Test func claudeContaSoAChamadaDaFerramentaSkill() throws {
        let url = try arquivo([
            #"{"type":"assistant","timestamp":"2026-10-20T10:00:00Z","message":{"model":"claude-opus-5-5","#
                + #""content":[{"type":"tool_use","id":"toolu_1","name":"Skill","#
                + #""input":{"skill":"ponytail:ponytail-review"}}]}}"#,
            // A mesma chamada copiada noutro registro nao conta duas vezes.
            #"{"type":"assistant","timestamp":"2026-10-20T10:00:00Z","message":{"model":"claude-opus-5-5","#
                + #""content":[{"type":"tool_use","id":"toolu_1","name":"Skill","#
                + #""input":{"skill":"ponytail:ponytail-review"}}]}}"#,
            // Lista de skills disponiveis e reinjecao apos compactar nao sao uso.
            #"{"type":"attachment","attachment":{"type":"skill_listing","skills":[{"name":"unslop"}]}}"#,
            #"{"type":"attachment","attachment":{"type":"invoked_skills","skills":[{"name":"unslop"}]}}"#
        ])
        let eventos = try SkillUsageLoader.parseClaude(url, fonte("claude", SkillUsageLoader.parseClaude))
        #expect(eventos.map(\.skill) == ["ponytail:ponytail-review"])
        #expect(eventos.first?.model == "claude-opus-5-5")
    }

    @Test func dshAceitaArgumentosGravadosComoTexto() throws {
        let url = try arquivo([
            #"{"type":"request/header","time":1792412157000,"data":{"header":{"config":{"model":"deepseek-flash"}}}}"#,
            #"{"type":"tool/call","time":1792412157721,"data":{"callId":"c1","name":"skill","#
                + #""arguments":"{\"name\": \"bash-shell\"}"}}"#
        ])
        let eventos = try SkillUsageLoader.parseDSH(url, fonte("dsh", SkillUsageLoader.parseDSH))
        #expect(eventos.map(\.skill) == ["bash-shell"])
        #expect(eventos.first?.model == "deepseek-flash")
    }

    @Test func nomePeloCaminhoDoSkillMdGanhaPrefixoDoPlugin() {
        let nome = SkillUsageLoader.skillName(fromSkillFile:)
        #expect(nome("/Users/x/.agents/skills/unslop/SKILL.md") == "unslop")
        #expect(nome("/Users/x/.codex/plugins/cache/loja/coderabbit/1.1.4/skills/coderabbit-review/SKILL.md")
            == "coderabbit:coderabbit-review")
        // Plugin que e a propria skill (SKILL.md na raiz da versao).
        #expect(nome("/Users/x/.cursor/plugins/cache/loja/ponytail/abc123/SKILL.md") == "ponytail")
        #expect(nome("/Users/x/.grok/installed-plugins/mattpocock-skills-9f3a/skills/code-review/SKILL.md")
            == "mattpocock-skills:code-review")
        // SKILL.md fora de pasta de skills e documento, nao skill instalada.
        #expect(nome("/Users/x/git/projeto/SKILL.md") == nil)
    }

    @Test func codexContaTodasAsSkillsDeUmCatENaoContaGrep() {
        let item = #"{"type":"commandExecution","commandActions":[{"type":"unknown","command":"#
            + #""cat /u/.agents/skills/unslop/SKILL.md /u/.agents/skills/ponytail/SKILL.md"},"#
            + #"{"type":"read","path":"/u/.agents/skills/surgical-patch/SKILL.md"},"#
            + #"{"type":"unknown","command":"rg -n x /u/.agents/skills/commit/SKILL.md"}]}"#
        #expect(SkillUsageLoader.codexSkillNames(itemJSON: item) == ["unslop", "ponytail", "surgical-patch"])
    }

    @Test func piEOmpContamLeituraDoSkillMdESkillURI() throws {
        let url = try arquivo([
            #"{"type":"message","timestamp":"2026-10-20T10:00:00Z","message":{"model":"glm-5.3-flash","content":["#
                + #"{"type":"toolCall","id":"a","name":"read","#
                + #""arguments":{"path":"/u/.agents/skills/unslop/SKILL.md"}},"#
                + #"{"type":"toolCall","id":"b","name":"read","arguments":{"path":"skill://code-review"}},"#
                + #"{"type":"toolCall","id":"c","name":"read","arguments":{"path":"skill://code-review/refs.md"}}]}}"#
        ])
        let eventos = try SkillUsageLoader.parsePi(url, fonte("pi", SkillUsageLoader.parsePi))
        #expect(eventos.map(\.skill) == ["unslop", "code-review"])
    }

    /// Seletor dos paineis por ferramenta e por modelo: sem escolha, o total de
    /// cada um; com escolha, as skills dele em ordem decrescente.
    @Test @MainActor func seletorMostraAsSkillsDaFerramentaOuDoModeloEscolhido() async {
        let data = Date(timeIntervalSince1970: 1_792_000_000)
        let eventos = [
            SkillEvent(skill: "unslop", model: "gpt-6-astra", date: data, tool: "codex"),
            SkillEvent(skill: "ponytail", model: "gpt-6-astra", date: data, tool: "codex"),
            SkillEvent(skill: "ponytail", model: "gpt-6-astra", date: data, tool: "codex"),
            SkillEvent(skill: "review", model: "claude-opus-5-5", date: data, tool: "claude")
        ]
        let store = UsageStore(settings: AppSettings())
        store.skillEventsLoader = { eventos }
        await store.ensureSkillEvents(force: true)
        let periodo = data.addingTimeInterval(-60)...data.addingTimeInterval(60)
        let total = store.skillStats(range: periodo, kind: .skillByTool)
        #expect(total.map(\.name) == ["codex", "claude"])
        let codex = store.skillStats(range: periodo, kind: .skillByTool, focus: "codex")
        #expect(codex == [.init(name: "ponytail", calls: 2), .init(name: "unslop", calls: 1)])
        let opus = store.skillStats(range: periodo, kind: .skillByModel, focus: "claude-opus-5-5")
        #expect(opus.map(\.name) == ["review"])
    }

    /// Fonte em arquivo: so o arquivo alterado e relido, e o cache guarda o carimbo.
    @Test func fonteEmArquivoReleSoOArquivoAlterado() throws {
        let url = try arquivo([
            #"{"type":"tool.execution_start","timestamp":"2026-10-20T10:00:00Z","data":{"toolName":"skill","#
                + #""toolCallId":"t1","model":"gpt-6-luna","arguments":{"skill":"code-review"}}}"#
        ], nome: "events.jsonl")
        let fonte = SkillUsageLoader.FileSkillSource(
            id: "copilot-teste", tool: "copilot", roots: [url.deletingLastPathComponent()],
            extensions: ["jsonl"], needle: nil, parse: SkillUsageLoader.parseCopilot)
        var cache = SkillUsageLoader.SkillCache(stamp: nil, events: [], fileStamps: [:])
        #expect(try SkillUsageLoader.importFiles(fonte, cache: &cache))
        #expect(cache.events.map(\.skill) == ["code-review"])
        #expect(try !SkillUsageLoader.importFiles(fonte, cache: &cache))
    }
}
