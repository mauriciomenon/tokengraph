import Foundation
import Testing
@testable import TokenGraphCore

extension SurfaceLoaderTests {
    @Test(arguments: ["data", "modelo", "tokens"], [false, true])
    func qwenCopiasDivergentesInterrompemImportacao(campo: String, chat: Bool) throws {
        try withRoot { root in
            let first = chat ? qwenChat("sessao", id: "id") : qwenUsage("sessao", id: "id")
            var second = first
            switch campo {
            case "data": second["timestamp"] = "2026-09-01T12:01:00Z"
            case "modelo": second["model"] = "modelo-diferente"
            default:
                if chat {
                    var usage = try #require(second["usageMetadata"] as? [String: Any])
                    usage["promptTokenCount"] = 101
                    second["usageMetadata"] = usage
                } else { second["inputTokens"] = 101 }
            }
            let path = chat ? "projects/p/chats" : "usage"
            let prefix = chat ? "chat" : "token-usage"
            try write([first], to: root.appendingPathComponent("\(path)/\(prefix)-a.jsonl"))
            try write([second], to: root.appendingPathComponent("\(path)/\(prefix)-b.jsonl"))
            #expect(throws: (any Error).self) { try QwenLoader.load(root: root) }
        }
    }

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

    @Test func qwenFontePositivaSemDataInterrompeAntesDeSuprimirChat() throws {
        try withRoot { root in
            var undated = qwenUsage("a", id: "sem-data")
            undated.removeValue(forKey: "timestamp")
            var unsupported = qwenUsage("a", id: "schema")
            unsupported["schemaVersion"] = 2
            try write([undated, unsupported], to: root.appendingPathComponent("usage/token-usage-2026-09.jsonl"))
            try write([qwenChat("a", id: "chat")], to: root.appendingPathComponent("projects/p/chats/chat.jsonl"))
            #expect(throws: LoaderError.self) { try QwenLoader.load(root: root) }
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
                    #expect(error.localizedDescription.contains("sem data valida"))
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

    @Test func qwenRegistroDeSessaoCobreSessaoSemAPIESuprimeChat() throws {
        try withRoot { root in
            // Sessao coberta pelo registro agregado e sessao so no chat.
            let record: [String: Any] = [
                "version": 1, "sessionId": "rec", "timestamp": 1_790_385_864_383,
                "models": [
                    "glm-5.3": ["requests": 3, "inputTokens": 3_145_216, "outputTokens": 22_172,
                                "cachedTokens": 3_038_720, "thoughtsTokens": 0, "totalTokens": 3_167_388]
                ]
            ]
            try write([record], to: root.appendingPathComponent("usage_record.jsonl"))
            try write([qwenChat("rec", id: "chat-rec"), qwenChat("so-chat", id: "chat-solo")],
                      to: root.appendingPathComponent("projects/p/chats/chat.jsonl"))
            let events = try QwenLoader.load(root: root)
            #expect(events.count == 2)
            let aggregate = events.first { $0.model == "glm-5.3" }
            #expect(aggregate?.input == 3_145_216)
            #expect(aggregate?.output == 22_172)
            #expect(aggregate?.cache == 3_038_720)
            #expect(aggregate?.total == 3_167_388)
            // O chat da sessao coberta pelo registro fica de fora.
            #expect(events.filter { $0.model == "modelo-chat" }.count == 1)
        }
    }

    @Test func qwenRegistroDeOutroModeloPermaneceComAPI() throws {
        try withRoot { root in
            let record: [String: Any] = [
                "version": 1, "sessionId": "ambas", "timestamp": 1_790_385_864_383,
                "models": ["glm-5.3": ["inputTokens": 10, "outputTokens": 2,
                                        "cachedTokens": 0, "thoughtsTokens": 0, "totalTokens": 12]]
            ]
            try write([record], to: root.appendingPathComponent("usage_record.jsonl"))
            try write([qwenUsage("ambas", id: "api-1")],
                      to: root.appendingPathComponent("usage/token-usage-2026-09.jsonl"))
            let events = try QwenLoader.load(root: root)
            #expect(events.count == 2)
            #expect(Set(events.map(\.model)) == ["modelo-api", "glm-5.3"])
            #expect(events.reduce(0) { $0 + $1.total } == 137)
        }
    }

    /// Sessao retomada: o Qwen grava um registro por execucao e, ao retomar,
    /// reconstroi as metricas so com a conversa. O extra de cada execucao
    /// (chamadas fora da conversa) soma; antes o ultimo registro trocava o
    /// anterior e o total da sessao caia. Linha repetida nao conta de novo.
    @Test func qwenSessaoRetomadaSomaORestoDeCadaExecucao() throws {
        try withRoot { root in
            try write([qwenUsage("retomada", id: "api-1", model: "glm-5.3")],
                      to: root.appendingPathComponent("usage/token-usage-2026-09.jsonl"))
            func registro(_ timestamp: Int, input: Int, output: Int) -> [String: Any] {
                ["version": 1, "sessionId": "retomada", "timestamp": timestamp,
                 "models": ["glm-5.3": ["inputTokens": input, "outputTokens": output,
                                        "cachedTokens": 40, "thoughtsTokens": 0, "totalTokens": input + output]]]
            }
            try write(
                [registro(1_788_264_300_000, input: 180, output: 25),
                 registro(1_788_278_400_000, input: 130, output: 20),
                 registro(1_788_278_400_000, input: 130, output: 20)],
                to: root.appendingPathComponent("usage_record.jsonl"))
            let events = try QwenLoader.load(root: root)
            // Chamada registrada 125 + extra da 1a execucao (205 - 125) + extra da 2a (150 - 125).
            #expect(events.reduce(0) { $0 + $1.total } == 230)
            #expect(events.filter { $0.metadata?.timePrecision == "session" }.map(\.total).sorted() == [25, 80])
        }
    }

    @Test func qwenRegistroComTotalDivergenteFalhaAlto() throws {
        try withRoot { root in
            let record: [String: Any] = [
                "version": 1, "sessionId": "quebrada", "timestamp": 1_790_385_864_383,
                "models": ["glm-5.3": ["inputTokens": 10, "outputTokens": 2,
                                        "cachedTokens": 0, "thoughtsTokens": 3, "totalTokens": 99]]
            ]
            try write([record], to: root.appendingPathComponent("usage_record.jsonl"))
            #expect(throws: (any Error).self) { try QwenLoader.load(root: root) }
        }
    }

}

extension SurfaceLoaderTests {
}
