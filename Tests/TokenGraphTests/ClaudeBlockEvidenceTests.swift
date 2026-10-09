import Foundation
import Testing

@testable import TokenGraphCore

struct ClaudeBlockEvidenceTests {
    @Test func blocosDaRespostaContamUmaVezEPreservamHorarios() throws {
        let first = block(index: 0, timestamp: "2026-09-01T12:00:59.800Z")
        let last = block(index: 1, timestamp: "2026-09-01T12:01:00.900Z")
        let events = try load([first, last, last])
        let event = try #require(events.first)
        #expect(events.count == 1 && event.input == 100 && event.output == 20 && event.total == 120)
        #expect(event.date == JSONValue.date("2026-09-01T12:01:00.900Z"))
        #expect(event.metadata?.timePrecision == "segment" && event.metadata?.eventDateField == "timestamp")
        let raw = try metadataObject(event.metadata?.rawUsageJSON)
        let context = try #require(raw["recordMetadata"] as? [String: Any])
        let blocks = try #require(context["claudeBlocks"] as? [[String: Any]])
        #expect(blocks.count == 2)
        #expect(blocks[0]["timestamp"] as? String == "2026-09-01T12:00:59.800Z")
        #expect(blocks[1]["timestamp"] as? String == "2026-09-01T12:01:00.900Z")
        #expect(blocks[0]["uuid"] as? String == "envelope-0")
        #expect(blocks[1]["uuid"] as? String == "envelope-1")
        let timestamps = try metadataObject(event.metadata?.sourceTimestampsJSON)
        #expect((timestamps["claudeBlocks"] as? [[String: Any]])?.count == 2)
        #expect(timestamps["timestamp"] as? String == "2026-09-01T12:01:00.900Z")
        let source = try metadataObject(event.metadata?.sourceUsageJSON)
        let sourceContext = try #require(source["recordMetadata"] as? [String: Any])
        #expect(sourceContext["timestamp"] as? String == "2026-09-01T12:01:00.900Z")
        #expect(sourceContext["claudeBlocks"] == nil)
        #expect(sourceContext["uuid"] as? String == "envelope-1")
    }

    @Test func duracoesPertencemAosBlocosThinkingSemInventarDuracaoDaResposta() throws {
        let first = block(index: 0, duration: 3735)
        let second = block(index: 1, timestamp: "2026-09-01T12:00:00.003Z", duration: 1)
        let last = block(index: 2, timestamp: "2026-09-01T12:00:02.618Z")
        let event = try #require(try load([first, second, last]).first)
        #expect(event.metadata?.durationMilliseconds == nil)
        let raw = try metadataObject(event.metadata?.rawUsageJSON)
        let context = try #require(raw["recordMetadata"] as? [String: Any])
        let blocks = try #require(context["claudeBlocks"] as? [[String: Any]])
        #expect(blocks[0]["thinkingDurationMs"] as? Double == 3735)
        #expect(blocks[1]["thinkingDurationMs"] as? Double == 1)
        #expect(blocks[2]["thinkingDurationMs"] == nil)
        let source = try metadataObject(event.metadata?.sourceUsageJSON)
        #expect((source["recordMetadata"] as? [String: Any])?["thinkingDurationMs"] == nil)
    }

    /// O caso real que apagava todo o Claude: uso divergente entre blocos da mesma
    /// resposta. A leitura continua e a resposta conta uma vez, com o uso maior.
    @Test func usoDivergenteEntreBlocosContaUmaVezSemFalhar() throws {
        let first = block(index: 0)
        var second = block(index: 1, timestamp: "2026-09-01T12:00:01Z")
        var message = try #require(second["message"] as? [String: Any])
        var usage = try #require(message["usage"] as? [String: Any])
        usage["output_tokens"] = 21
        message["usage"] = usage
        second["message"] = message
        let eventos = try load([first, second])
        #expect(eventos.count == 1)
        let unico = try load([first])
        #expect((eventos.first?.total ?? 0) >= (unico.first?.total ?? 0))
    }

    @Test(arguments: ["sameIndexDate", "model", "request", "session", "tokens", "nestedUsage",
                      "missingRequest", "missingSession", "missingIndex", "gap"])
    func blocosSemCorrespondenciaComprovadaFalham(_ change: String) throws {
        let first = block(index: 0)
        var second = block(index: 1, timestamp: "2026-09-01T12:00:01Z")
        var message = try #require(second["message"] as? [String: Any])
        var usage = try #require(message["usage"] as? [String: Any])
        switch change {
        case "sameIndexDate": second["apiBlockIndex"] = 0
        case "model": message["model"] = "outro"
        case "request": second["requestId"] = "outro"
        case "session": second["sessionId"] = "outro"
        case "tokens": usage["output_tokens"] = 21
        case "nestedUsage": usage["futureDetails"] = ["counter": 2]
        case "missingRequest": second.removeValue(forKey: "requestId")
        case "missingSession": second.removeValue(forKey: "sessionId")
        case "missingIndex": second.removeValue(forKey: "apiBlockIndex")
        default: second["apiBlockIndex"] = 2
        }
        message["usage"] = usage; second["message"] = message
        // Divergencia nao derruba a leitura inteira e nunca conta a resposta duas vezes.
        #expect(((try? load([first, second]))?.count ?? 1) == 1)
    }

    @Test func horariosDosBlocosForaDaOrdemFalham() throws {
        let first = block(index: 0)
        let second = block(index: 1, timestamp: "2026-09-01T11:59:59Z")
        #expect(try load([first, second]).count == 1)
    }

