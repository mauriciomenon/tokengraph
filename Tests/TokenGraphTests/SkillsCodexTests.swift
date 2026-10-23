import Foundation
import SQLite3
import Testing
@testable import TokenGraphCore

/// Fonte Codex (0.109): o uso de skill e a acao de LEITURA do
/// .../skills/<nome>/SKILL.md registrada em `commandActions` no proprio indice
/// do app (`thread_history_N.sqlite`). O mesmo caminho aparece em grep,
/// listagem e no eco do comando no historico: nada disso e uso de skill.
struct SkillsCodexTests {
    private func item(acao: String, caminho: String) -> String {
        """
        {"type":"commandExecution","id":"exec-1","command":"/bin/zsh -lc \\"sed -n '1,40p' \(caminho)\\"",\
        "commandActions":[{"type":"\(acao)","command":"sed -n '1,40p' \(caminho)",\
        "name":"SKILL.md","path":"\(caminho)"}],"aggregatedOutput":"---\\nname: x"}
        """
    }

    @Test func leituraDoSkillMdContaComoUso() {
        let json = item(acao: "read", caminho: "/Users/menon/.agents/skills/root-cause-tracing/SKILL.md")
        #expect(SkillUsageLoader.codexSkillNames(itemJSON: json).first == "root-cause-tracing")
    }

    @Test func leituraDeSkillDePluginContaComPrefixoDoPlugin() {
        let json = item(
            acao: "read",
            caminho:
                "/Users/menon/.codex/plugins/cache/openai-curated-remote/"
                + "coderabbit/1.1.4/skills/coderabbit-review/SKILL.md"
        )
        #expect(SkillUsageLoader.codexSkillNames(itemJSON: json).first == "coderabbit:coderabbit-review")
    }

    @Test func grepEListagemNaoContamComoUso() {
        let busca = item(acao: "search", caminho: "/Users/menon/.codex/skills/commit/SKILL.md")
        #expect(SkillUsageLoader.codexSkillNames(itemJSON: busca).first == nil)
        let listagem = item(acao: "list_files", caminho: "/Users/menon/.codex/skills/commit/SKILL.md")
        #expect(SkillUsageLoader.codexSkillNames(itemJSON: listagem).first == nil)
    }

    @Test func caminhoForaDaPastaDeSkillsNaoConta() {
        let json = item(acao: "read", caminho: "/Users/menon/git/projeto/SKILL.md")
        #expect(SkillUsageLoader.codexSkillNames(itemJSON: json).first == nil)
    }

