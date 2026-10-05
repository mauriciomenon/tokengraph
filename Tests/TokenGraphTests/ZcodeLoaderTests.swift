import Foundation
import SQLite3
import Testing
@testable import TokenGraphCore

struct ZcodeLoaderTests {
    private func fixture(_ body: (URL, URL) throws -> Void) throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("zcode-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer {
            do { try FileManager.default.removeItem(at: root) } catch {
                Issue.record(error, "Falha ao remover fixture zcode.")
            }
        }
        try body(root.appendingPathComponent("db.sqlite"), root.appendingPathComponent("agents"))
    }

    private func database(_ url: URL, sql: String) throws {
        var connection: OpaquePointer?
        let result = sqlite3_open(url.path, &connection)
        defer { sqlite3_close(connection) }
        guard result == SQLITE_OK else { throw LoaderError.message("Fixture SQLite open") }
        guard sqlite3_exec(connection, sql, nil, nil, nil) == SQLITE_OK else {
            throw LoaderError.message("Fixture SQLite SQL")
        }
    }

    private var schema: String {
        """
        CREATE TABLE message(id TEXT PRIMARY KEY, session_id TEXT, data TEXT);
        CREATE TABLE model_usage(id TEXT PRIMARY KEY, session_id TEXT, assistant_message_id TEXT,
          model_id TEXT, started_at INTEGER, completed_at INTEGER, input_tokens INTEGER,
          output_tokens INTEGER, cache_read_input_tokens INTEGER, cache_creation_input_tokens INTEGER,
          computed_total_tokens INTEGER);
        """
    }

    private var message: String {
        #"""
        {"role":"assistant","modelID":"old-model","time":{"created":1700000000000,\#
        "completed":1700000000123},"tokens":{"input":100,"output":20,"total":120,"cache":{"read":70,\#
        "write":10}}}
        """#
    }

    private func transcript(
        _ agents: URL, session: String, messageID: String? = nil, id: String = "event", total: Int = 12
    ) throws {
        let directory = agents.appendingPathComponent(id)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var payload: [String: Any] = ["modelRef": ["modelId": "transcript-model"],
            "usage": ["inputTokens": total - 2, "outputTokens": 2, "totalTokens": total, "cacheReadTokens": 8]
        ]
        if let messageID { payload["assistantMessageId"] = messageID }
        let event: [String: Any] = ["id": id, "sessionId": session, "timestamp": 1700000000456,
                                    "type": "model_complete", "payload": payload]
        try JSONSerialization.data(withJSONObject: event).write(
            to: directory.appendingPathComponent("transcript.jsonl"))
    }

    @Test func ledgerWinsAndHistoricalMessagesFillGaps() throws {
        try fixture { connection, agents in
            try database(connection, sql: schema + """
                INSERT INTO message VALUES('shared','s','\(message)'),('old','s','\(message)');
                INSERT INTO model_usage VALUES('r1','s','shared','ledger',1700000000000,1700000000999,200,30,100,0,230);
                INSERT INTO model_usage VALUES('r2','s','missing','ledger',1700000000000,NULL,5,1,0,0,6);
                """)
            let events = try ZcodeLoader.load(database: connection, agents: agents).events
            #expect(events.count == 3)
            #expect(events.reduce(0) { $0 + $1.total } == 356)
            #expect(events.first { $0.total == 230 }?.model == "ledger")
            #expect(events.first { $0.total == 120 }?.input == 100)
            #expect(events.first { $0.total == 120 }?.cache == 80)
            #expect(events.first { $0.total == 230 }?.date == Date(timeIntervalSince1970: 1700000000.999))
            #expect(events.first { $0.total == 6 }?.date == Date(timeIntervalSince1970: 1700000000))
        }
    }

    @Test func mixedIdentitiesPreserveExactEventsAndReconcileRemainder() throws {
        try fixture { connection, agents in
            try database(connection, sql: schema + "INSERT INTO message VALUES('shared','covered','\(message)');")
            try transcript(agents, session: "covered", id: "anonymous")
            try transcript(agents, session: "covered", messageID: "shared", id: "duplicate")
            try transcript(agents, session: "covered", messageID: "absent", id: "keep")
            try transcript(agents, session: "new-session", id: "new")
            let events = try ZcodeLoader.load(database: connection, agents: agents).events
            #expect(events.count == 4)
            #expect(events.reduce(0) { $0 + $1.total } == 156)
        }
    }

    @Test func emptyDatabaseSessionDoesNotSuppressTranscriptAndRollupsAreIgnored() throws {
        try fixture { connection, agents in
            try database(connection, sql: schema + """
                CREATE TABLE session(id TEXT); INSERT INTO session VALUES('empty');
                CREATE TABLE turn_usage(computed_total_tokens INTEGER); INSERT INTO turn_usage VALUES(999999);
                INSERT INTO model_usage VALUES('zero','empty','m','model',1700000000000,NULL,0,0,0,0,0);
                """)
            try transcript(agents, session: "empty")
            let events = try ZcodeLoader.load(database: connection, agents: agents).events
            #expect(events.count == 1)
            #expect(events[0].total == 12)
        }
    }

    @Test func messageOnlySchemaAndMissingDatabaseWork() throws {
        try fixture { connection, agents in
            try transcript(agents, session: "s")
            #expect(try ZcodeLoader.load(database: connection, agents: agents).events.count == 1)
            try database(
                connection,
                sql:
                    "CREATE TABLE message(id TEXT, session_id TEXT, data TEXT); "
                    + "INSERT INTO message VALUES('m','s','\(message)');"
            )
            let events = try ZcodeLoader.load(database: connection, agents: agents).events
            #expect(events.count == 1)
            #expect(events[0].total == 120)
        }
    }

    @Test func distinctLedgerRequestsForSameMessageArePreserved() throws {
        try fixture { connection, agents in
            try database(connection, sql: schema + """
                INSERT INTO message VALUES('m','s','\(message)');
                INSERT INTO model_usage VALUES('a','s','m','model',1700000000000,NULL,10,2,8,0,12);
                INSERT INTO model_usage VALUES('b','s','m','model',1700000000000,NULL,20,3,9,0,23);
                """)
            let events = try ZcodeLoader.load(database: connection, agents: agents).events
            #expect(events.count == 2)
            #expect(events.reduce(0) { $0 + $1.total } == 35)
        }
    }

    @Test func malformedDatabaseAndInvalidCountersFailExplicitly() throws {
        try fixture { connection, agents in
            try database(connection, sql: schema + """
                INSERT INTO model_usage VALUES('bad','s','m','model',1700000000000,NULL,-1,3,0,0,2);
                """)
            #expect(throws: (any Error).self) { try ZcodeLoader.load(database: connection, agents: agents) }
            try database(connection, sql: "DELETE FROM model_usage; INSERT INTO message VALUES('bad','s','invalid');")
            #expect(throws: (any Error).self) { try ZcodeLoader.load(database: connection, agents: agents) }
        }
    }

    @Test func walRowsAreIncludedInConsistentBackup() throws {
        try fixture { connection, agents in
            var writer: OpaquePointer?
            let result = sqlite3_open(connection.path, &writer)
            defer { sqlite3_close(writer) }
            guard result == SQLITE_OK else { throw LoaderError.message("Fixture WAL open") }
            let sql = "PRAGMA journal_mode=WAL; PRAGMA wal_autocheckpoint=0; " + schema
                + "INSERT INTO message VALUES('m','s','\(message)');"
            guard sqlite3_exec(writer, sql, nil, nil, nil) == SQLITE_OK else {
                throw LoaderError.message("Fixture WAL SQL")
            }
            #expect(FileManager.default.fileExists(atPath: connection.path + "-wal"))
            let events = try ZcodeLoader.load(database: connection, agents: agents).events
            #expect(events.count == 1)
            #expect(events[0].total == 120)
        }
    }

}

extension ZcodeLoaderTests {
    @Test func transcriptFallbackDoesNotAddCacheTwiceAndTracksModel() throws {
        var model = ""
        #expect(
            try ZcodeLoader.process(line: ["payload": ["modelRef": ["modelId": "tracked"]]], currentModel: &model)
                == nil)
        let event = try ZcodeLoader.process(line: [
            "type": "model_complete", "timestamp": 1700000000123,
            "payload": ["usage": ["inputTokens": 100, "outputTokens": 20, "cacheReadTokens": 80]]
        ], currentModel: &model)
        #expect(event?.total == 120)
        #expect(event?.cache == 80)
        #expect(event?.model == "tracked")
    }

    @Test func ledgerSQLNullTotalFallsBackButExplicitZeroIsPreserved() throws {
        try fixture { connection, agents in
            try database(connection, sql: schema + """
                INSERT INTO model_usage VALUES('null','s','a','null-total',1700000000000,NULL,100,20,80,0,NULL);
                INSERT INTO model_usage VALUES('zero','s','b','zero-total',1700000000000,NULL,100,20,80,0,0);
                INSERT INTO model_usage VALUES('explicit','s','c','explicit-total',1700000000000,NULL,100,20,80,0,150);
                INSERT INTO model_usage VALUES('empty','s','d','empty-total',NULL,NULL,NULL,NULL,0,0,NULL);
                """)
            let row = try #require(SQLite.query(connection,
                sql: "SELECT computed_total_tokens FROM model_usage WHERE id='null'").first)
            #expect(row["computed_total_tokens"] == nil)
            let events = try ZcodeLoader.load(database: connection, agents: agents).events
            #expect(events.count == 2)
            #expect(events.first { $0.model == "null-total" }?.total == 120)
            #expect(events.first { $0.model == "explicit-total" }?.total == 150)
            #expect(events.allSatisfy { $0.input == 100 && $0.output == 20 && $0.cache == 80 })
        }
    }

    @Test func messageNullOrAbsentTotalFallsBackButExplicitZeroIsPreserved() throws {
        for (total, expected) in [(nil, 120), ("null", 120), ("0", nil), ("150", 150)] as [(String?, Int?)] {
            try fixture { connection, agents in
                let value = message.replacingOccurrences(of: "\"total\":120,",
                    with: total.map { "\"total\":\($0)," } ?? "")
                try database(connection, sql: schema + "INSERT INTO message VALUES('m','s','\(value)');")
                let events = try ZcodeLoader.load(database: connection, agents: agents).events
                #expect(events.count == (expected == nil ? 0 : 1))
                #expect(events.first?.total == expected)
                if expected != nil {
                    #expect(events.first?.input == 100)
                    #expect(events.first?.output == 20)
                    #expect(events.first?.cache == 80)
                }
            }
        }
    }

    @Test func transcriptNullOrAbsentTotalFallsBackButExplicitZeroIsPreserved() throws {
        for (total, expected) in [(nil, 120), (NSNull(), 120), (0, nil), (150, 150)] as [(Any?, Int?)] {
            var model = "model"
            var usage: [String: Any] = ["inputTokens": 100, "outputTokens": 20, "cacheReadTokens": 80]
            usage["totalTokens"] = total
            let event = try ZcodeLoader.process(line: ["type": "model_complete", "timestamp": 1700000000000,
                                                       "payload": ["usage": usage]], currentModel: &model)
            #expect(event?.total == expected)
            if expected != nil {
                #expect(event?.input == 100)
                #expect(event?.output == 20)
                #expect(event?.cache == 80)
            }
        }
    }

    @Test func positiveUsageWithNoDateAndUnsupportedSchemaFail() throws {
        try fixture { connection, agents in
            try database(connection, sql: schema + """
                INSERT INTO model_usage VALUES('bad','s','m','model',NULL,NULL,1,1,0,0,2);
                """)
            #expect(throws: (any Error).self) { try ZcodeLoader.load(database: connection, agents: agents) }
            try database(
                connection, sql: "DROP TABLE model_usage; DROP TABLE message; CREATE TABLE unrelated(id TEXT);")
            #expect(throws: (any Error).self) { try ZcodeLoader.load(database: connection, agents: agents) }
        }
    }
    @Test func largerTranscriptReplacesIncompleteDatabase() throws {
        try fixture { connection, agents in
            try database(connection, sql: schema + "INSERT INTO message VALUES('m','s','\(message)');")
            try transcript(agents, session: "s", id: "one", total: 120)
            try transcript(agents, session: "s", id: "missing", total: 30)
            let result = try ZcodeLoader.load(database: connection, agents: agents)
            #expect(result.events.count == 2)
            #expect(result.events.reduce(0) { $0 + $1.total } == 150)
            #expect(result.detail?.contains("1 divergencias") == true)
            #expect(result.detail?.contains("30 tokens") == true)
            #expect(result.detail?.contains("nao exata") == true)
        }
    }

    @Test func equalTotalsKeepDatabaseAndComplementarySourcesAreNotSummed() throws {
        try fixture { connection, agents in
            try database(connection, sql: schema + "INSERT INTO message VALUES('m','s','\(message)');")
            try transcript(agents, session: "s", total: 120)
            var result = try ZcodeLoader.load(database: connection, agents: agents)
            #expect(result.events.count == 1)
            #expect(result.events[0].model == "old-model")
            #expect(result.detail?.contains("0 divergencias") == true)
            // Fonte diferente e complementar nao tem identidade suficiente para somar.
            try transcript(agents, session: "s", total: 200)
            result = try ZcodeLoader.load(database: connection, agents: agents)
            #expect(result.events.count == 1)
            #expect(result.events[0].total == 200)
            #expect(result.detail?.contains("complementares") == true)
        }
    }

    @Test func duplicateTranscriptIDsAndMessageIDsCountOnce() throws {
        try fixture { connection, agents in
            try transcript(agents, session: "s", messageID: "message", id: "first", total: 20)
            try transcript(agents, session: "s", messageID: "message", id: "second", total: 20)
            try FileManager.default.copyItem(at: agents.appendingPathComponent("first/transcript.jsonl"),
                                            to: agents.appendingPathComponent("copy.jsonl"))
            let result = try ZcodeLoader.load(database: connection, agents: agents)
            #expect(result.events.count == 1)
            #expect(result.events[0].total == 20)
        }
    }

    @Test func explicitTranscriptIdentityPreservesAllLedgerSubcalls() throws {
        try fixture { connection, agents in
            try database(connection, sql: schema + """
                INSERT INTO model_usage VALUES('a','s','m','ledger',1700000000000,NULL,10,2,8,0,12);
                INSERT INTO model_usage VALUES('b','s','m','ledger',1700000000000,NULL,20,3,9,0,23);
                """)
            try transcript(agents, session: "s", messageID: "m", total: 999)
            try transcript(agents, session: "s", messageID: "missing", id: "extra", total: 5)
            let result = try ZcodeLoader.load(database: connection, agents: agents)
            #expect(result.events.count == 3)
            #expect(result.events.reduce(0) { $0 + $1.total } == 40)
        }
    }

    @Test func recognizedTranscriptUsageRejectsInvalidNumbersAndMissingDate() throws {
        var model = ""
        for usage: [String: Any] in [
            ["inputTokens": -1], ["inputTokens": "invalid"],
            ["inputTokens": Int.max, "outputTokens": 1],
            ["cacheReadTokens": Int.max, "cacheWriteTokens": 1], ["totalTokens": -1]
        ] {
            #expect(throws: (any Error).self) {
                try ZcodeLoader.process(line: ["type": "model_complete", "timestamp": 1700000000000,
                                               "payload": ["usage": usage]], currentModel: &model)
            }
        }
        #expect(throws: (any Error).self) {
            try ZcodeLoader.process(
                line: ["type": "model_complete", "payload": ["usage": ["inputTokens": 1]]], currentModel: &model)
        }
        #expect(try ZcodeLoader.process(line: ["type": "model_request"], currentModel: &model) == nil)
        #expect(try ZcodeLoader.process(line: ["type": "model_complete"], currentModel: &model) == nil)
    }

    @Test(arguments: [10, 999], [false, true])
    func historicalTranscriptMessageUsesLedgerIdentityAfterFileRemoval(
        historicalTotal: Int, missingSourcePath: Bool
    ) throws {
        try fixture { connection, agents in
            try database(connection, sql: schema)
            try transcript(agents, session: "s", messageID: "m", total: historicalTotal)
            var old = try #require(try ZcodeLoader.load(database: connection, agents: agents).events.first)
            old.metadata?.supersededSourceEventIDs = ["request:a", "request:b"]
            if missingSourcePath { old.metadata?.sourcePath = nil }
            let historical = [old]
            let archive = connection.deletingLastPathComponent().appendingPathComponent("usage.sqlite3")
            try UsageArchive.save(UsageSnapshot(savedAt: Date(), stamps: [:], events: historical), at: archive)
            try FileManager.default.removeItem(at: agents)
            try database(connection, sql: """
                INSERT INTO model_usage VALUES('a','s','m','ledger',1700000000000,NULL,10,2,8,0,12);
                INSERT INTO model_usage VALUES('b','s','m','ledger',1700000000000,NULL,20,3,9,0,23);
                """)
            let result = try ZcodeLoader.load(database: connection, agents: agents, historicalEvents: historical)
            #expect(result.events.count == 2)
            #expect(result.events.reduce(0) { $0 + $1.total } == 35)
            #expect(Set(result.events.compactMap(\.sourceEventID)) == ["request:a", "request:b"])
            #expect(result.events.allSatisfy { $0.model == "ledger" })
            let winner = try #require(result.events.first {
                $0.metadata?.supersededSourceEventIDs?.contains("m") == true
            })
            #expect(winner.metadata?.supersededLegacyFingerprints?.contains(try UsageIdentity.fingerprint(old)) == true)
            try UsageArchive.save(UsageSnapshot(savedAt: Date(), stamps: [:], events: result.events), at: archive)
            let visible = try UsageArchive.events(at: archive)
            #expect(visible.count == 2)
            #expect(visible.reduce(0) { $0 + $1.total } == 35)
            #expect(try SQLite.query(archive, sql: "SELECT COUNT(*) AS count FROM usage_events").first?["count"] == "3")
            let repeated = try ZcodeLoader.load(database: connection, agents: agents,
                                               historicalEvents: historical + visible)
            #expect(repeated.events.count == 2)
            #expect(repeated.events.reduce(0) { $0 + $1.total } == 35)
        }
    }

    @Test func historicalMessageFromDifferentSessionRemainsIndependent() throws {
        try fixture { connection, agents in
            try database(connection, sql: schema)
            try transcript(agents, session: "old-session", messageID: "m", total: 999)
            let historical = try ZcodeLoader.load(database: connection, agents: agents).events
            try FileManager.default.removeItem(at: agents)
            try database(connection, sql: """
                INSERT INTO model_usage VALUES('a','new-session','m','ledger',1700000000000,NULL,10,2,8,0,12);
                """)
            let result = try ZcodeLoader.load(database: connection, agents: agents, historicalEvents: historical)
            #expect(result.events.count == 2)
            #expect(result.events.reduce(0) { $0 + $1.total } == 1011)
            #expect(result.events.allSatisfy { $0.metadata?.supersededSourceEventIDs?.contains("m") != true })
        }
    }

}
