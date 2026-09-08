import Foundation
import Testing
@testable import TokenGraphCore

struct SurfaceLoaderTests {
    private let stamp = "2026-09-01T12:00:00Z"

    private func withRoot(_ body: (URL) throws -> Void) throws {
        let base = FileManager.default.temporaryDirectory.appendingPathComponent("tokengraph-surface-\(UUID())")
        let root = base.appendingPathComponent("sessions")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer {
            do { try FileManager.default.removeItem(at: base) } catch { Issue.record(error) }
        }
        try body(root)
    }

    private func write(_ objects: [[String: Any]], to file: URL) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        var data = Data()
        for object in objects {
            data.append(try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]))
            data.append(0x0A)
        }
        try data.write(to: file)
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

    private func grokUpdate(_ prompt: String, usage: [String: Any], timestamp: String? = nil) -> [String: Any] {
        ["method": "_x.ai/session/update", "timestamp": timestamp ?? stamp,
         "params": ["sessionId": "sessao", "update": ["sessionUpdate": "turn_completed",
         "prompt_id": prompt, "usage": usage]]]
    }

    private func grokUsage(_ input: Int, _ output: Int, cache: Int = 0) -> [String: Any] {
        ["inputTokens": input, "outputTokens": output, "totalTokens": input + output,
         "cachedReadTokens": cache, "cacheCreationTokens": 0]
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

    @Test func qwenAPIParcialNaoSuprimeChatSilenciosamente() throws {
        for reverse in [false, true] {
            try withRoot { root in
                let valid = qwenUsage("a", id: "valido")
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
    @Test func grokContaSnapshotPorPromptSemSubtrairPromptsDistintos() throws {
        try withRoot { root in
            let updates = [
                grokUpdate("p1", usage: grokUsage(100, 20)),
                grokUpdate("p1", usage: grokUsage(200, 40), timestamp: "2026-09-02T12:00:00Z"),
                grokUpdate("p2", usage: grokUsage(10, 2), timestamp: "2026-09-03T12:00:00Z")
            ]
            try write(updates, to: root.appendingPathComponent("s/updates.jsonl"))
            // Copia antiga nao substitui revisao datada mais nova do mesmo ID.
            try write([updates[0]], to: root.appendingPathComponent("z/updates.jsonl"))
            let events = try GrokLoader.load(root: root)
            #expect(events.count == 2)
            #expect(events.map(\.total) == [240, 12])
            #expect(
                events.map(\.date) == [JSONValue.date("2026-09-02T12:00:00Z")!, JSONValue.date("2026-09-03T12:00:00Z")!]
            )
        }
    }

    @Test func grokModelosReconciliamSemSomarCacheOuRaciocinioNovamente() throws {
        var usage = grokUsage(300, 30, cache: 150)
        usage["reasoningTokens"] = 10
        usage["modelUsage"] = ["a": grokUsage(100, 10, cache: 50),
                               "b": grokUsage(200, 20, cache: 100), "zero": grokUsage(0, 0)]
        let date = try #require(JSONValue.date(stamp))
        let events = try GrokLoader.events(usage: usage, date: date)
        #expect(events.map(\.model) == ["a", "b"])
        #expect(events.reduce(0) { $0 + $1.total } == 330)
        #expect(events.reduce(0) { $0 + $1.input } == 300)
        #expect(events.reduce(0) { $0 + $1.output } == 30)
        #expect(events.reduce(0) { $0 + $1.cache } == 150)
        #expect(events.allSatisfy { $0.date == date })
    }

    @Test func grokBreakdownIncompletoPreservaTotalSemInventarModelo() throws {
        for models: Any in [["a": grokUsage(10, 2)], ["a": ["inputTokens": -1]],
                            ["a": grokUsage(Int.max, 0), "b": grokUsage(Int.max, 0)], [:] as [String: Any]] {
            var usage = grokUsage(100, 20)
            usage["modelUsage"] = models
            let events = try GrokLoader.events(usage: usage, date: #require(JSONValue.date(stamp)))
            #expect(events.count == 1)
            #expect(events.first?.model == "")
            #expect(events.first?.total == 120)
        }
    }

    @Test func grokIgnoraContextoESnapshotSemDataPreservaDatado() throws {
        try withRoot { root in
            let valid = grokUpdate("p", usage: grokUsage(100, 20))
            var undated = grokUpdate("p", usage: grokUsage(200, 40))
            undated.removeValue(forKey: "timestamp")
            let context: [String: Any] = ["timestamp": stamp, "params": ["_meta": ["totalTokens": 9000]]]
            try write([valid, undated, context], to: root.appendingPathComponent("s/updates.jsonl"))
            try write([valid], to: root.appendingPathComponent("s/summary.jsonl"))
            let events = try GrokLoader.load(root: root)
            #expect(events.count == 1)
            #expect(events.first?.total == 120)
        }
    }

    @Test func grokZeroNaoCriaEventoEContagemInvalidaFalha() throws {
        let date = try #require(JSONValue.date(stamp))
        #expect(try GrokLoader.events(usage: grokUsage(0, 0), date: date).isEmpty)
        #expect(throws: (any Error).self) { try GrokLoader.events(usage: grokUsage(-1, 10), date: date) }
        #expect(throws: (any Error).self) { try GrokLoader.events(usage: grokUsage(1, 10, cache: 5), date: date) }
    }

    @Test func genericRejeitaTotalAdministrativoSemOcultarFilhos() throws {
        let value: [String: Any] = ["total": 42, "timestamp": stamp, "model": "pai", "messages": [
            ["usage": ["input_tokens": 10, "output_tokens": 2]],
            ["timestamp": "2026-09-02T12:00:00Z", "model": "filho", "usage": ["input_tokens": 20]]
        ]]
        #expect(ExtraJSONLLoader.eventsFromValue(["total": 42, "timestamp": stamp], tool: .kimi).isEmpty)
        let events = ExtraJSONLLoader.eventsFromValue(value, tool: .omp)
        #expect(events.map(\.total) == [12, 20])
        #expect(events.map(\.model) == ["pai", "filho"])
        #expect(events.first?.date == JSONValue.date(stamp))
        #expect(events.last?.date == JSONValue.date("2026-09-02T12:00:00Z"))
    }

    @Test func genericMantemOMPReadWriteEHerdaModeloDaMensagem() throws {
        let value: [String: Any] = ["timestamp": stamp, "model": "pai", "message": [
            "model": "omp", "usage": ["input": 10, "output": 2, "cacheRead": 30, "cacheWrite": 4]
        ]]
        let event = try #require(ExtraJSONLLoader.eventsFromValue(value, tool: .omp).first)
        #expect(event.input == 44 && event.output == 2 && event.cache == 34 && event.total == 46)
        #expect(event.model == "omp")
        let cacheOnly = ExtraJSONLLoader.eventsFromValue(["timestamp": stamp, "cacheRead": 4], tool: .omp)
        #expect(cacheOnly.first?.total == 4)
    }

    @Test func genericSemMtimeReportaCarenciaEPreservaFilhosDatados() throws {
        try withRoot { root in
            for suffix in ["json", "jsonl"] {
                let file = root.appendingPathComponent("events.\(suffix)")
                let objects: [[String: Any]] = [
                    ["message": ["usage": ["input": 7]]],
                    ["usage": ["input": 99], "messages": [["timestamp": stamp, "usage": ["input": 11]]]]
                ]
                if suffix == "json" {
                    try JSONSerialization.data(withJSONObject: objects).write(to: file)
                } else { try write(objects, to: file) }
                var events: [TokenEvent] = []
                var undated = 0
                try ExtraJSONLLoader.collect(file: file, tool: .omp, into: &events, onUndated: { undated += 1 })
                #expect(events.map(\.total) == [11])
                #expect(events.first?.date == JSONValue.date(stamp))
                #expect(undated == 2)
            }
        }
    }

    @Test func loadersPropagamJSONInvalidoSemConteudoPrivado() throws {
        try withRoot { root in
            let file = root.appendingPathComponent("usage/token-usage-2026-09.jsonl")
            try write([], to: file)
            try Data("{conteudo-privado".utf8).write(to: file)
            do {
                _ = try QwenLoader.load(root: root)
                Issue.record("JSON invalido foi aceito")
            } catch {
                #expect(!error.localizedDescription.contains("conteudo-privado"))
            }
            let grok = root.appendingPathComponent("s/updates.jsonl")
            try write([], to: grok)
            try Data("{invalido".utf8).write(to: grok)
            #expect(throws: (any Error).self) { try GrokLoader.load(root: root) }
        }
    }

    @Test func datasAbsurdasNaoEntramNosPeriodosNemOcultamOutraDataValida() throws {
        for timestamp: Any in [1.0e30, -62_135_596_801.0, 253_402_300_800.0,
                               Date(timeIntervalSince1970: .nan), "data-invalida"] {
            var undated = 0
            var value: [String: Any] = ["timestamp": timestamp, "usage": ["input": 10]]
            #expect(ExtraJSONLLoader.eventsFromValue(value, tool: .omp, onUndated: { undated += 1 }).isEmpty)
            #expect(undated == 1)
            value["created_at"] = stamp
            let event = try #require(ExtraJSONLLoader.eventsFromValue(value, tool: .omp).first)
            #expect(event.date == JSONValue.date(stamp))
        }
    }

    @Test func raizAusenteEVaziaSaoValidasMasArquivoComoDiretorioFalha() throws {
        try withRoot { root in
            #expect(try QwenLoader.load(root: root).isEmpty)
            #expect(try GrokLoader.load(root: root.appendingPathComponent("ausente")).isEmpty)
            let file = root.appendingPathComponent("nao-diretorio")
            try Data().write(to: file)
            #expect(throws: (any Error).self) { try GrokLoader.load(root: file) }
        }
    }

    @Test func registroGrandeComDataContinuaValido() throws {
        try withRoot { root in
            let file = root.appendingPathComponent("events.jsonl")
            try write([["timestamp": stamp, "input_tokens": 17,
                        "content": String(repeating: "x", count: 2_100_000)]], to: file)
            var events: [TokenEvent] = []
            try ExtraJSONLLoader.collect(file: file, tool: .omp, into: &events)
            #expect(events.count == 1)
            #expect(events.first?.input == 17)
            #expect(events.first?.date == JSONValue.date(stamp))
        }
    }

    @Test func qwenMetadataOpenAINaoDuplicaPensamentosNemCache() throws {
        // Contadores reais sanitizados do adaptador Qwen/OpenAI. Os pensamentos
        // sao subconjunto dos candidatos e o cache e subconjunto do prompt.
        let value: [String: Any] = ["timestamp": stamp, "usageMetadata": [
            "promptTokenCount": 96244, "candidatesTokenCount": 8393,
            "thoughtsTokenCount": 8249, "cachedContentTokenCount": 94656,
            "totalTokenCount": 104637
        ]]
        let event = try #require(TokenExtractor.event(tool: .qwen, object: value))
        #expect(event.input == 96244 && event.output == 8393)
        #expect(event.cache == 94656 && event.total == 104637)
    }

    @Test func metadataGoogleClassificaPensamentosQuandoTotalConfirma() throws {
        for snakeCase in [false, true] {
            let usage: [String: Any] = snakeCase
                ? ["prompt_token_count": 100, "candidates_token_count": 20,
                   "thoughts_token_count": 30, "cached_content_token_count": 60, "total_token_count": 150]
                : ["promptTokenCount": 100, "candidatesTokenCount": 20,
                   "thoughtsTokenCount": 30, "cachedContentTokenCount": 60, "totalTokenCount": 150]
            let event = try #require(TokenExtractor.event(tool: .gemini,
                object: ["timestamp": stamp, "usageMetadata": usage]))
            #expect(event.input == 100 && event.output == 50 && event.cache == 60 && event.total == 150)
        }
    }

    @Test func metadataAmbiguaNaoEstimaPensamentosNemAlteraTotalExplicito() throws {
        for total in [nil, 140, 120] as [Int?] {
            var usage: [String: Any] = ["promptTokenCount": 100, "candidatesTokenCount": 20,
                                        "thoughtsTokenCount": 30]
            usage["totalTokenCount"] = total
            let event = try #require(TokenExtractor.event(tool: .qwen,
                object: ["timestamp": stamp, "usageMetadata": usage]))
            #expect(event.output == 20)
            #expect(event.total == (total ?? 120))
        }
    }

    @Test func openAIOutputInclusivoEPensamentosExtremosNaoSomam() throws {
        for usage: [String: Any] in [
            ["input_tokens": 100, "output_tokens": 50, "total_tokens": 150,
             "output_tokens_details": ["reasoning_tokens": 30]],
            ["promptTokenCount": 100, "candidatesTokenCount": 50,
             "thoughtsTokenCount": Int.max, "totalTokenCount": 150]
        ] {
            let event = try #require(TokenExtractor.event(tool: .omp,
                object: ["timestamp": stamp, "usage": usage]))
            #expect(event.input == 100 && event.output == 50 && event.total == 150)
        }
    }
}
