import Foundation
import Testing
@testable import TokenGraphCore

/// Skills injetadas inteiras no contexto (hook de inicio de sessao, prompt de
/// sistema) e juncao dos nomes com e sem prefixo de plugin (0.231).
struct SkillsInjecaoTests {
    private func arquivo(_ linhas: [String]) throws -> URL {
        let pasta = FileManager.default.temporaryDirectory.appendingPathComponent("skills-injecao-\(UUID())")
        try FileManager.default.createDirectory(at: pasta, withIntermediateDirectories: true)
        let url = pasta.appendingPathComponent("sessao.jsonl")
        try (linhas.joined(separator: "\n") + "\n").write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    private func claude() -> SkillUsageLoader.FileSkillSource {
        SkillUsageLoader.FileSkillSource(
            id: "claude", tool: "claude", roots: [], extensions: ["jsonl"],
            needles: SkillUsageLoader.claudeNeedles, parse: SkillUsageLoader.parseClaude,
            injection: SkillInjectionFixtures.index())
    }

    @Test func claudeContaSkillInjetadaPorHookUmaVezPorAbertura() throws {
        let url = try arquivo([
            #"{"type":"attachment","timestamp":"2026-10-20T10:00:00Z","attachment":{"type":"hook_success","#
                + #""hookName":"SessionStart:startup","hookEvent":"SessionStart","toolUseID":"h1","content":"","#
                + #""stdout":"{\"hookSpecificOutput\":{\"additionalContext\":\"**Below is the full content of "#
                + #"your 'superpowers:using-superpowers' skill\"}}"}}"#,
            // Hook que injeta o corpo de uma skill instalada sem citar o nome: reconhecida pelo levantamento.
            #"{"type":"attachment","timestamp":"2026-10-20T10:00:01Z","attachment":{"type":"hook_success","#
                + #""hookName":"SessionStart:startup","hookEvent":"SessionStart","toolUseID":"h2","#
                + #""content":"","stdout":"LAZY DEV MODE ACTIVE\n\n"# + SkillInjectionFixtures.lazyDevBodyJSON
                + #""}}"#,
            // O mesmo texto repetido como contexto adicional nao e outra injecao.
            #"{"type":"attachment","timestamp":"2026-10-20T10:00:01Z","attachment":{"type":"hook_additional_context","#
                + #""hookName":"SessionStart","hookEvent":"SessionStart","#
                + #""content":["full content of your 'superpowers:using-superpowers' skill"]}}"#,
            // Hook de outro evento nao injeta skill.
            #"{"type":"attachment","timestamp":"2026-10-20T10:00:02Z","attachment":{"type":"hook_success","#
                + #""hookName":"PreToolUse:Bash","hookEvent":"PreToolUse","toolUseID":"h9","#
                + #""stdout":"full content of your 'superpowers:brainstorming' skill"}}"#,
            #"{"type":"assistant","timestamp":"2026-10-20T10:00:05Z","message":{"model":"claude-opus-5-5","#
                + #""content":[{"type":"text","text":"ok"}]}}"#,
            // Reinjecao apos compactar nao conta.
            #"{"type":"attachment","timestamp":"2026-10-20T11:00:00Z","attachment":{"type":"hook_success","#
                + #""hookName":"SessionStart:compact","hookEvent":"SessionStart","toolUseID":"h3","#
                + #""stdout":"full content of your 'superpowers:using-superpowers' skill"}}"#,
            // Retomada sem resposta real depois (so erro sintetico): nenhum modelo usou a skill.
            #"{"type":"attachment","timestamp":"2026-10-20T12:00:00Z","attachment":{"type":"hook_success","#
                + #""hookName":"SessionStart:resume","hookEvent":"SessionStart","toolUseID":"h4","#
                + #""stdout":"full content of your 'superpowers:using-superpowers' skill"}}"#,
            #"{"type":"assistant","timestamp":"2026-10-20T12:00:05Z","message":{"model":"<synthetic>","#
                + #""content":[{"type":"text","text":"API Error"}]}}"#
        ])
        let eventos = try SkillUsageLoader.parseClaude(url, claude())
        #expect(eventos.map(\.skill) == ["superpowers:using-superpowers", "lazy-dev"])
        // O registro do hook nao tem modelo: vale o da primeira resposta depois dele.
        #expect(eventos.map(\.model) == ["claude-opus-5-5", "claude-opus-5-5"])
    }

    @Test func qoderContaHookOutputDeInicioDeSessao() throws {
        let url = try arquivo([
            #"{"type":"attachment","timestamp":"2026-08-31T13:15:42Z","attachment":{"type":"hook_output","#
                + #""hookEventName":"SessionStart","output":"You have superpowers.\n\n**Below is the full "#
                + #"content of your 'superpowers:using-superpowers' skill"}}"#,
            #"{"type":"assistant","timestamp":"2026-08-31T13:16:00Z","message":{"model":"qwen3.6-coder","#
                + #""content":[{"type":"text","text":"ok"}]}}"#
        ])
        let eventos = try SkillUsageLoader.parseClaude(url, claude())
        #expect(eventos.map(\.skill) == ["superpowers:using-superpowers"])
        #expect(eventos.first?.model == Aggregation.normalizedModel("qwen3.6-coder"))
    }

    @Test func piContaSkillDoPromptDeSistemaComOModeloEscolhido() throws {
        let url = try arquivo([
            #"{"type":"model_change","id":"m1","timestamp":"2026-10-20T15:15:08Z","provider":"opencode-go","#
                + #""modelId":"glm-5.3"}"#,
            // Corpo de skill instalada no `content` do sistema: reconhecido pelo levantamento.
            #"{"type":"message","id":"s1","timestamp":"2026-10-20T15:15:09Z","message":{"role":"system","#
                + #""content":"<skills>/u/.agents/skills/unslop/SKILL.md</skills><lazy-dev>\n"#
                + SkillInjectionFixtures.lazyDevBodyJSON + #"</lazy-dev>"}}"#,
            // Secao de pacote declarado no settings.json do pi, com texto resumido que nao existe em
            // SKILL.md nenhum: reconhecida pela chave. A secao `docs` e do proprio pi, mesmo com uma
            // skill chamada docs instalada: nao conta.
            #"{"type":"message","id":"s2","timestamp":"2026-10-21T09:00:00Z","message":{"role":"system","#
                + #""content":"preambulo","sections":{"skills":"/u/.agents/skills/unslop/SKILL.md","#
                + #""docs":"Docs\n"# + String(repeating: "Pi docs reference text. ", count: 12) + #"","#
                + #""ponytail":"<ponytail>\nPONYTAIL MODE ACTIVE level: full. "#
                + String(repeating: "Lazy means efficient, not careless. ", count: 8) + #"</ponytail>"}}}"#
        ])
        let fonte = SkillUsageLoader.FileSkillSource(
            id: "pi", tool: "pi", roots: [], extensions: ["jsonl"], parse: SkillUsageLoader.parsePi,
            injection: SkillInjectionFixtures.index(pacotes: ["ponytail", "pi-fff"]))
        let eventos = try SkillUsageLoader.parsePi(url, fonte)
        #expect(eventos.map(\.skill) == ["lazy-dev", "ponytail"])
        #expect(eventos.first?.model == Aggregation.normalizedModel("glm-5.3"))
    }

    @Test func listaDeSkillsDisponiveisNaoEInjecao() {
        let indice = SkillInjectionFixtures.index()
        let lista = "- superpowers:brainstorming: You MUST use this before any creative work\n"
            + "- lazy-dev: Forces the simplest solution that works."
        #expect(SkillUsageLoader.injectedSkills(in: lista, index: indice).isEmpty)
        // Uma frase do corpo citada (num pedido, num documento) nao e a skill injetada.
        let frase = "He said: You are a careful senior developer who prefers the shortest working change."
        #expect(SkillUsageLoader.injectedSkills(in: frase, index: indice).isEmpty)
        #expect(SkillUsageLoader.injectedSkills(in: SkillInjectionFixtures.lazyDevBody, index: indice) == ["lazy-dev"])
    }

    @Test func nomeSemPrefixoJuntaAoPrefixadoQuandoSoUmPluginTemASkill() {
        let data = Date(timeIntervalSince1970: 1_792_000_000)
        let eventos = [
            "using-superpowers", "superpowers:using-superpowers",
            "code-review", "coderabbit:code-review", "cursor-team-kit:code-review",
            "ponytail:ponytail", "ponytail"
        ].map { SkillEvent(skill: $0, model: "", date: data, tool: "codex") }
        let stats = SkillUsageLoader.statsBySkill(SkillUsageLoader.unifyingPluginPrefixes(eventos))
        #expect(stats == [
            .init(name: "ponytail", calls: 2),
            .init(name: "superpowers:using-superpowers", calls: 2),
            .init(name: "code-review", calls: 1),
            .init(name: "coderabbit:code-review", calls: 1),
            .init(name: "cursor-team-kit:code-review", calls: 1)
        ])
    }

    /// Recarga que traz as mesmas skills nao limpa o cache dos graficos: antes a
    /// recarga de fundo refazia todos os graficos a cada hora.
    @Test @MainActor func recargaComAsMesmasSkillsNaoLimpaOCache() async {
        let data = Date(timeIntervalSince1970: 1_792_000_000)
        let eventos = [SkillEvent(skill: "ponytail", model: "", date: data, tool: "codex")]
        let store = UsageStore(settings: AppSettings())
        store.skillEventsLoader = { eventos }
        await store.ensureSkillEvents(force: true)
        let versao = store.dataVersion
        await store.ensureSkillEvents(force: true)
        #expect(store.dataVersion == versao)
    }

    /// Todos os paineis recebem os nomes ja juntados, venha de onde vier a carga.
    @Test @MainActor func painelMostraONomeJuntado() async {
        let data = Date(timeIntervalSince1970: 1_792_000_000)
        let eventos = [
            SkillEvent(skill: "ponytail-review", model: "", date: data, tool: "codex"),
            SkillEvent(skill: "ponytail:ponytail-review", model: "", date: data, tool: "claude")
        ]
        let store = UsageStore(settings: AppSettings())
        store.skillEventsLoader = { eventos }
        await store.ensureSkillEvents(force: true)
        let periodo = data.addingTimeInterval(-60)...data.addingTimeInterval(60)
        let stats = store.skillStats(range: periodo, kind: .skillUsage)
        #expect(stats == [.init(name: "ponytail:ponytail-review", calls: 2)])
    }
}
