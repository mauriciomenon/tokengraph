import Foundation
import Testing
@testable import TokenGraphCore

/// Cada chamada do Codex aparece duas vezes: `token_usage_record` (resposta) e, segundos depois,
/// `token_count`. Depois de uma compactacao o acumulado da resposta (`thread_token_usage`) fica
/// acima do `total_token_usage` do `token_count`, e a chamada passava a contar duas vezes.
struct CodexCompactionDuplicateTests {
    private func usage(_ input: Int, _ output: Int) -> String {
        #"{"input_tokens":\#(input),"cached_input_tokens":0,"output_tokens":\#(output),"total_tokens":\#(input + output)}"#
    }

    private func resposta(_ id: String, _ stamp: String, input: Int, output: Int, thread: Int) -> String {
        #"{"timestamp":"\#(stamp)","type":"token_usage_record","payload":{"response_id":"\#(id)","usage":\#(usage(input, output)),"thread_token_usage":\#(usage(thread, 0))}}"#
    }

    private func contagem(_ stamp: String, input: Int, output: Int, total: Int) -> String {
        #"{"timestamp":"\#(stamp)","type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":\#(usage(total, 0)),"last_token_usage":\#(usage(input, output))}}}"#
    }

    private func carregar(_ linhas: [String]) throws -> [TokenEvent] {
        let pasta = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: pasta, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: pasta) }
        let arquivo = pasta.appendingPathComponent("rollout-a-01a108d9-5093-7110-a991-fdaf4eeee171.jsonl")
        try (linhas.joined(separator: "\n") + "\n").write(to: arquivo, atomically: true, encoding: .utf8)
        return try CodexLoader.events(in: arquivo)
    }

    @Test func chamadaAposCompactacaoContaUmaVez() throws {
        // Acumulado da resposta: 1000, 1300 (compactacao soma 200 so no da resposta), 1700.
        let eventos = try carregar([
            resposta("r1", "2026-10-05T01:00:00.000Z", input: 1000, output: 0, thread: 1000),
            contagem("2026-10-05T01:00:01.500Z", input: 1000, output: 0, total: 1000),
            resposta("r2", "2026-10-05T01:01:00.000Z", input: 300, output: 0, thread: 1300 + 200),
            contagem("2026-10-05T01:01:01.500Z", input: 300, output: 0, total: 1300),
            resposta("r3", "2026-10-05T01:02:00.000Z", input: 400, output: 0, thread: 1700 + 200),
            contagem("2026-10-05T01:02:01.500Z", input: 400, output: 0, total: 1700),
        ])
        #expect(eventos.map(\.total).reduce(0, +) == 1700)
        #expect(eventos.filter { $0.total > 0 }.count == 3)
    }

    @Test func chamadasDeUsoIgualContamCadaUmaUmaVez() throws {
        let eventos = try carregar([
            resposta("r1", "2026-10-05T01:00:00.000Z", input: 500, output: 0, thread: 500 + 200),
            resposta("r2", "2026-10-05T01:00:05.000Z", input: 500, output: 0, thread: 1000 + 200),
            contagem("2026-10-05T01:00:06.000Z", input: 500, output: 0, total: 500),
            contagem("2026-10-05T01:00:07.000Z", input: 500, output: 0, total: 1000),
        ])
        #expect(eventos.map(\.total).reduce(0, +) == 1000)
    }
}
