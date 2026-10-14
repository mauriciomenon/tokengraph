import Foundation
import Testing
@testable import TokenGraphCore

struct ParallelSlicesTests {
    private struct Falha: Error, Equatable { let indice: Int }

    @Test func valoresSaemNaOrdemDosIndicesMesmoComTarefasConcorrentes() throws {
        let fatias = ParallelSlices<Int>(count: 500)
        DispatchQueue.concurrentPerform(iterations: 500) { indice in
            fatias.store(.success(indice * 2), at: indice)
        }
        #expect(try fatias.values() == (0..<500).map { $0 * 2 })
    }

    @Test func primeiroErroPorIndiceInterrompeComoNaLeituraSerial() {
        let fatias = ParallelSlices<Int>(count: 4)
        for indice in [3, 1, 0, 2] {
            fatias.store(indice == 1 || indice == 3 ? .failure(Falha(indice: indice)) : .success(indice), at: indice)
        }
        #expect(throws: Falha(indice: 1)) { try fatias.values() }
    }

    @Test func leituraDoClaudeComMemoriaIgualACompletaEArquivoAlteradoERelido() throws {
        let raiz = FileManager.default.temporaryDirectory
            .appendingPathComponent("tg-claude-memoria-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: raiz) }
        try FileManager.default.createDirectory(at: raiz, withIntermediateDirectories: true)
        func linha(_ id: String, bloco: Int, segundo: Int) -> String {
            let mensagem = #"{"id":"\#(id)","model":"m","usage":{"input_tokens":10,"output_tokens":4}}"#
            return #"{"timestamp":"2026-10-12T10:00:0\#(segundo)Z","sessionId":"s","requestId":"r-\#(id)","#
                + #""uuid":"u\#(id)\#(bloco)","apiBlockIndex":\#(bloco),"message":\#(mensagem)}"#
        }
        let arquivo = raiz.appendingPathComponent("s.jsonl")
        try [linha("a", bloco: 0, segundo: 1), linha("a", bloco: 1, segundo: 2)].joined(separator: "\n")
            .appending("\n").write(to: arquivo, atomically: true, encoding: .utf8)
        let primeira = try ClaudeLoader.load(roots: [raiz])
        let segunda = try ClaudeLoader.load(roots: [raiz])
        // Da memoria sai exatamente o mesmo evento, metadados e evidencia dos blocos inclusos.
        #expect(primeira.count == 1 && segunda == primeira)
        let handle = try FileHandle(forWritingTo: arquivo)
        try handle.seekToEnd()
        try handle.write(contentsOf: Data((linha("b", bloco: 0, segundo: 3) + "\n").utf8))
        try handle.close()
        let terceira = try ClaudeLoader.load(roots: [raiz])
        #expect(terceira.count == 2)
        #expect(terceira.first { $0.sourceEventID == "a" } == primeira.first)
    }

    @Test func leituraDoClaudeComArquivosCompartilhandoIdEIgualEmCadaExecucao() throws {
        let raiz = FileManager.default.temporaryDirectory
            .appendingPathComponent("tg-claude-paralelo-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: raiz) }
        try FileManager.default.createDirectory(at: raiz, withIntermediateDirectories: true)
        for arquivo in 0..<12 {
            // Mesmo message.id em todos os arquivos: a copia que vence depende da ordem de juncao.
            let linhas = (0..<5).map { posicao in
                let id = posicao == 0 ? "msg_compartilhada" : "msg_\(arquivo)_\(posicao)"
                let uso = #"{"input_tokens":\#(10 + arquivo),"output_tokens":\#(posicao + 1)}"#
                let mensagem = #"{"id":"\#(id)","model":"m","usage":\#(uso)}"#
                let envelope = #""timestamp":"2026-10-12T10:0\#(posicao):00Z","uuid":"u\#(arquivo)\#(posicao)""#
                return "{\(envelope),\"message\":\(mensagem)}"
            }
            try linhas.joined(separator: "\n").write(
                to: raiz.appendingPathComponent("s\(arquivo).jsonl"), atomically: true, encoding: .utf8)
        }
        let primeira = try ClaudeLoader.load(roots: [raiz])
        let segunda = try ClaudeLoader.load(roots: [raiz])
        #expect(!primeira.isEmpty)
        #expect(primeira.map(\.total) == segunda.map(\.total))
        #expect(primeira.map(\.sourceEventID) == segunda.map(\.sourceEventID))
    }
}
