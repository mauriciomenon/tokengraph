import Foundation
import Testing
@testable import TokenGraphCore

extension DevinLoaderTests {
    @Test func contextoDaSessaoNaoViraModeloSolicitadoEHorariosFicamAuditaveis() throws {
        try fixture { root in
            let source = root.appendingPathComponent("sessions.db")
            let archive = root.appendingPathComponent("usage.sqlite3")
            try database(source, sql: """
                CREATE TABLE sessions(id TEXT,model TEXT);
                INSERT INTO sessions VALUES('s','inicial');
                CREATE TABLE message_nodes(node_id INTEGER,session_id TEXT,created_at INTEGER,chat_message TEXT);
                INSERT INTO message_nodes VALUES(1,'s',1791216000,
                  '{"message_id":"a","metadata":{"created_at":"2026-10-05T12:30:05.123456Z",
                  "generation_model":"efetivo","metrics":{"input_tokens":10,"total_time_ms":123}}}');
                INSERT INTO message_nodes VALUES(2,'s',1791216000,
                  '{"message_id":"b","metadata":{"created_at":"2026-10-05T12:31:05.123456Z",
                  "generation_model":"compactor","metrics":{"input_tokens":20}}}');
                """)
            let incoming = try DevinLoader.load(database: source).events
            let first = try #require(incoming.first)
            #expect(first.metadata?.requestedModel == nil)
            #expect(first.metadata?.sessionModel == "inicial")
            #expect(first.metadata?.effectiveModel == "efetivo")
            #expect(first.metadata?.durationMilliseconds == 123)
            #expect(first.metadata?.eventDateField == "response_created_at")
            #expect(first.metadata?.sourceTimestampsJSON?.contains("created_at") == true)
            #expect(first.metadata?.sourceUsageJSON?.contains("generation_model") == true)
            #expect(incoming[1].metadata?.modelOrigin == "auxiliary")
            #expect(incoming[1].metadata?.requestedModel == nil && incoming[1].metadata?.effectiveModel == nil)
            var legacy = first
            legacy.metadata?.sessionModel = nil
            legacy.metadata?.requestedModel = "inicial"
            legacy.metadata?.eventDateField = nil
            legacy.metadata?.sourceTimestampsJSON = nil
            try UsageArchive.save(UsageSnapshot(savedAt: Date.distantPast, stamps: [:], events: [legacy]), at: archive)
            try UsageArchive.save(UsageSnapshot(savedAt: Date(), stamps: [:], events: incoming), at: archive)
            let persisted = try #require(try UsageArchive.events(at: archive).first)
            #expect(persisted.metadata?.requestedModel == nil)
            #expect(persisted.metadata?.sessionModel == "inicial")
            #expect(persisted.metadata?.sourceUsageJSON == first.metadata?.sourceUsageJSON)
        }
    }
}
