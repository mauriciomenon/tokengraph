import Foundation
import os
import Testing
@testable import TokenGraphCore

struct PiMetadataRetentionTests {
    let fixture = ImportMetadataTests()

    func message(_ id: String, sessionKey: String? = nil) -> [String: Any] {
        var response: [String: Any] = [
            "role": "assistant", "model": "modelo-pi", "provider": "opencodex",
            "responseId": "response-\(id)", "prompt": "texto-privado", "authorization": "segredo",
            "usage": ["input": 10, "output": 2, "cacheRead": 3, "totalTokens": 15,
                      "detail": ["prompt": "texto-privado", "apiKey": "segredo"]]
        ]
        if let sessionKey { response[sessionKey] = "sessao-explicita"; response["request_id"] = "request-proprio" }
        return ["type": "message", "id": id, "parentId": "parent-\(id)",
                "timestamp": fixture.timestamp, "message": response]
    }

    @Test(arguments: ["session_id", "sessionId", "sessionID"])
    func conservaHeaderRespostaEParentSemTrocarIdentidade(sessionKey: String) throws {
        try fixture.fixture { root in
            try fixture.write(
                [["type": "session", "id": "sessao-a"], message("a"), message("explicita", sessionKey: sessionKey)],
                to: root.appendingPathComponent("a.jsonl"))
            try fixture.write([["type": "session", "id": "sessao-b"], message("b")],
                              to: root.appendingPathComponent("b.jsonl"))
            try fixture.write([message("sem-header")], to: root.appendingPathComponent("c.jsonl"))
            let events = try PiLoader.load(root: root)
            let archive = root.appendingPathComponent("archive.sqlite3")
            var old = UsageSnapshot(savedAt: .distantPast, stamps: [:], events: events)
            old.piReaderVersion = nil
            for index in old.events.indices {
                old.events[index].metadata?.sessionID = nil
                old.events[index].metadata?.rawUsageJSON = "{\"legacyDetail\":123}"
                old.events[index].metadata?.sourceUsageJSON = "{\"legacyDetail\":123}"
            }
            try UsageArchive.save(old, at: archive)
            for stage in 1...3 {
                try UsageArchive.save(UsageSnapshot(savedAt: Date(timeIntervalSince1970: Double(stage)),
                                                   stamps: [:], events: events), at: archive)
                let restored = try UsageArchive.events(at: archive)
                #expect(restored.count == 4)
                for event in restored {
                    let id = try #require(event.sourceEventID)
                    let expected = ["a": "sessao-a", "b": "sessao-b", "explicita": "sessao-explicita"][id]
                    #expect(event.metadata?.sessionID == expected)
                    #expect(event.metadata?.requestID == (id == "explicita" ? "request-proprio" : nil))
                    #expect(event.input == 13 && event.output == 2 && event.cache == 3 && event.total == 15)
                    #expect(event.date == JSONValue.date(fixture.timestamp))
                    let raw = try #require(event.metadata?.sourceUsageJSON)
                    let object = try #require(JSONValue.object(JSONSerialization.jsonObject(with: Data(raw.utf8))))
                    let context = try #require(JSONValue.object(object["recordMetadata"]))
                    #expect(JSONValue.string(context["responseId"]) == "response-\(id)")
                    #expect(JSONValue.string(context["parentId"]) == "parent-\(id)")
                    let historicalRaw = try #require(event.metadata?.rawUsageJSON)
                    #expect(historicalRaw.contains("legacyDetail") && historicalRaw.contains("response-\(id)"))
                    #expect(historicalRaw.contains("parent-\(id)"))
                    #expect(!historicalRaw.contains("texto-privado") && !historicalRaw.contains("segredo"))
                    #expect(!raw.contains("texto-privado") && !raw.contains("segredo"))
                }
                let snapshot = try #require(try UsageArchive.load(at: archive))
                let descriptor = try #require(JSONValue.object(JSONValue.parse(JSONEncoder().encode(snapshot))))
                #expect(JSONValue.int(descriptor["piReaderVersion"]) == 2)
            }
        }
    }

