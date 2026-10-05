import Foundation
import SQLite3
import Testing
@testable import TokenGraphCore

struct DatabaseLoaderTests {
    @Test func snapshotWALReopensReadOnly() throws {
        try fixture { root in
            let source = root.appendingPathComponent("source.db")
            try database(
                source,
                sql: "PRAGMA journal_mode=WAL; CREATE TABLE sessions(id INTEGER); INSERT INTO sessions VALUES(1);")
            let copy = try SQLite.onlineBackup(of: source)
            defer {
                do { try FileManager.default.removeItem(at: copy.deletingLastPathComponent()) } catch {
                    Issue.record("Falha ao remover copia de teste")
                }
            }
            #expect(try SQLite.query(copy, sql: "SELECT id FROM sessions").first?["id"] == "1")
            #expect(try SQLite.query(source, sql: "PRAGMA journal_mode").first?["journal_mode"] == "wal")
        }
    }
    private func fixture(_ body: (URL) throws -> Void) throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(
            "tokengraph-db-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer {
            do { try FileManager.default.removeItem(at: root) } catch {
                Issue.record("Falha ao remover fixture SQLite")
            }
        }
        try body(root)
    }

    private func database(_ path: URL, sql: String) throws {
        var connection: OpaquePointer?
        let result = sqlite3_open(path.path, &connection)
        defer { sqlite3_close(connection) }
        guard result == SQLITE_OK else { throw LoaderError.message("Falha ao abrir banco de teste") }
        guard sqlite3_exec(connection, sql, nil, nil, nil) == SQLITE_OK else {
            throw LoaderError.message("Falha no SQL de teste")
        }
    }

    @Test func hermesModelsReconcileAndAuxiliaryAddsOnce() throws {
        try fixture { root in
            let connection = root.appendingPathComponent("state.db")
            try database(connection, sql: """
                CREATE TABLE sessions(id TEXT, model TEXT, started_at REAL, ended_at REAL,\
                 input_tokens INTEGER, output_tokens INTEGER, cache_read_tokens INTEGER,\
                 cache_write_tokens INTEGER);
                INSERT INTO sessions VALUES('s','original',1700000000,1700100000,100,20,50,0);
                CREATE TABLE session_model_usage(session_id TEXT, model TEXT, task TEXT,\
                 input_tokens INTEGER, output_tokens INTEGER, cache_read_tokens INTEGER,\
                 cache_write_tokens INTEGER);
                INSERT INTO session_model_usage VALUES('s','a','',60,10,30,0),('s','b','',40,10,20,0),('s',\
                'aux','title',5,2,0,0);
                """)
            let result = try HermesLoader.load(database: connection)
            #expect(result.events.count == 3)
            #expect(result.events.reduce(0) { $0 + $1.total } == 177)
            #expect(result.events.allSatisfy { $0.date.timeIntervalSince1970 == 1700100000 })
            #expect(result.detail.contains("horarios de chamadas indisponiveis"))
        }
    }

    @Test func hermesOldSchemaUsesStartAndReportsMissingDate() throws {
        try fixture { root in
            let connection = root.appendingPathComponent("state.db")
            try database(connection, sql: """
                CREATE TABLE sessions(id TEXT, started_at REAL, input_tokens INTEGER, output_tokens INTEGER);
                INSERT INTO sessions VALUES('s',1700000000,10,2),('bad',NULL,10,2);
                """)
            let result = try HermesLoader.load(database: connection)
            #expect(result.events.count == 1)
            #expect(result.events[0].date.timeIntervalSince1970 == 1700000000)
            #expect(result.detail.contains("1 sessoes omitidas"))
        }
    }

    @Test func hermesRotasDeCobrancaDistintasPersistemSemConflito() throws {
        try fixture { root in
            let source = root.appendingPathComponent("state.db")
            try database(source, sql: """
                CREATE TABLE sessions(id TEXT, started_at REAL, input_tokens INTEGER, output_tokens INTEGER);
                INSERT INTO sessions VALUES('s',1700000000,30,3);
                CREATE TABLE session_model_usage(session_id TEXT,model TEXT,task TEXT,
                  billing_provider TEXT,billing_base_url TEXT,billing_mode TEXT,
                  input_tokens INTEGER,output_tokens INTEGER);
                INSERT INTO session_model_usage VALUES
                  ('s','modelo','','a','https://a.example','api',10,1),
                  ('s','modelo','','b','https://b.example','api',20,2);
                """)
            let first = try HermesLoader.load(database: source).events
            #expect(first.count == 2)
            #expect(Set(first.compactMap(\.sourceEventID)).count == 2)
            #expect(first.reduce(0) { $0 + $1.total } == 33)
            let archive = root.appendingPathComponent("usage.sqlite3")
            try UsageArchive.save(UsageSnapshot(savedAt: Date(), stamps: [:], events: first), at: archive)
            let repeated = try HermesLoader.load(database: source, historicalEvents: first).events
            try UsageArchive.save(UsageSnapshot(savedAt: Date(), stamps: [:], events: repeated), at: archive)
            #expect(try UsageArchive.events(at: archive).reduce(0) { $0 + $1.total } == 33)
        }
    }

    @Test func devinRequestCompartilhadoNaoUneMensagensDistintas() throws {
        try fixture { root in
            let source = root.appendingPathComponent("sessions.db")
            try database(source, sql: """
                CREATE TABLE sessions(id TEXT, model TEXT);
                INSERT INTO sessions VALUES('s','modelo');
                CREATE TABLE message_nodes(id TEXT, session_id TEXT, created_at REAL, chat_message TEXT);
                INSERT INTO message_nodes VALUES
                  ('a','s',1700000000,'{"metadata":{"request_id":"r","metrics":{"input_tokens":10}}}'),
                  ('b','s',1700000001,'{"metadata":{"request_id":"r","metrics":{"input_tokens":20}}}');
                """)
            let events = try DevinLoader.load(database: source).events
            #expect(Set(events.compactMap(\.sourceEventID)).count == 2)
            #expect(events.allSatisfy { $0.metadata?.requestID == "r" })
            let archive = root.appendingPathComponent("usage.sqlite3")
            try UsageArchive.save(UsageSnapshot(savedAt: Date(), stamps: [:], events: events), at: archive)
            #expect(try UsageArchive.events(at: archive).reduce(0) { $0 + $1.total } == 30)
        }
    }

    @Test func bitoRequestCompartilhadoPreservaChamadasSemIDUnico() throws {
        try fixture { root in
            let source = root.appendingPathComponent("bito.db")
            try database(source, sql: """
                CREATE TABLE llm_request_tracking(request_id TEXT,session_id TEXT,timestamp INTEGER,
                  input_tokens INTEGER,output_tokens INTEGER,success INTEGER);
                INSERT INTO llm_request_tracking VALUES
                  ('r','s',1700000000000,10,1,1),('r','s',1700000000001,20,2,1);
                """)
            let events = try BitoWingmanLoader.load(database: source).events
            #expect(events.count == 2)
            #expect(events.allSatisfy { $0.sourceEventID == nil && $0.metadata?.requestID == "r" })
            let archive = root.appendingPathComponent("usage.sqlite3")
            for _ in 0..<2 {
                try UsageArchive.save(UsageSnapshot(savedAt: Date(), stamps: [:], events: events), at: archive)
            }
            #expect(try UsageArchive.events(at: archive).reduce(0) { $0 + $1.total } == 33)
        }
    }

    @Test func openCodeMultipleDatabasesDeduplicateAndKeepExplicitTotal() throws {
        try fixture { root in
            for (name, extra) in [
                ("opencode.db", ""), ("opencode-prod.db", "INSERT INTO message VALUES('two','s', '\(message)');")
            ] {
                try database(root.appendingPathComponent(name), sql: """
                    CREATE TABLE message(id TEXT, session_id TEXT, data TEXT);
                    INSERT INTO message VALUES('one','s','\(message)');
                    \(extra)
                    """)
            }
            let events = try OpenCodeLoader.load(root: root)
            #expect(events.count == 2)
            #expect(events.allSatisfy { $0.input == 17 && $0.output == 3 && $0.cache == 7 && $0.total == 25 })
        }
    }

    private var message: String {
        #"{"time":{"created":1700000000001},"tokens":{"input":10,"output":3,"cache":{"read":5,"write":2},"total":25}}"#
    }

    @Test func openCodeMixedSessionsAvoidAggregateDuplication() throws {
        try fixture { root in
            try database(root.appendingPathComponent("opencode.db"), sql: """
                CREATE TABLE message(id TEXT, session_id TEXT, data TEXT);
                INSERT INTO message VALUES('m','covered','\(message)');
                CREATE TABLE session(id TEXT, time_updated REAL, tokens_input INTEGER, tokens_output INTEGER);
                INSERT INTO session VALUES('covered',1700000000001,100,100),('uncovered',1700000000001,5,2);
                """)
            let events = try OpenCodeLoader.load(root: root)
            #expect(events.count == 2)
            #expect(events.reduce(0) { $0 + $1.total } == 32)
        }
    }

    @Test func openCodeBrokenSourceFailsInsteadOfPartialSuccess() throws {
        try fixture { root in
            try database(
                root.appendingPathComponent("opencode.db"),
                sql: "CREATE TABLE message(id TEXT, session_id TEXT, data TEXT);")
            try Data("invalid".utf8).write(to: root.appendingPathComponent("opencode-prod.db"))
            #expect(throws: (any Error).self) { try OpenCodeLoader.load(root: root) }
        }
    }

    @Test func openCodeRejectsMissingDatesNegativeAndOverflowCounters() throws {
        #expect(throws: (any Error).self) { try OpenCodeLoader.event(["tokens": ["input": 1]]) }
        #expect(throws: (any Error).self) { try OpenCodeLoader.event(["tokens": ["input": -1]]) }
        #expect(throws: (any Error).self) { try DatabaseUsage.sum([Int.max, 1]) }
    }

    @Test func openCodeNullFieldsDeriveTotalFromComponents() throws {
        try fixture { root in
            try database(root.appendingPathComponent("opencode.db"), sql: """
                CREATE TABLE message(id TEXT, session_id TEXT, data TEXT);
                INSERT INTO message VALUES('a','s','{"time":{"created":1700000000001},"tokens":{"input":10,\
                "output":null,"total":null,"cache":{"read":5,"write":null}}}');
                INSERT INTO message VALUES('b','s','{"time":{"created":1700000000001},\
                "tokens":{"input":null,"output":3,"total":null,"cache":null}}');
                """)
            let events = try OpenCodeLoader.load(root: root)
            #expect(events.count == 2)
            #expect(events.reduce(0) { $0 + $1.total } == 18)
            #expect(events.reduce(0) { $0 + $1.cache } == 5)
        }
    }

    @Test func openCodeReasoningRestoresCompleteOutput() throws {
        for (input, output, reasoning, total) in [
            (85270, -12, 340, 85598), (91275, -213, 1304, 92366), (98703, -117, 1158, 99744), (10, 3, 2, 15)
        ] {
            let event = try OpenCodeLoader.event([
                "time": ["created": 1_700_000_000_001],
                "tokens": ["input": input, "output": output, "total": total, "reasoning": reasoning]
            ])
            #expect(event?.output == output + reasoning)
            #expect(event?.total == total)
            #expect(event?.input == input)
        }
    }

    @Test func openCodeReasoningRejectsInvalidSumAndOverflow() throws {
        for (output, reasoning) in [(-5, 2), (2, -1), (Int.max, 1)] {
            #expect(throws: (any Error).self) {
                try OpenCodeLoader.event(["tokens": ["output": output, "reasoning": reasoning]])
            }
        }
    }
}
