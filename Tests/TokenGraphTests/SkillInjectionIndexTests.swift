import Foundation
import Testing
@testable import TokenGraphCore

/// Levantamento das skills instaladas (sem lista fixa no codigo) e reconhecimento da skill injetada
/// so na posicao de injecao de cada ferramenta. Tudo em pastas temporarias.
struct SkillInjectionIndexTests {
    private func pasta() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("skill-indice-\(UUID())")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func gravar(_ texto: String, em url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try texto.write(to: url, atomically: true, encoding: .utf8)
    }

    @Test func levantamentoAchaSkillsEPluginsSemPastaOcultaNemNodeModules() throws {
        let raiz = try pasta()
        defer { try? FileManager.default.removeItem(at: raiz) }
        let skill = SkillInjectionFixtures.lazyDev
        try gravar(skill, em: raiz.appendingPathComponent("skills/alfa/SKILL.md"))
        try gravar(skill, em: raiz.appendingPathComponent("skills/.system/delta/SKILL.md"))
        try gravar(skill, em: raiz.appendingPathComponent("plugins/cache/loja/plug/1.0/skills/bravo/SKILL.md"))
        try gravar(skill, em: raiz.appendingPathComponent(".tmp/plugins/x/skills/c/SKILL.md"))
        try gravar(skill, em: raiz.appendingPathComponent("skills/node_modules/e/SKILL.md"))
        let arquivos = SkillInjectionIndex.skillFiles(roots: [raiz])
        let nomes = arquivos.compactMap { SkillUsageLoader.skillName(fromSkillFile: $0.path) }.sorted()
        #expect(nomes == ["alfa", "delta", "plug:bravo"], "\(arquivos.map(\.path))")
    }

    @Test func skillComTitulosCurtosSeReconheceNoProprioCorpo() {
        let indice = SkillInjectionFixtures.index()
        let corpo = SkillInjectionFixtures.steps.components(separatedBy: "---").last ?? ""
        #expect(indice.skills(in: "STEPS ACTIVE\n" + corpo) == ["steps"])
    }

    @Test func leituraEmParaleloLeTodasEUneCopiasIguais() throws {
        let raiz = try pasta()
        defer { try? FileManager.default.removeItem(at: raiz) }
        try gravar(SkillInjectionFixtures.lazyDev, em: raiz.appendingPathComponent("skills/lazy-dev/SKILL.md"))
        try gravar(SkillInjectionFixtures.lazyDev, em: raiz.appendingPathComponent("plugins/cache/l/p/1/skills/lazy-dev/SKILL.md"))
        try gravar(SkillInjectionFixtures.lazyDev, em: raiz.appendingPathComponent("plugins/cache/l/p/2/skills/lazy-dev/SKILL.md"))
        try gravar(SkillInjectionFixtures.steps, em: raiz.appendingPathComponent("skills/steps/SKILL.md"))
        let skills = SkillInjectionIndex.readSkills(roots: [raiz])
        // Todas as copias sao lidas (mesmo nome e tamanho nao garante o mesmo texto).
        #expect(skills.map(\.nome).sorted() == ["lazy-dev", "p:lazy-dev", "p:lazy-dev", "steps"])
        let indice = SkillInjectionIndex.build(skills, pacotes: [])
        // `lazy-dev` solto e `p:lazy-dev` sao a mesma skill: um nome so, o do plugin.
        #expect(indice.skills(in: SkillInjectionFixtures.lazyDevBody) == ["p:lazy-dev"])
    }

