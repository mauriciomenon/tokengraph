import Foundation
import Testing
@testable import TokenGraphCore

/// Campos tecnicos fora do padrao de cada ferramenta entram no registro
/// original, sem texto de conversa e sem derrubar a leitura por tamanho.
struct CaptureContextTests {
    private func contexto(_ metadata: UsageMetadata) throws -> [String: Any] {
        let bruto = try #require(metadata.sourceUsageJSON)
        let raiz = try #require(JSONValue.object(JSONValue.parse(Data(bruto.utf8))))
        return JSONValue.object(raiz["recordMetadata"]) ?? [:]
    }

    @Test func camposDaMensagemEntramSemOConteudo() throws {
        let registro: [String: Any] = [
            "type": "message", "purpose": "main",
            "message": ["role": "assistant", "content": "texto privado", "ttft": 830, "duration": 4200,
                        "stopReason": "stop", "isError": false, "errorStatus": 429, "model": "glm"]
        ]
        let metadata = try UsageMetadataCapture.capture(usage: ["input": 10], record: registro, model: "glm")
        let campos = try contexto(metadata)
        #expect(campos["ttft"] as? Int == 830)
        #expect(campos["duration"] as? Int == 4200)
        #expect(JSONValue.string(campos["stopReason"]) == "stop")
        #expect(JSONValue.string(campos["purpose"]) == "main")
        #expect(campos["content"] == nil)
        #expect(metadata.sourceUsageJSON?.contains("texto privado") == false)
    }

    @Test func contextoGrandeDemaisPerdeOsMaioresCamposSemFalhar() throws {
        let enorme = String(repeating: "x", count: UsageMetadataCapture.rawUsageLimit + 10)
        let registro: [String: Any] = ["routeDecision": ["trace": enorme], "terminalStatus": "ok"]
        let metadata = try UsageMetadataCapture.capture(usage: ["input_tokens": 10], record: registro, model: "m")
        let bruto = try #require(metadata.sourceUsageJSON)
        #expect(bruto.count <= UsageMetadataCapture.rawUsageLimit)
        #expect(bruto.contains("\"recordMetadataTruncated\":true"))
        let campos = try contexto(metadata)
        #expect(campos["routeDecision"] == nil)
        #expect(JSONValue.string(campos["terminalStatus"]) == "ok")
        #expect(bruto.contains("input_tokens"))
    }

    @Test func colunasNovasDosCamposDeAgenteEErro() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("tg-ctx-\(UUID())")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let archive = root.appendingPathComponent("usage.sqlite3")
        var evento = TokenEvent(date: Date(timeIntervalSince1970: 1_790_000_000), tool: .qwen, model: "m",
                                input: 10, output: 2, total: 12, sourceEventID: "q1")
        evento.metadata = try UsageMetadataCapture.capture(
            usage: ["input": 10],
            record: ["agentName": "revisor", "contextWindowSize": 1_000_000,
                     "message": ["isError": true, "errorStatus": 500, "ttft": 90]],
            model: "m")
        try UsageArchive.save(UsageSnapshot(savedAt: Date(), stamps: [:], events: [evento]), at: archive)
        let linha = try #require(try SQLite.query(archive, sql: """
            SELECT agent_name,context_window,is_error,api_error_status,ttft_ms FROM usage_events
            """).first)
        #expect(linha["agent_name"] == "revisor")
        #expect(linha["context_window"] == "1000000")
        #expect(linha["is_error"] == "1")
        #expect(linha["api_error_status"] == "500")
        #expect(linha["ttft_ms"].flatMap(Double.init) == 90)
    }
}
