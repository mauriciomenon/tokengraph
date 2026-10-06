import Foundation
import Testing

@testable import TokenGraphCore

struct SourceIdentityValidationTests {
    @Test func usoInlineConservaCacheReasoningEDetalhesSemCapturarTexto() throws {
        let loaded = try TokenExtractor.checkedEvent(tool: .qwen, object: [
            "timestamp": "2026-09-01T12:00:00Z", "inputTokens": 100, "outputTokens": 20,
            "totalTokens": 120, "cachedTokens": 40, "thoughtsTokens": 7, "content": "privado"
        ])
        let event = try #require(loaded)
        #expect(event.cache == 40 && event.metadata?.cacheReadTokens == 40)
        #expect(event.metadata?.reasoningTokens == 7)
        #expect(event.metadata?.sourceUsageJSON?.contains("cachedTokens") == true)
        #expect(event.metadata?.sourceUsageJSON?.contains("thoughtsTokens") == true)
        #expect(event.metadata?.sourceUsageJSON?.contains("privado") == false)
    }
    @Test func capturaNaoInventaMoedaEConservaSomenteEvidenciaTecnica() throws {
        let metadata = try UsageMetadataCapture.capture(
            usage: ["input": 10, "actual_cost_usd": 1,
                    "future_counter": 4, "nested": ["apiKey": "privado", "access_token": "privado",
                                                    "credentials": ["secret": "privado"]]],
            record: ["cost": "2"])
        #expect(metadata.cost == "2" && metadata.currency == nil)
        #expect(metadata.sourceUsageJSON?.contains("privado") == false)
        #expect(metadata.sourceUsageJSON?.contains("future_counter") == true)
    }
    @Test(arguments: ["date", "qualified", "fallback", "session", "reasoning", "cacheRead"])
    func copiaIdentificadaDivergenteNaoPodeSerDescartada(_ field: String) throws {
        var original = TokenEvent(date: Date(timeIntervalSince1970: 1_700_000_000), tool: .omp,
                                  model: "modelo", input: 10, output: 2, total: 12, sourceEventID: "resposta")
        original.metadata = UsageMetadata()
        original.metadata?.timePrecision = "event"
        original.metadata?.sessionID = "s"
        original.metadata?.reasoningTokens = 1
        original.metadata?.cacheReadTokens = 1
        original.qualifiedModel = "provider/modelo"
        original.modelFallback = false
        var different = original
        switch field {
        case "date": different.date = original.date.addingTimeInterval(60)
        case "qualified": different.qualifiedModel = "provider/outro"
        case "fallback": different.modelFallback = true
        case "reasoning": different.metadata?.reasoningTokens = 2
        case "cacheRead": different.metadata?.cacheReadTokens = 2
        default: different.metadata?.sessionID = "outra"
        }
        #expect(throws: LoaderError.self) { _ = try ExtraJSONLLoader.uniqueEvents([original, different]) }
    }

    @Test func geminiNaoIgnoraConsumoDivergenteNaMesmaIdentidade() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("tg-gemini-identity-\(UUID())")
        let chats = root.appendingPathComponent("tmp/project/chats")
        try FileManager.default.createDirectory(at: chats, withIntermediateDirectories: true)
        defer { do { try FileManager.default.removeItem(at: root) } catch { Issue.record(error) } }
        var message: [String: Any] = ["id": "r", "type": "gemini", "timestamp": "2026-09-01T12:00:00Z",
                                    "tokens": ["input": 10, "output": 2]]
        let original = message
        message["tokens"] = ["input": 100, "output": 2]
        let data = try JSONSerialization.data(withJSONObject: ["sessionId": "s", "messages": [original, message]])
        try data.write(to: chats.appendingPathComponent("session-test.json"))
        #expect(throws: LoaderError.self) { _ = try GeminiLoader.load(root: root) }
    }

    @Test func usoDaFonteNaoESubstituidoPorJsonMesclado() throws {
        let old = try UsageMetadataCapture.capture(usage: ["input": 10, "obsolete": 5, "future": NSNull()])
        let new = try UsageMetadataCapture.capture(usage: ["input": 11, "future": NSNull()])
        let merged = try #require(try UsageMetadataCapture.preservingMetadata(old, current: new))
        #expect(merged.sourceUsageJSON == new.sourceUsageJSON)
        #expect(merged.rawUsageJSON?.contains("obsolete") == true)
        #expect(merged.sourceUsageJSON?.contains("obsolete") == false)
        #expect(merged.sourceUsageJSON?.contains("null") == true)
    }

    @Test func identidadeGlobalNaoAutorizaRequestDivergente() throws {
        var first = TokenEvent(date: Date(), tool: .codex, model: "modelo", input: 10,
                               output: 2, total: 12, sourceEventID: "r")
        first.metadata = UsageMetadata()
        first.metadata?.requestID = "a"
        var second = first
        second.metadata?.requestID = "b"
        #expect(throws: LoaderError.self) { try UsageIdentity.validateCopies(first, second) }
    }
}
