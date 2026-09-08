import Foundation
import Testing
@testable import TokenGraphCore

extension SurfaceLoaderTests {
    private func qwenUsage(_ session: String, id: String, model: String = "modelo-api") -> [String: Any] {
        ["schemaVersion": 1, "id": id, "sessionId": session, "timestamp": stamp,
         "model": model, "inputTokens": 100, "outputTokens": 20, "cachedTokens": 40,
         "thoughtsTokens": 5, "totalTokens": 125]
    }

    private func qwenChat(_ session: String, id: String) -> [String: Any] {
        ["type": "assistant", "uuid": id, "sessionId": session, "timestamp": stamp,
         "model": "modelo-chat", "usageMetadata": ["promptTokenCount": 100,
         "candidatesTokenCount": 20, "cachedContentTokenCount": 40, "totalTokenCount": 125]]
    }

    @Test func qwenPrefereAPICompletaPorSessaoEPreservaHistorico() throws {
        try withRoot { root in
            var chat = qwenChat("nova", id: "chat")
            chat["timestamp"] = "2026-09-01T12:00:00.026Z"
            try write(
                [chat, qwenChat("antiga", id: "historico")],
                to: root.appendingPathComponent("projects/p/chats/chat.jsonl"))
            // Duas chamadas reais na mesma sessao, com IDs distintos, mesmo que
            // data/modelo/contadores sejam iguais. O chat nao cobre a auxiliar.
            try write([qwenUsage("nova", id: "api-1"), qwenUsage("nova", id: "api-2")],
                      to: root.appendingPathComponent("usage/token-usage-2026-09.jsonl"))
            let events = try QwenLoader.load(root: root)
            #expect(events.count == 3)
            #expect(events.reduce(0) { $0 + $1.total } == 375)
            #expect(events.filter { $0.model == "modelo-api" }.count == 2)
            #expect(events.filter { $0.model == "modelo-chat" }.count == 1)
            #expect(events.allSatisfy { $0.input == 100 && $0.output == 20 && $0.cache == 40 })
        }
    }

    @Test(arguments: [false, true])
    func qwenAPIZeroCobreSessaoSomenteComDataValida(dated: Bool) throws {
        try withRoot { root in
            var zero = qwenUsage("zero", id: "api-zero")
            for field in ["inputTokens", "outputTokens", "cachedTokens", "thoughtsTokens", "totalTokens"] {
                zero[field] = 0
            }
            if !dated { zero.removeValue(forKey: "timestamp") }
            try write([zero], to: root.appendingPathComponent("usage/token-usage-2026-09.jsonl"))
            try write([qwenChat("zero", id: "chat-zero"), qwenChat("historico", id: "chat-antigo")],
                      to: root.appendingPathComponent("projects/p/chats/chat.jsonl"))
            let events = try QwenLoader.load(root: root)
            #expect(events.count == (dated ? 1 : 2))
            #expect(events.reduce(0) { $0 + $1.total } == (dated ? 125 : 250))
            #expect(events.allSatisfy { $0.model == "modelo-chat" && $0.total > 0 })
        }
    }

    @Test(arguments: [true, false]) func qwenZeroContraditorioNaoSuprimeChat(inputPositive: Bool) throws {
        try withRoot { root in
            var invalid = qwenUsage("a", id: "zero-invalido")
            invalid["totalTokens"] = 0
            invalid["inputTokens"] = inputPositive ? 10 : 0
            invalid["outputTokens"] = inputPositive ? 0 : 10
            try write([invalid], to: root.appendingPathComponent("usage/token-usage-test.jsonl"))
            try write([qwenChat("a", id: "chat")], to: root.appendingPathComponent("projects/p/chats/chat.jsonl"))
            do {
                _ = try QwenLoader.load(root: root)
                Issue.record("TOTAL zero contraditorio foi aceito")
            } catch {
                #expect(error.localizedDescription.contains("TOTAL zero com IN/OUT positivos"))
            }
        }
    }

