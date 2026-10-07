import Foundation
import Testing
@testable import TokenGraphCore

/// Sessao bifurcada repete o session_meta da origem; chamadas no mesmo
/// instante nos dois arquivos nao podem derrubar a leitura do Codex.
struct CodexForkedSessionTests {
    private let pai = "01a05551-fc4e-7ce0-b0d5-23ac2202505b"
    private let filho = "01a05556-47c3-7d11-9c33-b34215bf1a51"

    private func contagem(_ total: Int) -> String {
        """
        {"timestamp":"2026-08-31T01:14:16.271Z","type":"event_msg","payload":{"type":"token_count","info":\
        {"total_token_usage":{"input_tokens":\(total),"output_tokens":0,"total_tokens":\(total)}}}}
        """
    }

    private func gravar(_ pasta: URL, _ nome: String, _ linhas: [String]) throws {
        try (linhas.joined(separator: "\n") + "\n")
            .write(to: pasta.appendingPathComponent(nome), atomically: true, encoding: .utf8)
    }

    @Test func colisaoEntreSessaoDeOrigemEFilhaViraDuasChamadas() throws {
        let pasta = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: pasta, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: pasta) }
        let metaPai = #"{"timestamp":"2026-08-31T00:57:11Z","type":"session_meta","payload":{"id":"\#(pai)"}}"#
        let metaFilho = #"{"timestamp":"2026-08-31T01:01:52Z","type":"session_meta","payload":{"id":"\#(filho)"}}"#
        try gravar(pasta, "rollout-2026-08-30T21-57-11-\(pai).jsonl", [metaPai, contagem(500)])
        try gravar(pasta, "rollout-2026-08-30T22-01-52-\(filho).jsonl", [metaFilho, metaPai, contagem(70)])

        let eventos = try CodexLoader.load(previous: nil, stamps: [:], force: true, roots: [pasta]).events
        #expect(eventos.map(\.total) == [500, 70])
        #expect(eventos.map(\.sourceEventID) == [
            "codex-legacy:\(pai):1788138856.271:0", "codex-legacy:\(filho):1788138856.271:0"])
    }

    @Test func contextoDaSessaoAcompanhaCadaEventoEVaiOPrimeiroMeta() throws {
        let pasta = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: pasta, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: pasta) }
        let metaFilho = #"{"timestamp":"2026-08-31T01:01:52Z","type":"session_meta","payload":{"id":"\#(filho)","#
            + #""cwd":"/filho","cli_version":"0.99","originator":"codex_cli_rs","git":{"branch":"dev"}}}"#
        let metaPai = #"{"timestamp":"2026-08-31T00:57:11Z","type":"session_meta","payload":{"id":"\#(pai)","#
            + #""cwd":"/pai","git":{"branch":"main"}}}"#
        try gravar(pasta, "rollout-b-\(filho).jsonl", [metaFilho, metaPai, contagem(70)])

        let evento = try #require(try CodexLoader.load(previous: nil, stamps: [:], force: true, roots: [pasta])
            .events.first)
        let bruto = try #require(evento.metadata?.sourceUsageJSON)
        let raiz = try #require(JSONValue.object(JSONValue.parse(Data(bruto.utf8))))
        let registro = try #require(JSONValue.object(raiz["recordMetadata"]))
        #expect(JSONValue.string(registro["cwd"]) == "/filho")
        #expect(JSONValue.string(registro["cli_version"]) == "0.99")
        #expect(JSONValue.string(JSONValue.object(registro["git"])?["branch"]) == "dev")
    }

    @Test func copiaIdenticaEmOutroArquivoContinuaUmaChamada() throws {
        let pasta = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: pasta, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: pasta) }
        let meta = #"{"timestamp":"2026-08-31T00:57:11Z","type":"session_meta","payload":{"id":"\#(pai)"}}"#
        try gravar(pasta, "rollout-a-\(pai).jsonl", [meta, contagem(500)])
        try gravar(pasta, "rollout-b-\(filho).jsonl", [meta, contagem(500)])

        let eventos = try CodexLoader.load(previous: nil, stamps: [:], force: true, roots: [pasta]).events
        #expect(eventos.map(\.total) == [500])
    }
}
