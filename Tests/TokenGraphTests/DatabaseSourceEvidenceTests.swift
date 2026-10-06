import Foundation
import SQLite3
import Testing
@testable import TokenGraphCore

struct DatabaseSourceEvidenceTests {
    @Test func hermesPreservaIntervaloContagemCobrancaSemInventarChamadas() throws {
        try fixture { root in
            let source = root.appendingPathComponent("state.db")
            try database(source, sql: """
                CREATE TABLE sessions(id TEXT,model TEXT,started_at REAL,ended_at REAL,
                  input_tokens INTEGER,output_tokens INTEGER,pricing_version TEXT);
                INSERT INTO sessions VALUES('s','selecionado',1700000000,1700100000,10,2,'sessao');
                CREATE TABLE session_model_usage(session_id TEXT,model TEXT,task TEXT,
                  input_tokens INTEGER,output_tokens INTEGER,api_call_count INTEGER,
                  first_seen REAL,last_seen REAL,estimated_cost_usd REAL,actual_cost_usd REAL,
                  billing_provider TEXT,pricing_version TEXT);
                INSERT INTO session_model_usage VALUES('s','efetivo','',10,2,3,
                  1700000010,1700000020,0.5,0.4,'provedor','modelo');
                """)
            let events = try HermesLoader.load(database: source).events
            let event = try #require(events.first)
            #expect(events.count == 1)
            #expect(event.date.timeIntervalSince1970 == 1700100000)
            #expect(event.total == 12)
            #expect(event.metadata?.timePrecision == "session")
            #expect(event.metadata?.eventDateField == "ended_at")
            #expect(event.metadata?.cost == "0.4")
            #expect(event.metadata?.currency == "USD")
            #expect(event.metadata?.sessionModel == "selecionado")
            #expect(event.metadata?.effectiveModel == "efetivo")
            #expect(event.metadata?.requestedModel == nil)
            let times = try object(event.metadata?.sourceTimestampsJSON)
            #expect(times["started_at"] as? String == "1700000000.0")
            #expect(times["ended_at"] as? String == "1700100000.0")
            #expect(times["first_seen"] as? String == "1700000010.0")
            #expect(times["last_seen"] as? String == "1700000020.0")
            let raw = try object(event.metadata?.sourceUsageJSON)
            #expect(raw["api_call_count"] as? String == "3")
            #expect(raw["billing_provider"] as? String == "provedor")
            #expect(raw["pricing_version"] as? String == "modelo")
            let context = try #require(raw["recordMetadata"] as? [String: Any])
            #expect(context["session_model"] as? String == "selecionado")
            #expect(context["session_pricing_version"] as? String == "sessao")
            let archive = root.appendingPathComponent("usage.sqlite3")
            try UsageArchive.save(UsageSnapshot(savedAt: Date(), stamps: [:], events: events), at: archive)
            let persisted = try UsageArchive.events(at: archive).first?.metadata?.sourceUsageJSON
            #expect(persisted == event.metadata?.sourceUsageJSON)
            #expect(try UsageArchive.events(at: archive).first?.metadata?.sessionModel == "selecionado")
        }
    }

    @Test func openCodePreservaInicioEFimSemTrocarDataEscolhida() throws {
        let loaded = try OpenCodeLoader.event([
            "time": ["created": 1_700_000_000_001, "completed": 1_700_002_000_002],
            "tokens": ["input": 10, "output": 2], "cost": 0.5, "modelID": "efetivo",
            "content": "nao capturar", "api_key": "nao capturar"
        ])
        let event = try #require(loaded)
        #expect(event.date.timeIntervalSince1970 == 1_700_000_000.001)
        #expect(event.metadata?.eventDateField == "time.created")
        let times = try object(event.metadata?.sourceTimestampsJSON)
        let time = try #require(times["time"] as? [String: Any])
        #expect((time["completed"] as? NSNumber)?.int64Value == 1_700_002_000_002)
        #expect(event.metadata?.cost == "0.5")
        let raw = try object(event.metadata?.sourceUsageJSON)
        #expect(raw["content"] == nil)
        #expect(raw["api_key"] == nil)
    }

    @Test func openCodeAgregadoPreservaCustoEDataDeMaterializacao() throws {
        try fixture { root in
            try database(root.appendingPathComponent("opencode.db"), sql: """
                CREATE TABLE session(id TEXT,model TEXT,time_updated REAL,
                  tokens_input INTEGER,tokens_output INTEGER,cost REAL);
                INSERT INTO session VALUES('s','selecionado',1700000000001,10,2,0.75);
                """)
            let event = try #require(OpenCodeLoader.load(root: root).first)
            #expect(event.total == 12)
            #expect(event.metadata?.timePrecision == "session")
            #expect(event.metadata?.eventDateField == "time_updated")
            #expect(event.metadata?.cost == "0.75")
            let timestamps = try object(event.metadata?.sourceTimestampsJSON)
            #expect(timestamps["time_updated"] as? String == "1700000000001.0")
        }
    }

    private func object(_ value: String?) throws -> [String: Any] {
        let raw = try #require(value)
        return try #require(JSONSerialization.jsonObject(with: Data(raw.utf8)) as? [String: Any])
    }

    private func fixture(_ body: (URL) throws -> Void) throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("tg-source-evidence-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer {
            do { try FileManager.default.removeItem(at: root) } catch { Issue.record(error) }
        }
        try body(root)
    }

    private func database(_ path: URL, sql: String) throws {
        var connection: OpaquePointer?
        guard sqlite3_open(path.path, &connection) == SQLITE_OK, let database = connection else {
            sqlite3_close(connection)
            throw LoaderError.message("Falha ao abrir fixture de proveniencia.")
        }
        defer { sqlite3_close(database) }
        guard sqlite3_exec(database, sql, nil, nil, nil) == SQLITE_OK else {
            throw LoaderError.message("Falha ao criar fixture de proveniencia.")
        }
    }
}
