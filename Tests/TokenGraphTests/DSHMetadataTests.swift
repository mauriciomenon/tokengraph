import Foundation
import os
import Testing
@testable import TokenGraphCore

struct DSHMetadataTests {
    let fixture = ImportMetadataTests()

    func header(model: String = "deepseek-flash", effort: String = "high") -> [String: Any] {
        ["type": "request/header", "seq": 2, "time": fixture.timestamp,
         "data": ["header": ["config": ["provider": "deepseek-official", "model": model,
                                       "maxTokens": 256000, "reasoningEffort": effort,
                                       "apiKey": "segredo"],
                            "adapterDefaults": ["maxTokens": false, "reasoningEffort": true,
                                                "authorization": "segredo"],
                            "tools": ["texto-privado"]]]]
    }

    func response(_ id: String, model: String = "deepseek-flash") -> [String: Any] {
        ["type": "assistant/message", "seq": 4, "time": fixture.timestamp,
         "data": ["turn": 1, "step": 1,
                  "usage": ["inputTokens": 10, "outputTokens": 2, "reasoningTokens": 1,
                            "totalTokens": 12, "future_counter": 9],
                  "message": ["id": id, "source": ["kind": "model", "provider": "deepseek-official",
                                                     "model": model], "text": "texto-privado"]]]
    }

    @Test func parametrosDaRequisicaoSobrevivemAoSQLiteEReimportacao() throws {
        try fixture.fixture { root in
            let context: [String: Any] = ["type": "request/context", "seq": 3, "time": fixture.timestamp,
                "data": ["provider": "deepseek-official", "model": "deepseek-flash", "contextWindow": 1000000,
                         "systemPromptUpdate": "texto-privado"]]
            let records: [[String: Any]] = [["type": "session", "id": "sessao-a", "version": 3],
                                            header(), context, response("a"), response("b")]
            try fixture.write(records, to: root.appendingPathComponent("session.v3.jsonl"))
            let events = try DSHLoader.load(roots: [root]).events
            #expect(events.count == 2)
            let original = try #require(events.first)
            #expect(original.metadata?.reasoningEffort == "high")
            #expect(original.metadata?.requestedModel == "deepseek-flash")
            #expect(original.metadata?.effectiveModel == nil)
            #expect(original.metadata?.modelOrigin == "selected")
            #expect(original.metadata?.eventDateField == "time")
            for event in events {
                let raw = try #require(event.metadata?.rawUsageJSON)
                let object = try #require(JSONValue.object(JSONValue.parse(Data(raw.utf8))))
                let metadata = try #require(JSONValue.object(object["recordMetadata"]))
                #expect(JSONValue.int(metadata["maxTokens"]) == 256000)
                #expect(JSONValue.int(metadata["contextWindow"]) == 1000000)
                #expect(JSONValue.object(metadata["adapterDefaults"])?["reasoningEffort"] as? Bool == true)
                #expect(JSONValue.int(metadata["request_header_seq"]) == 2)
                #expect(JSONValue.int(metadata["request_context_seq"]) == 3)
                #expect(!raw.contains("segredo") && !raw.contains("texto-privado"))
            }
            let archive = root.appendingPathComponent("archive.sqlite3")
            var legacy = events
            for index in legacy.indices {
                legacy[index].metadata = try UsageMetadataCapture.capture(
                    usage: ["legacy_counter": 7], model: "deepseek-flash")
            }
            try UsageArchive.save(UsageSnapshot(savedAt: .distantPast, stamps: [:], events: legacy), at: archive)
            for _ in 0..<2 {
                try UsageArchive.save(UsageSnapshot(savedAt: .now, stamps: [:], events: events), at: archive)
                let restored = try UsageArchive.events(at: archive)
                #expect(restored.count == 2)
                for event in restored {
                    #expect(event.date == original.date && event.total == 12 && event.input == 10 && event.output == 2)
                    #expect(event.metadata?.reasoningEffort == "high" && event.metadata?.reasoningTokens == 1)
                    #expect(event.metadata?.effectiveModel == nil && event.metadata?.modelOrigin == "selected")
                    #expect(event.metadata?.rawUsageJSON?.contains("legacy_counter") == true)
                    #expect(event.metadata?.sourceUsageJSON?.contains("future_counter") == true)
                    #expect(DeepSeekModelResolution.resolve(event)?.basis == "official-api-alias")
                }
            }
        }
    }

