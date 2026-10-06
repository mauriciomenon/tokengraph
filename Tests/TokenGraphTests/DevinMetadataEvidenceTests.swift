import Foundation
import os
import Testing
@testable import TokenGraphCore

extension DevinLoaderTests {
    @Test(arguments: [nil, "s-sintetica:node-antigo"] as [String?])
    func modeloAuxiliarCorrigidoReconciliaSomenteLegadoComProva(sourceID: String?) throws {
        try fixture { root in
            let source = try evidenceDatabase(root, generation: "compactor", label: "Compactor (Luna)")
            let current = try #require(try DevinLoader.load(database: source).events.first)
            var old = current
            old.sourceEventID = sourceID
            old.model = "swe-2"
            old.metadata?.modelOrigin = "session"
            let originalUsage = "{\"recordMetadata\":{\"generation_model\":\"compactor\"}}"
            old.metadata?.rawUsageJSON = originalUsage
            old.metadata?.sourceUsageJSON = originalUsage
            let archive = root.appendingPathComponent("auxiliar-legado.sqlite3")
            try UsageArchive.save(UsageSnapshot(savedAt: Date.distantPast, stamps: [:], events: [old]), at: archive)
            for _ in 0..<3 {
                let historical = try UsageArchive.events(at: archive)
                let incoming = try DevinLoader.load(database: source, historicalEvents: historical).events
                let event = try #require(incoming.first)
                if let sourceID {
                    #expect(event.metadata?.supersededSourceEventIDs?.contains(sourceID) == true)
                } else {
                    #expect(event.metadata?.supersededLegacyFingerprints?.contains(
                        try UsageIdentity.fingerprint(old)) == true)
                }
                try UsageArchive.save(UsageSnapshot(savedAt: Date(), stamps: [:], events: incoming), at: archive)
                let active = try UsageArchive.events(at: archive)
                #expect(active.count == 1 && active.first?.model == "Compactor (Luna)")
                #expect(active.first?.total == current.total)
            }
            old.metadata?.sourceUsageJSON = nil
            old.metadata?.rawUsageJSON = nil
            let unproven = try DevinLoader.reconcileMessages([current], historicalEvents: [old])
            #expect(unproven.first?.metadata?.supersededLegacyFingerprints == nil)
            #expect(unproven.first?.metadata?.supersededSourceEventIDs == nil)
        }
    }

    @Test(arguments: [("compactor", "Compactor (Luna)"),
                      ("summarizer", "GPT-5.6 Luna Medium Thinking"),
                      ("summarizer", "Summarizer")])
    func modeloAuxiliarUsaSomenteRotuloComprovado(generation: String, label: String) throws {
        try fixture { root in
            let source = try evidenceDatabase(root, generation: generation, label: label)
            let result = try DevinLoader.load(database: source)
            let event = try #require(result.events.first)
            #expect(event.model == label)
            #expect(event.metadata?.modelOrigin == "response_dimensions")
            #expect(event.metadata?.effectiveModel == nil)
            #expect(event.metadata?.sessionModel == "swe-2")
            #expect(event.metadata?.requestedModel == nil)
            #expect(result.detail.contains("sem atribuir o consumo auxiliar ao modelo da sessao"))
        }
    }

    @Test(arguments: ["compactor", "summarizer"])
    func auxiliarSemModeloComprovadoPreservaPapel(generation: String) throws {
        try fixture { root in
            let source = try evidenceDatabase(root, generation: generation)
            let event = try #require(try DevinLoader.load(database: source).events.first)
            #expect(event.model == generation)
            #expect(event.metadata?.modelOrigin == "auxiliary")
            #expect(event.metadata?.effectiveModel == nil)
            #expect(event.metadata?.sessionModel == "swe-2")
            #expect(event.metadata?.sourceUsageJSON?.contains(generation) == true)
        }
    }

    @Test func modeloConcretoDaRespostaMantemPrioridade() throws {
        try fixture { root in
            let source = try evidenceDatabase(root, generation: "modelo-reportado", label: "Rotulo visual")
            let event = try #require(try DevinLoader.load(database: source).events.first)
            #expect(event.model == "modelo-reportado")
            #expect(event.metadata?.modelOrigin == "reported")
            #expect(event.metadata?.effectiveModel == "modelo-reportado")
        }
    }

    @Test(arguments: [nil, ""] as [String?])
    func dimensaoComprovadaVenceSessaoSemModeloDaResposta(generation: String?) throws {
        try fixture { root in
            let source = try evidenceDatabase(root, generation: generation, label: "Rotulo comprovado")
            let event = try #require(try DevinLoader.load(database: source).events.first)
            #expect(event.model == "Rotulo comprovado")
            #expect(event.metadata?.modelOrigin == "response_dimensions")
            #expect(event.metadata?.effectiveModel == nil)
            #expect(event.metadata?.sessionModel == "swe-2")
        }
    }

    @Test func detalhesTecnicosPreservadosNaoIncluemTextoDeFerramentaNemAlteramTotal() throws {
        try fixture { root in
            let source = try evidenceDatabase(root, generation: "compactor", label: "Compactor (Luna)")
            let event = try #require(try DevinLoader.load(database: source).events.first)
            let raw = try #require(event.metadata?.sourceUsageJSON)
            let object = try #require(JSONValue.object(JSONValue.parse(Data(raw.utf8))))
            let response = try #require(JSONValue.object(object["responseMetadata"]))
            #expect(JSONValue.int(response["num_tokens"]) == 20)
            #expect(response["finish_reason"] as? String == "stop")
            #expect(JSONValue.object(response["telemetry"])?["operation"] as? String == "inference")
            #expect(JSONValue.object(response["telemetry"])?["source"] as? String == "assistant")
            #expect((response["response_dimensions"] as? [[String: Any]])?.count == 4)
            let node = try #require(JSONValue.object(object["nodeMetadata"]))
            #expect(JSONValue.int(node["summarized_from"]) == 115)
            #expect(node["num_tokens_preceding"] is NSNull)
            #expect(event.input == 160 && event.output == 20 && event.cache == 60 && event.total == 180)
            #expect(event.metadata?.rawUsageJSON == raw)
            #expect(!raw.contains("texto-sensivel") && !raw.contains("tool_call_content"))
        }
    }

    @Test func recargaAtualizaModeloDoMesmoIDEPreservaHistoricoSemProvaNoClone() throws {
        try fixture { root in
            let source = try evidenceDatabase(root, generation: "compactor", label: "Compactor (Luna)")
            let current = try #require(try DevinLoader.load(database: source).events.first)
            var previous = current
            previous.model = "swe-2"
            previous.metadata?.modelOrigin = "session"
            previous.metadata?.rawUsageJSON = "{\"legacyDetail\":123}"
            var unknown = TokenEvent(date: current.date, tool: .devin, model: "swe-2",
                                     input: 7, output: 3, total: 10)
            unknown.metadata = UsageMetadata()
            let original = root.appendingPathComponent("original.sqlite3")
            let clone = root.appendingPathComponent("clone.sqlite3")
            try UsageArchive.save(UsageSnapshot(savedAt: Date.distantPast, stamps: [:],
                                               events: [previous, unknown]), at: original)
            try UsageArchive.backup(from: original, to: clone)
            for stage in 1...3 {
                let historical = try UsageArchive.events(at: clone)
                let incoming = try DevinLoader.load(database: source, historicalEvents: historical).events
                try UsageArchive.save(UsageSnapshot(savedAt: Date(timeIntervalSince1970: Double(stage)),
                                                   stamps: [:], events: incoming), at: clone)
                let persisted = try UsageArchive.events(at: clone)
                let identified = persisted.filter { $0.sourceEventID == current.sourceEventID }
                #expect(identified.count == 1 && persisted.count == 2)
                #expect(identified.first?.model == "Compactor (Luna)")
                #expect(identified.first?.metadata?.rawUsageJSON?.contains("legacyDetail") == true)
                #expect(persisted.contains(unknown))
                #expect(try SQLite.query(clone, sql: "SELECT event_key FROM usage_events").count == 2)
                #expect(try UsageArchive.load(at: clone)?.devinReaderVersion == DevinLoader.readerVersion)
            }
            #expect(try UsageArchive.events(at: original).first { $0.sourceEventID != nil }?.model == "swe-2")
        }
    }

    @Test func leitorNovoInvalidaSomenteDevinComCarimbosIguais() throws {
        let now = Date(timeIntervalSince1970: 1_791_216_000)
        var fresh = UsageSnapshot(savedAt: now, stamps: [:], events: [])
        fresh.cursorSavedAt = now
        fresh.fileRanges = [:]
        fresh.statuses = ToolID.allCases.map { ToolStatus(tool: $0, available: true, eventCount: 0) }
        let encoded = try JSONEncoder().encode(fresh)
        var oldObject = try #require(JSONValue.object(JSONValue.parse(encoded)))
        oldObject.removeValue(forKey: "devinReaderVersion")
        let old = try JSONDecoder().decode(UsageSnapshot.self,
            from: JSONSerialization.data(withJSONObject: oldObject))
        #expect(!UsageCache.canReuse(old, stamps: [:], now: now))
        #expect(!UsageCache.canReuseTool(.devin, snapshot: old, stamps: [:], now: now))
        for tool in ToolID.allCases where tool != .devin {
            #expect(UsageCache.canReuseTool(tool, snapshot: old, stamps: [:], now: now))
        }
        #expect(UsageCache.canReuse(fresh, stamps: [:], now: now))
        #expect(UsageCache.canReuseTool(.devin, snapshot: fresh, stamps: [:], now: now))
        let calls = OSAllocatedUnfairLock(initialState: [ToolID]())
        let storage = UsageRefreshIO(loadCache: { nil }, save: { _ in }, size: { 0 },
            load: { tool, _, _, _, _ in
                calls.withLock { $0.append(tool) }
                return UsageLoadResult(events: [], status: ToolStatus(tool: tool, available: true, eventCount: 0),
                                       fileRanges: [:])
            })
        let refreshed = UsageRefresh.run(previous: old, stamps: [:], force: false,
                                         refreshRemote: false, now: now, io: storage)
        #expect(calls.withLock { $0 } == [.devin])
        #expect(refreshed.snapshot.devinReaderVersion == DevinLoader.readerVersion)
        #expect(UsageCache.canReuse(refreshed.snapshot, stamps: [:], now: now))
    }

    private func evidenceDatabase(_ root: URL, generation: String?, label: String? = nil) throws -> URL {
        let source = root.appendingPathComponent("sessions.db")
        var metadata: [String: Any] = [
            "created_at": "2026-10-05T15:21:10.828828Z", "started_generation_at": "2026-10-05T15:21:08Z",
            "request_id": "req-sintetico",
            "metrics": ["input_tokens": 100, "output_tokens": 20, "cache_read_tokens": 50,
                        "cache_creation_tokens": 10, "total_time_ms": 1_000, "tokens_per_sec": 20],
            "num_tokens": 20, "finish_reason": "stop",
            "telemetry": ["operation": "inference", "source": "assistant"],
            "extensions": ["chisel/tool_call_content": ["call-sintetica":
                ["title": "texto-sensivel", "content": [["text": "texto-sensivel"]]]]]
        ]
        if let generation { metadata["generation_model"] = generation }
        if let label {
            metadata["response_dimensions"] = [
                ["uid": "model", "kind": ["Metric": ["label": "Model", "value": label]]],
                ["uid": "in", "kind": ["CumulativeMetric": ["label": "Input tokens", "value": 110]]],
                ["uid": "out", "kind": ["CumulativeMetric": ["label": "Output tokens", "value": 20]]],
                ["uid": "cache", "kind": ["CumulativeMetric": ["label": "Cached input tokens", "value": 50]]]
            ]
        }
        let message: [String: Any] = ["message_id": "message-sintetica", "metadata": metadata]
        let node = "{\"summarized_from\":115,\"num_tokens_preceding\":null,"
            + "\"extensions\":{\"tool_call_content\":{\"title\":\"texto-sensivel\"}}}"
        let json = try #require(String(data: JSONSerialization.data(withJSONObject: message), encoding: .utf8))
            .replacingOccurrences(of: "'", with: "''")
        try database(source, sql: """
            CREATE TABLE sessions(id TEXT,model TEXT);
            INSERT INTO sessions VALUES('s-sintetica','swe-2');
            CREATE TABLE message_nodes(node_id INTEGER,session_id TEXT,created_at INTEGER,
              chat_message TEXT,metadata TEXT);
            INSERT INTO message_nodes VALUES(1,'s-sintetica',1791216000,'\(json)','\(node)');
            """)
        return source
    }
}