    @Test func qwenAPISemSessaoValidaFalhaComDiagnosticoMesmoComChat() throws {
        for session: Any? in [nil, "", " \n ", 123] {
            try withRoot { root in
                var invalid = qwenUsage("a", id: "invalido")
                invalid["sessionId"] = session
                let file = root.appendingPathComponent("usage/token-usage-2026-09.jsonl")
                try write([invalid], to: file)
                try write([qwenChat("a", id: "chat")], to: root.appendingPathComponent("projects/p/chats/chat.jsonl"))
                do {
                    _ = try QwenLoader.load(root: root)
                    Issue.record("Registro API sem sessao aceito sem aviso")
                } catch {
                    #expect(error.localizedDescription.contains("Qwen: registro API sem sessionId valido."))
                    #expect(error.localizedDescription.contains(file.lastPathComponent))
                }
            }
        }
    }

    @Test func qwenDeduplicaIDsSemMisturarSessoes() throws {
        try withRoot { root in
            let records = [qwenUsage("a", id: "id"), qwenUsage("b", id: "id")]
            try write(records, to: root.appendingPathComponent("usage/token-usage-2026-08.jsonl"))
            try write(records, to: root.appendingPathComponent("usage/token-usage-2026-09.jsonl"))
            let chat = qwenChat("c", id: "chat")
            try write([chat, chat], to: root.appendingPathComponent("projects/p/chats/one.jsonl"))
            try write([chat], to: root.appendingPathComponent("projects/p/chats/two.jsonl"))
            #expect(try QwenLoader.load(root: root).count == 3)
        }
    }

    @Test func qwenFonteSemDataOuSchemaValidoNaoEscondeChat() throws {
        try withRoot { root in
            var undated = qwenUsage("a", id: "sem-data")
            undated.removeValue(forKey: "timestamp")
            var unsupported = qwenUsage("a", id: "schema")
            unsupported["schemaVersion"] = 2
            try write([undated, unsupported], to: root.appendingPathComponent("usage/token-usage-2026-09.jsonl"))
            try write([qwenChat("a", id: "chat")], to: root.appendingPathComponent("projects/p/chats/chat.jsonl"))
            let events = try QwenLoader.load(root: root)
            #expect(events.count == 1)
            #expect(events.first?.model == "modelo-chat")
        }
    }

    @Test(arguments: [false, true])
    func qwenAPIParcialNaoSuprimeChatSilenciosamente(zero: Bool) throws {
        for reverse in [false, true] {
            try withRoot { root in
                var valid = qwenUsage("a", id: "valido")
                if zero {
                    for field in ["inputTokens", "outputTokens", "cachedTokens", "thoughtsTokens", "totalTokens"] {
                        valid[field] = 0
                    }
                }
                var undated = qwenUsage("a", id: "sem-data")
                undated.removeValue(forKey: "timestamp")
                try write(reverse ? [undated, valid] : [valid, undated],
                          to: root.appendingPathComponent("usage/token-usage-2026-09.jsonl"))
                try write([qwenChat("a", id: "chat-1"), qwenChat("a", id: "chat-2")],
                          to: root.appendingPathComponent("projects/p/chats/chat.jsonl"))
                do {
                    _ = try QwenLoader.load(root: root)
                    Issue.record("Cobertura API parcial aceita sem aviso")
                } catch {
                    #expect(error.localizedDescription.contains("cobertura API parcial"))
                }
            }
        }
    }

    @Test func qwenContadoresInvalidosFalhamMesmoComChat() throws {
        for field in ["inputTokens", "outputTokens", "totalTokens"] {
            try withRoot { root in
                var invalid = qwenUsage("a", id: "invalido")
                invalid[field] = -1
                try write([invalid], to: root.appendingPathComponent("usage/token-usage-2026-09.jsonl"))
                try write([qwenChat("a", id: "chat")], to: root.appendingPathComponent("projects/p/chats/chat.jsonl"))
                #expect(throws: (any Error).self) { try QwenLoader.load(root: root) }
            }
        }
    }

    @Test func qwenIgnoraArquivosAdministrativos() throws {
        try withRoot { root in
            try write([qwenUsage("a", id: "id")], to: root.appendingPathComponent("usage/config.jsonl"))
            try write([qwenChat("a", id: "id")], to: root.appendingPathComponent("projects/p/summary.jsonl"))
            #expect(try QwenLoader.load(root: root).isEmpty)
        }
    }

}

extension SurfaceLoaderTests {
}
