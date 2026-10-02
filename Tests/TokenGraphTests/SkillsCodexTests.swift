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
        #expect(SkillUsageLoader.codexSkillName(itemJSON: json) == "root-cause-tracing")
    }

    @Test func leituraDeSkillDePluginContaPeloNomeDaSkill() {
        let json = item(
            acao: "read",
            caminho: "/Users/menon/.codex/plugins/cache/openai-curated-remote/coderabbit/1.1.4/skills/coderabbit-review/SKILL.md")
        #expect(SkillUsageLoader.codexSkillName(itemJSON: json) == "coderabbit-review")
    }

    @Test func grepEListagemNaoContamComoUso() {
        let busca = item(acao: "search", caminho: "/Users/menon/.codex/skills/commit/SKILL.md")
        #expect(SkillUsageLoader.codexSkillName(itemJSON: busca) == nil)
        let listagem = item(acao: "list_files", caminho: "/Users/menon/.codex/skills/commit/SKILL.md")
        #expect(SkillUsageLoader.codexSkillName(itemJSON: listagem) == nil)
    }

    @Test func caminhoForaDaPastaDeSkillsNaoConta() {
        let json = item(acao: "read", caminho: "/Users/menon/git/projeto/SKILL.md")
        #expect(SkillUsageLoader.codexSkillName(itemJSON: json) == nil)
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
        let modelos = SkillUsageLoader.threadModels(in: banco)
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
        let semWal = SkillUsageLoader.stamp(for: [banco])
        let wal = pasta.appendingPathComponent("db.sqlite-wal")
        try Data("wal-1".utf8).write(to: wal)
        let comWal = SkillUsageLoader.stamp(for: [banco])
        #expect(semWal != comWal)
        // Outra gravacao no wal (tamanho diferente) tambem invalida.
        try Data("wal-maior-2".utf8).write(to: wal)
        #expect(SkillUsageLoader.stamp(for: [banco]) != comWal)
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
        #expect(SkillUsageLoader.codexSkillName(itemJSON: json) == nil)
    }

    /// Sem `commandActions` estruturado, vale o comando, e ele precisa ser uma
    /// leitura do caminho da skill.
    @Test func semAcoesValeOComando() {
        let leitura = #"{"type":"commandExecution","command":"cat /Users/menon/.agents/skills/deslop/SKILL.md"}"#
        #expect(SkillUsageLoader.codexSkillName(itemJSON: leitura) == "deslop")
        let busca = #"{"type":"commandExecution","command":"rg -n SKILL.md /Users/menon/.agents/skills"}"#
        #expect(SkillUsageLoader.codexSkillName(itemJSON: busca) == nil)
    }

    @Test func nomeCuringaContinuaRecusado() {
        let json = item(acao: "read", caminho: "/Users/menon/.codex/skills/*/SKILL.md")
        #expect(SkillUsageLoader.codexSkillName(itemJSON: json) == nil)
    }
}
