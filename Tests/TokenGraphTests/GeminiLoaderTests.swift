import Foundation
import Testing
@testable import TokenGraphCore

struct GeminiLoaderTests {
    @Test func consumoExigeDataEZeroNaoExige() throws {
        for date: Any? in [nil, "data-invalida", 1e30] {
            var message: [String: Any] = ["type": "gemini", "tokens": ["input": 100, "output": 20]]
            message["timestamp"] = date
            #expect(throws: LoaderError.self) { try GeminiLoader.event(message) }
        }
        #expect(try GeminiLoader.event(["type": "gemini", "tokens": ["total": 0]]) == nil)
    }

    @Test func mensagensSemIDNaMesmaDataNaoColidem() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(
            "gemini-tests-\(UUID().uuidString)")
        let root = directory.appendingPathComponent("tmp")
        let chats = root.appendingPathComponent("project/chats")
        try FileManager.default.createDirectory(at: chats, withIntermediateDirectories: true)
        defer {
            do { try FileManager.default.removeItem(at: directory) } catch {
                Issue.record(error, "Falha ao remover fixture Gemini.")
            }
        }
        let message: [String: Any] = ["type": "gemini", "timestamp": "2026-09-01T12:00:00Z", "tokens": ["input": 10]]
        var identified = message
        identified["id"] = "0"
        let object: [String: Any] = ["sessionId": "s", "messages": [message, message, identified, identified]]
        let data = try JSONSerialization.data(withJSONObject: object)
        try data.write(to: chats.appendingPathComponent("session-a.json"))
        try data.write(to: chats.appendingPathComponent("session-copy.json"))
        let events = try GeminiLoader.load(root: root)
        #expect(events.count == 3)
        #expect(events.reduce(0) { $0 + $1.total } == 30)
    }

    @Test func cacheInclusivoERaciocinioSemDuplicarEntradaOuToolUse() throws {
        let message: [String: Any] = [
            "type": "gemini", "timestamp": "2026-09-01T12:00:00Z", "model": "gemini-test",
            "tokens": ["input": 100, "output": 20, "thoughts": 10, "cached": 80, "tool": 5, "total": 130]
        ]
        let event = try #require(try GeminiLoader.event(message))
        #expect(event.input == 100)
        #expect(event.output == 30)
        #expect(event.cache == 80)
        #expect(event.total == 130)
    }

    @Test func totalAusenteDerivadoETotalExplicitoPreservado() throws {
        for total: Any in [NSNull(), 135] {
            let message: [String: Any] = [
                "type": "gemini", "timestamp": "2026-09-01T12:00:00Z",
                "tokens": ["input": 100, "output": 20, "thoughts": 10, "cached": 80, "total": total]
            ]
            let event = try #require(try GeminiLoader.event(message))
            #expect(event.total == (total is NSNull ? 130 : 135))
        }
    }
}