    @Test func versoesDaMesmaSkillNaoSomamTrechos() {
        // Tres versoes do plugin com textos diferentes (12 trechos cada, 36 no total): somando, a regra
        // de metade pediria 18 e a injecao de uma versao casa 12. Vale por copia.
        let corpos = ["alpha", "bravo", "charlie"].map { versao in
            (1...9).map { "Release \(versao) rule \($0) keeps every change small, reviewed and tested first." }
                .joined(separator: "\n")
        }
        let indice = SkillInjectionIndex.build(
            corpos.map { SkillInjectionIndex.parse("---\nname: x\n---\n" + $0, nome: "p:lazy-dev") }, pacotes: [])
        for corpo in corpos { #expect(indice.skills(in: corpo) == ["p:lazy-dev"]) }
    }

    @Test func pastaDeSkillsQueELinkSimbolicoEntraNoLevantamento() throws {
        let raiz = try pasta()
        let fora = try pasta()
        defer {
            try? FileManager.default.removeItem(at: raiz)
            try? FileManager.default.removeItem(at: fora)
        }
        try gravar(SkillInjectionFixtures.lazyDev, em: fora.appendingPathComponent("lazy-dev/SKILL.md"))
        try gravar(SkillInjectionFixtures.steps, em: fora.appendingPathComponent("steps/SKILL.md"))
        // `skills` e link para uma pasta sem `skills` no caminho: o nome sai do caminho do link.
        try FileManager.default.createSymbolicLink(at: raiz.appendingPathComponent("skills"), withDestinationURL: fora)
        let nomes = SkillInjectionIndex.skillFiles(roots: [raiz])
            .compactMap { SkillUsageLoader.skillName(fromSkillFile: $0.path) }.sorted()
        #expect(nomes == ["lazy-dev", "steps"])
    }

    @Test func paragrafoComumEntreSkillsNaoContaAOutra() {
        let paragrafo = (1...6).map { "Shared rule number \($0) keeps the review strict and the diff small." }
            .joined(separator: "\n")
        let introAlfa = "Alfa reviews pull requests line by line and asks for tests on every changed branch of logic."
        let introBeta = "Beta audits a whole repository at once and reports dependencies that nobody imports anymore."
        let alfa = "---\nname: alfa\n---\n# Alfa review\n" + introAlfa + "\n" + paragrafo
        let beta = "---\nname: beta\n---\n# Beta audit with a much longer heading line\n" + introBeta + "\n" + paragrafo
        let indice = SkillInjectionIndex.build(
            [SkillInjectionIndex.parse(alfa, nome: "alfa"), SkillInjectionIndex.parse(beta, nome: "beta")], pacotes: [])
        // A lista comum fica em posicoes diferentes nas duas: injetar a alfa nao conta a beta.
        #expect(indice.skills(in: "# Alfa review\n" + introAlfa + "\n" + paragrafo) == ["alfa"])
        #expect(indice.skills(in: "# Beta audit with a much longer heading line\n" + introBeta + "\n" + paragrafo) == ["beta"])
        // Quase tudo igual: nenhuma das duas e reconhecivel (nunca a errada).
        let iguais = SkillInjectionIndex.build(
            [SkillInjectionIndex.parse("# A\n" + paragrafo, nome: "alfa"),
             SkillInjectionIndex.parse("# Beta longa\n" + paragrafo, nome: "beta")], pacotes: [])
        #expect(iguais.skills(in: "# A\n" + paragrafo).isEmpty)
    }

    @Test func skillPropriaComNomeDePluginNaoViraODoPlugin() {
        let propria = SkillInjectionIndex.parse(SkillInjectionFixtures.lazyDev, nome: "code-review")
        let plugin = SkillInjectionIndex.parse(SkillInjectionFixtures.steps, nome: "coderabbit:code-review")
        let indice = SkillInjectionIndex.build([propria, plugin], pacotes: [])
        #expect(indice.skills(in: SkillInjectionFixtures.lazyDevBody) == ["code-review"])
    }

    @Test func secaoDoPacoteNaoDuplicaASkillAchadaPeloCorpo() {
        let indice = SkillInjectionIndex.build(
            [SkillInjectionIndex.parse(SkillInjectionFixtures.lazyDev, nome: "plug:lazy-dev")],
            pacotes: ["plug", "lazy-dev"])
        let secao = "<plug>plug ativo\n" + SkillInjectionFixtures.lazyDevBody + "</plug>"
        let mensagem: [String: Any] = ["role": "system", "sections": ["plug": secao, "lazy-dev": "lazy-dev " + secao]]
        #expect(SkillUsageLoader.systemInjections(mensagem, index: indice) == ["plug:lazy-dev"])
    }

    @Test func fraseENomeDaMesmaInjecaoContamUmaVez() {
        let indice = SkillInjectionIndex.build(
            [SkillInjectionIndex.parse(SkillInjectionFixtures.lazyDev, nome: "lazy-dev")], pacotes: [])
        let texto = "Below is the full content of your 'plug:lazy-dev' skill\n" + SkillInjectionFixtures.lazyDevBody
        #expect(SkillUsageLoader.injectedSkills(in: texto, index: indice) == ["plug:lazy-dev"])
    }

    @Test func pluginsDiferentesComOMesmoNomeNaoMisturam() {
        let skills = ["a:review", "b:review"].map {
            SkillInjectionIndex.parse(SkillInjectionFixtures.lazyDev, nome: $0)
        }
        // Mesmo corpo em dois plugins: nao da para saber qual foi injetado, nenhum conta.
        #expect(SkillInjectionIndex.build(skills, pacotes: []).skills(in: SkillInjectionFixtures.lazyDevBody).isEmpty)
    }

    @Test func corpoIgualEmSkillsDiferentesNaoReconheceNenhuma() {
        let skills = ["x", "y"].map { SkillInjectionIndex.parse(SkillInjectionFixtures.lazyDev, nome: $0) }
        let indice = SkillInjectionIndex.build(skills, pacotes: [])
        #expect(indice.skills(in: SkillInjectionFixtures.lazyDevBody).isEmpty)
    }

    @Test func mesmaSkillComEPrefixoDePluginViraUmNomeSo() {
        let skills = ["plug:lazy-dev", "lazy-dev"].map {
            SkillInjectionIndex.parse(SkillInjectionFixtures.lazyDev, nome: $0)
        }
        let indice = SkillInjectionIndex.build(skills, pacotes: [])
        #expect(indice.skills(in: SkillInjectionFixtures.lazyDevBody) == ["plug:lazy-dev"])
    }

    @Test func corpoComEscapesEQuebrasDiferentesAindaEReconhecido() {
        let indice = SkillInjectionFixtures.index()
        // Hook que devolve JSON com o corpo escapado, travessao em — e o texto reembrulhado.
        let corpo = SkillInjectionFixtures.lazyDevBody.replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "over clever", with: "over\n clever")
        let json = try? JSONSerialization.data(withJSONObject: ["hookSpecificOutput": [
            "additionalContext": "LAZY DEV \u{2014} \"ativo\"\n" + corpo
        ]])
        let texto = String(data: json ?? Data(), encoding: .utf8) ?? ""
        #expect(SkillUsageLoader.injectedSkills(in: texto, index: indice) == ["lazy-dev"])
    }