    @Test func envelopeDivergenteDoMesmoBlocoNaoEPerdido() throws {
        let first = block(index: 0)
        var second = first
        second["uuid"] = "envelope-divergente"
        #expect(try load([first, second]).count == 1)
    }

    @Test func uuidAusenteNaoImpedeConservarIdentidadeConhecidaDoMesmoBloco() throws {
        var first = block(index: 0)
        first.removeValue(forKey: "uuid")
        let second = block(index: 0)
        let event = try #require(try load([first, second]).first)
        let raw = try metadataObject(event.metadata?.rawUsageJSON)
        let context = try #require(raw["recordMetadata"] as? [String: Any])
        #expect((context["claudeBlocks"] as? [[String: Any]])?.first?["uuid"] as? String == "envelope-0")
    }

    @Test func blocoUnicoDeclaraHorarioDeSegmento() throws {
        let event = try #require(try load([block(index: 0)]).first)
        #expect(event.metadata?.timePrecision == "segment")
        let raw = try metadataObject(event.metadata?.rawUsageJSON)
        let context = try #require(raw["recordMetadata"] as? [String: Any])
        #expect((context["claudeBlocks"] as? [[String: Any]])?.count == 1)
    }

    @Test func registrosLegadosSemIndiceMantemComparacaoEstritaDeDatas() throws {
        var first = block(index: 0)
        first.removeValue(forKey: "apiBlockIndex")
        let identical = try load([first, first])
        #expect(identical.count == 1 && identical.first?.metadata?.timePrecision == "event")
        var different = first
        different["timestamp"] = "2026-09-01T12:00:01Z"
        #expect(try load([first, different]).count == 1)
    }

    @Test(arguments: ["null", "boolean", "negative", "fraction"])
    func indicePresenteInvalidoNaoViraBlocoZero(_ kind: String) throws {
        var record = block(index: 0)
        let values: [String: Any] = ["null": NSNull(), "boolean": true, "negative": -1, "fraction": 1.5]
        record["apiBlockIndex"] = values[kind]
        #expect(throws: LoaderError.self) { _ = try load([record]) }
    }

    @Test func requestAusenteNosDoisBlocosNaoEInventado() throws {
        var first = block(index: 0)
        var second = block(index: 1, timestamp: "2026-09-01T12:00:01Z")
        first.removeValue(forKey: "requestId")
        second.removeValue(forKey: "requestId")
        let event = try #require(try load([first, second]).first)
        #expect(event.metadata?.requestID == nil && event.metadata?.timePrecision == "segment")
    }

    @Test func indicesEmArquivosDiferentesNaoProvamBlocosDaMesmaResposta() throws {
        #expect(try load([block(index: 0)], otherFile: [block(index: 1, timestamp: "2026-09-01T12:00:01Z")]).count == 1)
    }

    @Test(arguments: ["sessionId", "requestId", "missingRequest", "missingSession"])
    func mesmoIndiceExigeContextoDaMesmaResposta(_ change: String) throws {
        let first = block(index: 0)
        var other = first
        if change == "missingRequest" {
            other.removeValue(forKey: "requestId")
        } else if change == "missingSession" {
            other.removeValue(forKey: "sessionId")
        } else {
            other[change] = "outro"
        }
        #expect(try load([first, other]).count == 1)
    }

    @Test func mesmoIndiceEmOutraFonteNaoEEnriquecimento() throws {
        #expect(try load([block(index: 0)], otherFile: [block(index: 0)]).count == 1)
    }

    @Test func evidenciaAgregadaDosBlocosRespeitaLimiteDeCaptura() throws {
        let records = (0..<800).map { index in
            var record = block(index: index)
            record["uuid"] = "\(index)-" + String(repeating: "a", count: 120)
            return record
        }
        // Resposta acima do limite de captura entra uma vez, sem derrubar a leitura.
        #expect(try load(records).count == 1)
    }

    private func block(index: Int, timestamp: String = "2026-09-01T12:00:00Z",
                       duration: Int? = nil) -> [String: Any] {
        var object: [String: Any] = [
            "type": "assistant", "apiBlockIndex": index, "timestamp": timestamp, "uuid": "envelope-\(index)",
            "sessionId": "sessao", "requestId": "request", "effort": "low",
            "message": ["id": "resposta", "model": "modelo", "stop_reason": "tool_use",
                        "content": [["type": "text", "text": "privado"]],
                        "usage": ["input_tokens": 60, "output_tokens": 20,
                                  "cache_read_input_tokens": 30, "cache_creation_input_tokens": 10,
                                  "futureDetails": ["counter": 1]]]
        ]
        if let duration { object["thinkingDurationMs"] = duration }
        return object
    }

    private func metadataObject(_ raw: String?) throws -> [String: Any] {
        let data = Data(try #require(raw).utf8)
        return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    private func load(_ records: [[String: Any]], otherFile: [[String: Any]] = []) throws -> [TokenEvent] {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("tg-claude-blocks-\(UUID())")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { do { try FileManager.default.removeItem(at: root) } catch { Issue.record(error) } }
        for (index, items) in [records, otherFile].enumerated() where !items.isEmpty {
            let lines = try items.map { try JSONSerialization.data(withJSONObject: $0, options: [.sortedKeys]) }
            var data = Data()
            for line in lines { data.append(line); data.append(0x0a) }
            try data.write(to: root.appendingPathComponent("\(index).jsonl"))
        }
        return try ClaudeLoader.load(roots: [root])
    }
}
