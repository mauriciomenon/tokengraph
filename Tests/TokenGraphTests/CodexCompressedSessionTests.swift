import Foundation
import libzstd
import Testing
@testable import TokenGraphCore

/// O Codex comprime sessoes antigas em `.jsonl.zst`; o leitor precisa le-las
/// igual ao JSONL puro para reimportar metadados antes de a fonte sumir.
struct CodexCompressedSessionTests {
    private let sessao = """
        {"timestamp":"2026-05-04T10:00:00Z","type":"session_meta","payload":{"id":"sessao-zst"}}
        {"timestamp":"2026-05-04T10:00:01Z","type":"turn_context","payload":{"model":"gpt-6-sol","effort":"high"}}
        {"timestamp":"2026-05-04T10:00:02Z","type":"response_item","payload":{"type":"message","content":"texto"}}
        {"timestamp":"2026-05-04T10:00:03Z","type":"event_msg","payload":{"type":"token_count","info":\
        {"total_token_usage":{"input_tokens":100,"cached_input_tokens":60,"output_tokens":20,\
        "reasoning_output_tokens":7,"total_tokens":120}}}}
        {"timestamp":"2026-05-04T10:00:09Z","type":"event_msg","payload":{"type":"token_count","info":\
        {"total_token_usage":{"input_tokens":150,"cached_input_tokens":90,"output_tokens":30,\
        "reasoning_output_tokens":9,"total_tokens":180}}}}

        """

    private func comprimir(_ texto: String) throws -> Data {
        let entrada = Data(texto.utf8)
        var saida = Data(count: ZSTD_compressBound(entrada.count))
        let tamanho = saida.withUnsafeMutableBytes { destino in
            entrada.withUnsafeBytes { origem in
                ZSTD_compress(destino.baseAddress, destino.count, origem.baseAddress, origem.count, 3)
            }
        }
        #expect(ZSTD_isError(tamanho) == 0)
        return saida.prefix(tamanho)
    }

    @Test func sessaoComprimidaRendeOsMesmosEventosQueAPura() throws {
        let raiz = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: raiz) }
        let pura = raiz.appendingPathComponent("pura")
        let zst = raiz.appendingPathComponent("zst")
        for pasta in [pura, zst] {
            try FileManager.default.createDirectory(at: pasta, withIntermediateDirectories: true)
        }
        try sessao.write(to: pura.appendingPathComponent("rollout-a.jsonl"), atomically: true, encoding: .utf8)
        try comprimir(sessao).write(to: zst.appendingPathComponent("rollout-a.jsonl.zst"))
        try Data("lixo".utf8).write(to: zst.appendingPathComponent("outro.zst"))

        let esperado = try CodexLoader.load(previous: nil, stamps: [:], force: true, roots: [pura]).events
        let lido = try CodexLoader.load(previous: nil, stamps: [:], force: true, roots: [zst]).events
        #expect(esperado.count == 2)
        #expect(lido.map(\.total) == [120, 60])
        #expect(lido.map(\.sourceEventID) == esperado.map(\.sourceEventID))
        #expect(lido.first?.metadata?.reasoningTokens == 7)
        #expect(lido.first?.metadata?.sessionID == "sessao-zst")
        #expect(lido.first?.metadata?.sourcePath?.hasSuffix("rollout-a.jsonl") == true)

        #expect(UsageSources.accepts(zst.appendingPathComponent("rollout-a.jsonl.zst"), tool: .codex, in: zst))
        #expect(!UsageSources.accepts(zst.appendingPathComponent("outro.zst"), tool: .codex, in: zst))
        let carimbos = try UsageCache.currentStamps(roots: { $0 == .codex ? [zst] : [] })
        #expect(carimbos.keys.contains { $0.hasSuffix("rollout-a.jsonl.zst") })
    }
}
