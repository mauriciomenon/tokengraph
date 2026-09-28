import Foundation
import Testing
@testable import TokenGraphCore

struct OpenCodexLoaderTests {
    @Test func arquivoAusenteDevolveListaVazia() throws {
        let missing = FileManager.default.temporaryDirectory
            .appendingPathComponent("tokengraph-ocx-\(UUID().uuidString)/usage.jsonl")
        #expect(try OpenCodexLoader.load(file: missing).isEmpty)
    }

    private struct Registro {
        var id = "r2"
        var stamp = 1_787_273_427_894
        var total = 100
        var status = "reported"
        var input = 60
        var output = 30
        var cached = 10
        var reasoning = 0

        var json: String {
            let usage = status == "reported"
                ? "\"usage\":{\"inputTokens\":\(input),\"outputTokens\":\(output),"
                    + "\"cachedInputTokens\":\(cached),\"reasoningOutputTokens\":\(reasoning)}"
                : "\"usage\":null"
            return "{\"requestId\":\"\(id)\",\"timestamp\":\(stamp),"
                + "\"provider\":\"zai\",\"model\":\"glm-5.3\",\"totalTokens\":\(total),"
                + "\"usageStatus\":\"\(status)\"," + usage + "}"
        }
    }

    @Test func usoPorRequestSomaCacheNoInERaciocinioNoOut() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("tokengraph-ocx-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appendingPathComponent("usage.jsonl")
        var pesado = Registro()
        pesado.id = "r1"
        pesado.stamp = 1_787_273_420_000
        pesado.total = 88_304
        pesado.input = 88_022
        pesado.output = 282
        pesado.cached = 704
        pesado.reasoning = 256
        var falho = Registro()
        falho.id = "r3"
        falho.stamp = 1_787_273_440_000
        falho.status = "failed"
        var duplicado = Registro()
        duplicado.id = "r1"
        duplicado.stamp = 1_787_273_450_000
        duplicado.total = 999
        duplicado.input = 500
        duplicado.output = 499
        let lines = [pesado.json, Registro().json, falho.json, duplicado.json]
            .joined(separator: "\n")
        try lines.write(to: file, atomically: true, encoding: .utf8)
        let events = try OpenCodexLoader.load(file: file)
        // r3 e failed (ignorado); r1 duplicado (dedup por requestId).
        #expect(events.count == 2)
        let first = events[0]
        #expect(first.model == "glm-5.3")
        #expect(first.input == 88_726)
        #expect(first.output == 538)
        #expect(first.cache == 704)
        #expect(first.date == Date(timeIntervalSince1970: 1_787_273_420.0))
        let second = events[1]
        #expect(second.input == 70)
        #expect(second.output == 30)
    }
}