    @Test(arguments: [nil, "modelo-retornado"] as [String?])
    func distingueModeloSelecionadoERetornadoAoReimportar(responseModel: String?) throws {
        try fixture.fixture { root in
            var source = message("modelo")
            var response = try #require(source["message"] as? [String: Any])
            if let responseModel { response["responseModel"] = responseModel }
            source["message"] = response
            try fixture.write([source], to: root.appendingPathComponent("modelo.jsonl"))
            let event = try #require(PiLoader.load(root: root).first)
            #expect(event.model == "modelo-pi")
            #expect(event.metadata?.requestedModel == "modelo-pi")
            #expect(event.metadata?.effectiveModel == responseModel)
            #expect(event.metadata?.modelOrigin == (responseModel == nil ? "selected" : "reported"))
            let raw = try #require(event.metadata?.sourceUsageJSON)
            let context = try #require(JSONValue.object(JSONValue.parse(Data(raw.utf8)))?["recordMetadata"]
                as? [String: Any])
            #expect(context["responseModel"] as? String == responseModel)
            var old = event
            old.metadata?.requestedModel = nil
            old.metadata?.effectiveModel = "modelo-pi"
            old.metadata?.modelOrigin = "reported"
            let archive = root.appendingPathComponent("archive.sqlite3")
            try UsageArchive.save(UsageSnapshot(savedAt: .distantPast, stamps: [:], events: [old]), at: archive)
            for _ in 1...2 {
                try UsageArchive.save(UsageSnapshot(savedAt: .now, stamps: [:], events: [event]), at: archive)
                let rows = try UsageArchive.events(at: archive)
                #expect(rows.count == 1)
                let saved = try #require(rows.first)
                #expect(saved.model == event.model && saved.date == event.date && saved.total == event.total)
                #expect(saved.sourceEventID == event.sourceEventID)
                #expect(saved.metadata?.requestedModel == "modelo-pi")
                #expect(saved.metadata?.effectiveModel == responseModel)
                #expect(saved.metadata?.modelOrigin == (responseModel == nil ? "selected" : "reported"))
            }
        }
    }

    @Test func preservaModeloRetornadoAnteriorComProvaNaFonte() throws {
        try fixture.fixture { root in
            try fixture.write([message("historico")], to: root.appendingPathComponent("pi.jsonl"))
            let current = try #require(PiLoader.load(root: root).first)
            var old = current
            old.metadata?.effectiveModel = "modelo-pi"
            old.metadata?.modelOrigin = "reported"
            old.metadata?.rawUsageJSON = "{\"recordMetadata\":{\"servedModel\":\"modelo-pi\"}}"
            let raw = old.metadata?.rawUsageJSON
            old.metadata?.sourceUsageJSON = raw
            let archive = root.appendingPathComponent("archive.sqlite3")
            try UsageArchive.save(UsageSnapshot(savedAt: .distantPast, stamps: [:], events: [old]), at: archive)
            for _ in 1...2 {
                try UsageArchive.save(UsageSnapshot(savedAt: .now, stamps: [:], events: [current]), at: archive)
                let saved = try #require(UsageArchive.events(at: archive).first)
                #expect(saved.metadata?.effectiveModel == "modelo-pi")
                #expect(saved.metadata?.modelOrigin == "reported")
                #expect(saved.metadata?.requestedModel == "modelo-pi")
                #expect(saved.metadata?.rawUsageJSON?.contains("servedModel") == true)
            }
        }
    }

    func oldDescriptor(now: Date, readerVersion: Int? = nil) throws -> UsageSnapshot {
        var snapshot = UsageSnapshot(savedAt: now, stamps: [:], events: [])
        snapshot.cursorSavedAt = now
        snapshot.fileRanges = [:]
        snapshot.statuses = ToolID.allCases.map { ToolStatus(tool: $0, available: true, eventCount: 0) }
        var object = try #require(JSONValue.object(JSONValue.parse(JSONEncoder().encode(snapshot))))
        object.removeValue(forKey: "piReaderVersion")
        if let readerVersion { object["piReaderVersion"] = readerVersion }
        return try JSONDecoder().decode(UsageSnapshot.self, from: JSONSerialization.data(withJSONObject: object))
    }

    @Test(arguments: [nil, 0, 1] as [Int?])
    func descritorAntigoReleSomentePiMesmoComCarimbosIguais(readerVersion: Int?) throws {
        let now = Date(timeIntervalSince1970: 1_791_216_000)
        let old = try oldDescriptor(now: now, readerVersion: readerVersion)
        #expect(!UsageCache.canReuse(old, stamps: [:], now: now))
        #expect(!UsageCache.canReuseTool(.piCLI, snapshot: old, stamps: [:], now: now))
        for tool in ToolID.allCases where tool != .piCLI {
            #expect(UsageCache.canReuseTool(tool, snapshot: old, stamps: [:], now: now))
        }
        let calls = OSAllocatedUnfairLock(initialState: [ToolID]())
        try fixture.fixture { root in
            try fixture.write([["type": "session", "id": "sessao-real"], message("real")],
                              to: root.appendingPathComponent("pi.jsonl"))
            let storage = UsageRefreshIO(loadCache: { nil }, save: { _ in }, size: { 0 }, load: { tool, _, _, _, _ in
                calls.withLock { $0.append(tool) }
                do {
                    let events = try PiLoader.load(root: root)
                    return UsageLoadResult(events: events,
                        status: ToolStatus(tool: tool, available: true, eventCount: events.count), fileRanges: [:])
                } catch {
                    Issue.record(error)
                    return UsageLoadResult(events: [], status: ToolStatus(tool: tool, available: false, eventCount: 0,
                        warning: error.localizedDescription), fileRanges: [:])
                }
            })
            let refreshed = UsageRefresh.run(previous: old, stamps: [:], force: false,
                                             refreshRemote: false, now: now, io: storage)
            #expect(calls.withLock { $0 } == [.piCLI])
            #expect(refreshed.snapshot.events.first?.metadata?.sessionID == "sessao-real")
            #expect(UsageCache.canReuse(refreshed.snapshot, stamps: [:], now: now))
            let data = try JSONEncoder().encode(refreshed.snapshot)
            let descriptor = try #require(JSONValue.object(JSONValue.parse(data)))
            #expect(JSONValue.int(descriptor["piReaderVersion"]) == 2)
        }
    }

    @Test func falhaPiPreservaEventosETentaNovamente() throws {
        let now = Date(timeIntervalSince1970: 1_791_216_000)
        var old = try oldDescriptor(now: now)
        old.events = [TokenEvent(date: now, tool: .piCLI, model: "anterior", input: 10, output: 2, total: 12)]
        let calls = OSAllocatedUnfairLock(initialState: [ToolID]())
        try fixture.fixture { root in
            try Data("{".utf8).write(to: root.appendingPathComponent("pi.jsonl"))
            let storage = UsageRefreshIO(loadCache: { nil }, save: { _ in }, size: { 0 }, load: { tool, _, _, _, _ in
                calls.withLock { $0.append(tool) }
                do {
                    let events = try PiLoader.load(root: root)
                    Issue.record("Arquivo Pi invalido foi aceito.")
                    return UsageLoadResult(events: events,
                        status: ToolStatus(tool: tool, available: true, eventCount: events.count), fileRanges: [:])
                } catch {
                    return UsageLoadResult(events: [], status: ToolStatus(tool: tool, available: false, eventCount: 0,
                        warning: error.localizedDescription), fileRanges: [:])
                }
            })
            let first = UsageRefresh.run(previous: old, stamps: [:], force: false,
                                         refreshRemote: false, now: now, io: storage)
            #expect(first.snapshot.events == old.events)
            #expect(first.snapshot.failedTools == [ToolID.piCLI.rawValue])
            #expect(!UsageCache.canReuseTool(.piCLI, snapshot: first.snapshot, stamps: [:], now: now))
            _ = UsageRefresh.run(previous: first.snapshot, stamps: [:], force: false,
                                 refreshRemote: false, now: now, io: storage)
            #expect(calls.withLock { $0 } == [.piCLI, .piCLI])
        }
    }

    @Test func projetoDoHeaderMotivoDeParadaENivelDeRaciocinio() throws {
        try fixture.fixture { root in
            var resposta = message("a")
            var corpo = try #require(JSONValue.object(resposta["message"]))
            corpo["stopReason"] = "stop"
            corpo["thinkingLevel"] = "high"
            resposta["message"] = corpo
            try fixture.write([["type": "session", "id": "s", "cwd": "/projeto", "version": 3], resposta],
                              to: root.appendingPathComponent("a.jsonl"))
            let evento = try #require(try PiLoader.load(root: root).first)
            #expect(evento.metadata?.reasoningEffort == "high")
            let bruto = try #require(evento.metadata?.sourceUsageJSON)
            let raiz = try #require(JSONValue.object(JSONValue.parse(Data(bruto.utf8))))
            let registro = try #require(JSONValue.object(raiz["recordMetadata"]))
            #expect(JSONValue.string(registro["cwd"]) == "/projeto")
            #expect(JSONValue.string(registro["stopReason"]) == "stop")
            #expect(registro["version"] == nil)
        }
    }
}
