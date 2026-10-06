import Foundation
import Testing
@testable import TokenGraphCore

struct DevinPromotionBoundaryTests {
    @Test func requestAmbiguoPreservaHistoricoSemAliasEInformaIncerteza() throws {
        let fixture = DevinLoaderTests()
        try fixture.fixture { root in
            let source = root.appendingPathComponent("sessions.db")
            let archive = root.appendingPathComponent("usage.sqlite3")
            try fixture.database(source, sql: """
                CREATE TABLE sessions(id TEXT,model TEXT);
                INSERT INTO sessions VALUES('s','modelo');
                CREATE TABLE message_nodes(node_id INTEGER,session_id TEXT,created_at INTEGER,chat_message TEXT);
                INSERT INTO message_nodes VALUES(1,'s',1791216000,
                  '{"message_id":"a","metadata":{"created_at":1791216000,"request_id":"r",
                    "generation_model":"modelo","metrics":{"input_tokens":10}}}');
                INSERT INTO message_nodes VALUES(2,'s',1791216000,
                  '{"message_id":"b","metadata":{"created_at":1791216000,"request_id":"r",
                    "generation_model":"modelo","metrics":{"input_tokens":10}}}');
                """)
            let identified = try DevinLoader.load(database: source).events
            var anonymous = try #require(identified.first)
            anonymous.sourceEventID = nil
            let anonymousUsage = "{\"input_tokens\":10}"
            anonymous.metadata?.rawUsageJSON = anonymousUsage
            anonymous.metadata?.sourceUsageJSON = anonymousUsage
            let historical = identified + [anonymous]
            try UsageArchive.save(UsageSnapshot(savedAt: Date(timeIntervalSince1970: 1),
                                               stamps: [:], events: historical), at: archive)
            let rowSQL = """
                SELECT event_key,event_date,input_tokens,output_tokens,cache_tokens,total_tokens,metadata_json
                FROM usage_events ORDER BY event_key
                """
            let beforeRows = try SQLite.query(archive, sql: rowSQL)
            try fixture.database(source, sql: """
                DELETE FROM message_nodes WHERE json_extract(chat_message,'$.message_id')='a'
                """)
            for stage in 2...3 {
                let stored = try UsageArchive.events(at: archive, tools: [.devin])
                let loaded = try DevinLoader.load(database: source, historicalEvents: stored)
                #expect(loaded.events.count == 1 && loaded.events[0].total == 10)
                #expect(loaded.events[0].metadata?.supersededSourceEventIDs?.isEmpty != false)
                #expect(loaded.events[0].metadata?.supersededLegacyFingerprints?.isEmpty != false)
                #expect(loaded.detail.contains("ambigu") || loaded.detail.contains("sem identidade"))
                try UsageArchive.save(UsageSnapshot(savedAt: Date(timeIntervalSince1970: Double(stage)),
                                                   stamps: [:], events: loaded.events), at: archive)
                let visible = try UsageArchive.events(at: archive, tools: [.devin])
                #expect(visible.count == 3 && visible.reduce(0) { $0 + $1.total } == 30)
                #expect(Set(visible.compactMap(\.sourceEventID)) == ["s:message:a", "s:message:b"])
                #expect(visible.filter { $0.sourceEventID == nil }.count == 1)
                #expect(try UsageArchive.load(at: archive)?.events.count == 1)
                #expect(try SQLite.query(archive, sql: rowSQL) == beforeRows)
                #expect(try SQLite.query(archive, sql: "PRAGMA integrity_check").first?["integrity_check"] == "ok")
            }
        }
    }

    @Test func promocaoComHorarioCorrigidoEVetorDivergenteBloqueiaEGuardaArquivo() throws {
        let fixture = DevinLoaderTests()
        try fixture.fixture { root in
            let source = root.appendingPathComponent("sessions.db")
            let archive = root.appendingPathComponent("usage.sqlite3")
            try fixture.database(source, sql: """
                CREATE TABLE sessions(id TEXT,model TEXT);
                INSERT INTO sessions VALUES('s','modelo');
                CREATE TABLE message_nodes(node_id INTEGER,session_id TEXT,created_at INTEGER,chat_message TEXT);
                INSERT INTO message_nodes VALUES(1,'s',1791216000,
                  '{"message_id":"b","metadata":{"request_id":"r",
                    "generation_model":"modelo","metrics":{"input_tokens":10}}}');
                """)
            var anonymous = try #require(DevinLoader.load(database: source).events.first)
            #expect(anonymous.metadata?.timePrecision == "storage")
            #expect(anonymous.metadata?.eventDateField == "created_at")
            let captured = try #require(anonymous.metadata?.sourceTimestampsJSON)
            let timestamps = try #require(JSONValue.object(JSONValue.parse(Data(captured.utf8))))
            let originalDate = JSONValue.date(timestamps["created_at"])
                ?? DatabaseUsage.date(timestamps["created_at"] as? String)
            #expect(originalDate == anonymous.date)
            anonymous.sourceEventID = nil
            try UsageArchive.save(UsageSnapshot(savedAt: Date(timeIntervalSince1970: 1),
                                               stamps: [:], events: [anonymous]), at: archive)
            let before = try UsageArchive.events(at: archive, tools: [.devin])
            let rowSQL = """
                SELECT event_key,event_date,input_tokens,total_tokens,metadata_json FROM usage_events ORDER BY event_key
                """
            let beforeRows = try SQLite.query(archive, sql: rowSQL)
            let descriptorSQL = "SELECT hex(snapshot) AS original FROM import_state"
            let beforeDescriptor = try SQLite.query(archive, sql: descriptorSQL)
            try fixture.database(source, sql: """
                UPDATE message_nodes SET chat_message=json_set(chat_message,
                  '$.metadata.created_at',1791216060,'$.metadata.metrics.input_tokens',20)
                """)
            #expect(throws: LoaderError.self) {
                let loaded = try DevinLoader.load(database: source, historicalEvents: before)
                try UsageArchive.save(UsageSnapshot(savedAt: Date(timeIntervalSince1970: 2),
                                                   stamps: [:], events: loaded.events), at: archive)
            }
            #expect(try UsageArchive.events(at: archive, tools: [.devin]) == before)
            #expect(try SQLite.query(archive, sql: rowSQL) == beforeRows)
            #expect(try SQLite.query(archive, sql: descriptorSQL) == beforeDescriptor)
            #expect(try SQLite.query(archive, sql: "PRAGMA integrity_check").first?["integrity_check"] == "ok")
        }
    }
}