    /// Modelo por thread: vem do outro banco do Codex (tabela threads), pela
    /// mesma thread_id; linha sem modelo nao vira rotulo.
    @Test func modeloDaThreadVemDoBancoDeEstado() throws {
        let pasta = FileManager.default.temporaryDirectory
            .appendingPathComponent("tg-codex-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: pasta, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: pasta) }
        let banco = pasta.appendingPathComponent("state_9.sqlite")
        var conexao: OpaquePointer?
        #expect(sqlite3_open(banco.path, &conexao) == SQLITE_OK)
        defer { sqlite3_close(conexao) }
        let setup = """
            CREATE TABLE threads (id TEXT PRIMARY KEY, model TEXT);
            INSERT INTO threads (id, model) VALUES ('t1','gpt-5.6-sol'), ('t2',''), ('t3',NULL);
            """
        #expect(sqlite3_exec(conexao, setup, nil, nil, nil) == SQLITE_OK)
        let modelos = try SkillUsageLoader.threadModels(in: banco)
        #expect(modelos["t1"] == "gpt-5.6-sol")
        #expect(modelos["t2"] == nil)
        #expect(modelos["t3"] == nil)
    }

    /// Carimbo das fontes: gravacao que ainda esta no -wal (sem checkpoint) tem
    /// de invalidar o cache, senao o painel de skills congela com a contagem
    /// antiga ate o banco ser checkpointado.
    @Test func carimboIncluiOWalDoBanco() throws {
        let pasta = FileManager.default.temporaryDirectory
            .appendingPathComponent("tg-carimbo-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: pasta, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: pasta) }
        let banco = pasta.appendingPathComponent("db.sqlite")
        try Data("banco".utf8).write(to: banco)
        let semWal = try SkillUsageLoader.stamp(for: [banco])
        let wal = pasta.appendingPathComponent("db.sqlite-wal")
        try Data("wal-1".utf8).write(to: wal)
        let comWal = try SkillUsageLoader.stamp(for: [banco])
        #expect(semWal != comWal)
        // Outra gravacao no wal (tamanho diferente) tambem invalida.
        try Data("wal-maior-2".utf8).write(to: wal)
        #expect(try SkillUsageLoader.stamp(for: [banco]) != comWal)
    }

    /// O caminho citado DENTRO do conteudo lido (ou do proprio comando) nao e
    /// invocacao: so a acao tipada como leitura do SKILL.md conta. Sem isso, ler
    /// `config.toml` que cita uma skill virava uso dela.
    @Test func caminhoCitadoNoConteudoNaoConta() {
        let json = """
            {"type":"commandExecution","id":"exec-2","command":"sed -n '1,220p' ~/.codex/config.toml",\
            "commandActions":[{"type":"read","command":"sed -n '1,220p' ~/.codex/config.toml",\
            "name":"config.toml","path":"/Users/menon/.codex/config.toml"}],\
            "aggregatedOutput":"# veja /Users/menon/.agents/skills/render-deploy/SKILL.md"}
            """
        #expect(SkillUsageLoader.codexSkillNames(itemJSON: json).first == nil)
    }

    /// Sem `commandActions` estruturado, vale o comando, e ele precisa ser uma
    /// leitura do caminho da skill.
    @Test func semAcoesValeOComando() {
        let leitura = #"{"type":"commandExecution","command":"cat /Users/menon/.agents/skills/deslop/SKILL.md"}"#
        #expect(SkillUsageLoader.codexSkillNames(itemJSON: leitura).first == "deslop")
        let busca = #"{"type":"commandExecution","command":"rg -n SKILL.md /Users/menon/.agents/skills"}"#
        #expect(SkillUsageLoader.codexSkillNames(itemJSON: busca).first == nil)
    }

    /// Placeholder de documentacao e texto citado NUNCA sao nome de skill: o
    /// `<nome>` vinha de um texto de ajuda (`.../skills/<nome>/SKILL.md`) e
    /// aparecia no painel como skill chamada, em segundo lugar.
    @Test func placeholderETextoCitadoNaoSaoNomeDeSkill() {
        let recusados = [
            "<nome>", "${skill}", "a b", "\"aspas\"", "../etc", "*", "**", "r*", "[a-z]", "a/../b", "nome>", "{x}",
            "nome\t"
        ]
        for nome in recusados {
            #expect(!SkillUsageLoader.validSkillName(nome), "aceitou nome invalido: \(nome)")
        }
        // E o caminho tambem recusa, que e por onde o placeholder entrava.
        #expect(SkillUsageLoader.skillPath("leia ~/.agents/skills/<nome>/SKILL.md para saber") == nil)
        #expect(SkillUsageLoader.skillPath("cat ~/.agents/skills/*/SKILL.md") == nil)

        let aceitos = [
            "adversarial-review", "code-review", "computer-use", "surgical-patch",
            "superpowers:systematic-debugging", "computer-use:computer-use",
            "coderabbit-review", "i-have-adhd", "w11arm-vm-access", "glm-5.3-tool",
            "commit_2", "_legacy", "testing-qa", "caveman-evidence-review"
        ]
        for nome in aceitos {
            #expect(SkillUsageLoader.validSkillName(nome), "recusou nome valido: \(nome)")
        }
    }

    @Test func nomeCuringaContinuaRecusado() {
        let json = item(acao: "read", caminho: "/Users/menon/.codex/skills/*/SKILL.md")
        #expect(SkillUsageLoader.codexSkillNames(itemJSON: json).first == nil)
    }

    /// A fonte le os bancos da `home` recebida (como as outras fontes) e
    /// escolhe o maior numero de versao de historico e de estado.
    @Test func fonteUsaAHomeRecebidaEOMaiorNumero() throws {
        let home = FileManager.default.temporaryDirectory
            .appendingPathComponent("tg-codex-home-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: home) }
        let pasta = home.appendingPathComponent(".codex", isDirectory: true)
        try FileManager.default.createDirectory(at: pasta, withIntermediateDirectories: true)
        for nome in ["thread_history_1", "thread_history_12", "thread_history_3", "state_2", "state_10"] {
            try Data().write(to: pasta.appendingPathComponent("\(nome).sqlite"))
        }
        let fonte = SkillUsageLoader.codexSource(home: home)
        #expect(fonte.databases.map(\.lastPathComponent) == ["thread_history_12.sqlite"])
        #expect(fonte.stampExtras.map(\.lastPathComponent) == ["state_10.sqlite"])
        let vazia = SkillUsageLoader.codexSource(home: home.appendingPathComponent("nada"))
        #expect(vazia.databases.isEmpty)
        #expect(vazia.stampExtras.isEmpty)
    }
}