    @Test func nomesDosPacotesDoPi() throws {
        let raiz = try pasta()
        defer { try? FileManager.default.removeItem(at: raiz) }
        let settings = raiz.appendingPathComponent("settings.json")
        try gravar(
            #"{"packages":["git:github.com/autor/ponytail","npm:@escopo/pi-fff","npm:pi-context-view@1.2.0","#
                + #"{"source":"git:github.com/outro/review-loop.git"}]}"#, em: settings)
        #expect(
            SkillInjectionIndex.packageNames(settings: [settings, raiz.appendingPathComponent("nao-existe.json")])
                == ["ponytail", "pi-fff", "pi-context-view", "review-loop"])
    }

    @Test func zcodeSoContaOHookDasMensagensNaoADescricaoDasFerramentas() {
        let indice = SkillInjectionFixtures.index()
        let soFerramentas: [String: Any] = ["request": ["body": [
            "tools": [["description": "Loads the full content of your 'superpowers:brainstorming' skill"]],
            "messages": [["role": "user", "content": "oi"]]
        ]]]
        #expect(SkillUsageLoader.zcodeHookSkills(soFerramentas, index: indice).isEmpty)
        let comHook: [String: Any] = ["request": ["body": ["messages": [[
            "role": "user",
            "content": [["type": "text", "text": "<system-reminder>\nSessionStart hook additional context: "
                + SkillInjectionFixtures.lazyDevBody + "</system-reminder>"]]
        ]]]]]
        #expect(SkillUsageLoader.zcodeHookSkills(comHook, index: indice) == ["lazy-dev"])
    }

    @Test func cursorSoContaOContextoDeHooksNaoOPedidoDoUsuario() throws {
        let raiz = try pasta()
        defer { try? FileManager.default.removeItem(at: raiz) }
        let fonte = SkillUsageLoader.FileSkillSource(
            id: "cursor", tool: "cursor", roots: [], extensions: ["jsonl"],
            needles: [SkillUsageLoader.cursorHooksOpen], parse: SkillUsageLoader.parseCursorTranscript,
            injection: SkillInjectionFixtures.index())
        func linha(_ texto: String) -> String {
            let objeto: [String: Any] = ["role": "user", "message": ["content": [["type": "text", "text": texto]]]]
            return String(data: (try? JSONSerialization.data(withJSONObject: objeto)) ?? Data(), encoding: .utf8) ?? ""
        }
        let pedido = raiz.appendingPathComponent("pedido.jsonl")
        try gravar(linha("<user_query>explique isto: " + SkillInjectionFixtures.lazyDevBody + "</user_query>") + "\n",
            em: pedido)
        #expect(try SkillUsageLoader.parseCursorTranscript(pedido, fonte).isEmpty)
        let hook = raiz.appendingPathComponent("hook.jsonl")
        // Dois blocos de hooks: a skill do segundo, depois de 40 KB de regras, tambem conta.
        let regras = String(repeating: "Regra do projeto. ", count: 2_300)
        try gravar(
            linha("<hooks_context>\n" + regras + "\n</hooks_context>\n<hooks_context>\n" + regras
                + SkillInjectionFixtures.lazyDevBody + "\n</hooks_context>") + "\n",
            em: hook)
        #expect(try SkillUsageLoader.parseCursorTranscript(hook, fonte).map(\.skill) == ["lazy-dev"])
        // Tag citada sem fechar num pedido nao e contexto de hook.
        let citada = raiz.appendingPathComponent("citada.jsonl")
        try gravar(linha("o que e <hooks_context? " + SkillInjectionFixtures.lazyDevBody) + "\n", em: citada)
        #expect(try SkillUsageLoader.parseCursorTranscript(citada, fonte).isEmpty)
    }
}