    @Test func trocaCabecalhoSemHerdarParametrosDeOutroModeloOuSessao() throws {
        try fixture.fixture { root in
            let records: [[String: Any]] = [["type": "session", "id": "sessao-a", "version": 3],
                header(), response("primeiro"), header(model: "outro", effort: "low"), response("divergente"),
                response("outro", model: "outro"), ["type": "request/header", "data": [:]], response("invalido"),
                header(), ["type": "session", "id": "sessao-b", "version": 3], response("nova")]
            try fixture.write(records, to: root.appendingPathComponent("session.v3.jsonl"))
            let events = try DSHLoader.load(roots: [root]).events
            let byID = Dictionary(uniqueKeysWithValues: events.map { ($0.sourceEventID!, $0) })
            #expect(byID["sessao-a:primeiro"]?.metadata?.reasoningEffort == "high")
            #expect(byID["sessao-a:outro"]?.metadata?.reasoningEffort == "low")
            for id in ["sessao-a:divergente", "sessao-a:invalido", "sessao-b:nova"] {
                #expect(byID[id]?.metadata?.reasoningEffort == nil)
                #expect(byID[id]?.metadata?.rawUsageJSON?.contains("maxTokens") == false)
            }
        }
    }

    @Test(arguments: [nil, 1] as [Int?])
    func descritorAntigoReleSomenteDSHEDepoisReutiliza(readerVersion: Int?) throws {
        let now = Date(timeIntervalSince1970: 1_791_216_000)
        var old = UsageSnapshot(savedAt: now, stamps: [:], events: [])
        old.cursorSavedAt = now
        old.fileRanges = [:]
        old.statuses = ToolID.allCases.map { ToolStatus(tool: $0, available: true, eventCount: 0) }
        var object = try #require(JSONValue.object(JSONValue.parse(JSONEncoder().encode(old))))
        object.removeValue(forKey: "dshReaderVersion")
        if let readerVersion { object["dshReaderVersion"] = readerVersion }
        old = try JSONDecoder().decode(UsageSnapshot.self, from: JSONSerialization.data(withJSONObject: object))
        #expect(!UsageCache.canReuse(old, stamps: [:], now: now))
        #expect(!UsageCache.canReuseTool(.dsh, snapshot: old, stamps: [:], now: now))
        for tool in ToolID.allCases where tool != .dsh {
            #expect(UsageCache.canReuseTool(tool, snapshot: old, stamps: [:], now: now))
        }
        let calls = OSAllocatedUnfairLock(initialState: [ToolID]())
        let storage = UsageRefreshIO(loadCache: { nil }, save: { _ in }, size: { 0 }, load: { tool, _, _, _, _ in
            calls.withLock { $0.append(tool) }
            return UsageLoadResult(events: [], status: ToolStatus(tool: tool, available: true, eventCount: 0))
        })
        let result = UsageRefresh.run(previous: old, stamps: [:], force: false,
                                      refreshRemote: false, now: now, io: storage)
        #expect(calls.withLock { $0 } == [.dsh])
        #expect(UsageCache.canReuse(result.snapshot, stamps: [:], now: now))
    }

    @Test func copiaSemHeaderNaoApagaParametrosNemProvaAnteriorDeModelo() throws {
        try fixture.fixture { root in
            let session: [String: Any] = ["type": "session", "id": "sessao-a", "version": 3]
            try fixture.write([session, header(), response("a")],
                              to: root.appendingPathComponent("a/session.v3.jsonl"))
            try fixture.write([session, response("a")],
                              to: root.appendingPathComponent("b/session.v3.jsonl"))
            let events = try DSHLoader.load(roots: [root]).events
            #expect(events.count == 1 && events.first?.metadata?.reasoningEffort == "high")
            #expect(events.first?.metadata?.rawUsageJSON?.contains("maxTokens") == true)
            let archive = root.appendingPathComponent("archive.sqlite3")
            var old = try #require(events.first)
            old.metadata?.effectiveModel = "deepseek-v4.1-flash"
            old.metadata?.modelOrigin = "reported"
            old.metadata?.rawUsageJSON = #"{"recordMetadata":{"responseModel":"deepseek-v4.1-flash"}}"#
            try UsageArchive.save(UsageSnapshot(savedAt: .distantPast, stamps: [:], events: [old]), at: archive)
            try UsageArchive.save(UsageSnapshot(savedAt: .now, stamps: [:], events: events), at: archive)
            let restored = try #require(try UsageArchive.events(at: archive).first)
            #expect(restored.metadata?.effectiveModel == "deepseek-v4.1-flash")
            #expect(restored.metadata?.modelOrigin == "reported")
            #expect(restored.metadata?.requestedModel == "deepseek-flash")
            #expect(restored.metadata?.reasoningEffort == "high" && restored.total == 12)
        }
    }

