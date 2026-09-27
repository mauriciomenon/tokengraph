import Foundation
import SQLite3
import Testing
@testable import TokenGraphCore

struct MimoLoaderTests {
    @Test func bancoAusenteDevolveListaVazia() throws {
        let missing = FileManager.default.temporaryDirectory
            .appendingPathComponent("tokengraph-mimo-\(UUID().uuidString)/mimocode.db")
        let result = try MimoLoader.load(database: missing)
        #expect(result.events.isEmpty)
        #expect(result.detail == "Banco MiMoCode ausente.")
    }

    @Test func usoPorPassoSomaCacheNoInRaciocinioNoOutEModeloDaUltimaPergunta() throws {
        try fixture { root in
            let database = root.appendingPathComponent("mimocode.db")
            // time_created em milissegundos; duas mensagens de usuario com
            // modelos diferentes no meio da sessao e tres step-finish.
            try self.database(database, sql: """
                CREATE TABLE message(id TEXT PRIMARY KEY, session_id TEXT NOT NULL, agent_id TEXT NOT NULL\
                 DEFAULT 'main', time_created INTEGER NOT NULL, time_updated INTEGER NOT NULL, data TEXT NOT NULL);\
                CREATE TABLE part(id TEXT PRIMARY KEY, message_id TEXT NOT NULL, session_id TEXT NOT NULL,\
                 time_created INTEGER NOT NULL, time_updated INTEGER NOT NULL, data TEXT NOT NULL);\
                INSERT INTO message VALUES('mu1','s1','main',1790510000000,1790510000000,\
                '{"role":"user","model":{"providerID":"mimo-desktop","modelID":"mimo-pro"}}');\
                INSERT INTO message VALUES('ma1','s1','main',1790510001000,1790510001000,\
                '{"role":"assistant","tokens":{"total":1000}}');\
                INSERT INTO part VALUES('p1','ma1','s1',1790510001000,1790510001000,\
                '{"reason":"tool-calls","type":"step-finish","tokens":{"total":1000,"input":200,"output":50,\
                 "reasoning":30,"cache":{"write":10,"read":710}},"cost":0}');\
                INSERT INTO message VALUES('mu2','s1','main',1790510050000,1790510050000,\
                '{"role":"user","model":{"providerID":"mimo-desktop","modelID":"mimo-flash"}}');\
                INSERT INTO message VALUES('ma2','s1','main',1790510051000,1790510051000,\
                '{"role":"assistant","tokens":{"total":500}}');\
                INSERT INTO part VALUES('p2','ma2','s1',1790510051000,1790510051000,\
                '{"reason":"stop","type":"step-finish","tokens":{"total":500,"input":400,"output":60,\
                 "reasoning":40,"cache":{"write":0,"read":0}},"cost":0}');\
                INSERT INTO part VALUES('p3','ma2','s1',1790510060000,1790510060000,\
                '{"reason":"stop","type":"step-finish","tokens":{"total":0,"input":0,"output":0,\
                 "reasoning":0,"cache":{"write":0,"read":0}},"cost":0}');
                """)
            let result = try MimoLoader.load(database: database)
            // Passo sem consumo positivo fica de fora.
            #expect(result.events.count == 2)
            let first = result.events[0]
            #expect(first.date == Date(timeIntervalSince1970: 1_790_510_001))
            #expect(first.model == "mimo-pro")
            #expect(first.input == 920)
            #expect(first.output == 80)
            #expect(first.cache == 720)
            #expect(first.total == 1000)
            let second = result.events[1]
            #expect(second.model == "mimo-flash")
            #expect(second.total == 500)
        }
    }

    @Test func schemaIncompativelFalhaAlto() throws {
        try fixture { root in
            let database = root.appendingPathComponent("mimocode.db")
            try self.database(database, sql: "CREATE TABLE part(id TEXT);")
            #expect(throws: LoaderError.self) {
                _ = try MimoLoader.load(database: database)
            }
        }
    }

    private func fixture(_ body: (URL) throws -> Void) throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("tokengraph-mimo-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try body(root)
    }

    private func database(_ url: URL, sql setup: String) throws {
        var connection: OpaquePointer?
        guard sqlite3_open(url.path, &connection) == SQLITE_OK, let connection else {
            throw LoaderError.message("fixture: nao abriu o banco")
        }
        defer { sqlite3_close(connection) }
        guard sqlite3_exec(connection, setup, nil, nil, nil) == SQLITE_OK else {
            throw LoaderError.message("fixture: \(String(cString: sqlite3_errmsg(connection)))")
        }
    }
}