    @Test(arguments: ["maxTokens", "reasoningEffort", "contextWindow"])
    func parametroTecnicoEstruturadoFalhaSemGuardarTextoPrivado(campo: String) throws {
        try fixture.fixture { root in
            let parametros: [String: Any] = ["provider": "deepseek-official", "model": "deepseek-flash",
                                           campo: ["texto-privado"]]
            let record: [String: Any] = campo == "contextWindow"
                ? ["type": "request/context", "data": parametros]
                : ["type": "request/header", "data": ["header": ["config": parametros]]]
            try fixture.write([["type": "session", "id": "sessao-a", "version": 3], record, response("a")],
                              to: root.appendingPathComponent("session.v3.jsonl"))
            #expect(throws: LoaderError.self) { try DSHLoader.load(roots: [root]) }
        }
    }

    @Test func limiteEEsforcoNulosPermanecemDesconhecidos() throws {
        try fixture.fixture { root in
            let parametros: [String: Any] = ["provider": "deepseek-official", "model": "deepseek-flash",
                                           "maxTokens": NSNull(), "reasoningEffort": NSNull(),
                                           "contextWindow": NSNull()]
            try fixture.write([
                ["type": "session", "id": "sessao-a", "version": 3],
                ["type": "request/header", "data": ["header": ["config": parametros]]],
                ["type": "request/context", "data": parametros], response("a")
            ], to: root.appendingPathComponent("session.v3.jsonl"))
            let event = try #require(try DSHLoader.load(roots: [root]).events.first)
            #expect(event.metadata?.reasoningEffort == nil)
            let raw = try #require(event.metadata?.sourceUsageJSON)
            let object = try #require(JSONValue.object(JSONValue.parse(Data(raw.utf8))))
            let context = try #require(JSONValue.object(object["recordMetadata"]))
            for campo in ["maxTokens", "reasoningEffort", "contextWindow"] {
                #expect(context[campo] is NSNull)
            }
        }
    }

    @Test func reimportacaoDiariaRemoveAliasEfetivoSemMudarConsumoOuIdentidade() throws {
        try fixture.fixture { root in
            let usage = ["inputTokens": 10, "outputTokens": 2, "totalTokens": 12]
            var event = try DSHLoader.evento(usage, data: JSONValue.date(fixture.timestamp)!,
                                            modelo: "deepseek-official/deepseek-flash")
            event.sourceEventID = "daily:sessao-a:2026-10-03:deepseek-official/deepseek-flash"
            event.metadata?.sessionID = "sessao-a"
            event.metadata?.timePrecision = "day"
            var old = event
            old.metadata?.requestedModel = nil
            old.metadata?.effectiveModel = event.model
            old.metadata?.modelOrigin = "reported"
            let archive = root.appendingPathComponent("archive.sqlite3")
            try UsageArchive.save(UsageSnapshot(savedAt: .distantPast, stamps: [:], events: [old]), at: archive)
            try UsageArchive.save(UsageSnapshot(savedAt: .now, stamps: [:], events: [event]), at: archive)
            let restored = try #require(try UsageArchive.events(at: archive).first)
            #expect(restored.sourceEventID == event.sourceEventID && restored.date == event.date)
            #expect(restored.total == 12 && restored.input == 10 && restored.output == 2)
            #expect(restored.model == event.model && restored.metadata?.timePrecision == "day")
            #expect(restored.metadata?.requestedModel == event.model && restored.metadata?.effectiveModel == nil)
            #expect(restored.metadata?.modelOrigin == "selected")
        }
    }
}
