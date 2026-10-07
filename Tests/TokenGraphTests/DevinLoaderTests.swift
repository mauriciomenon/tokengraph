import Foundation
import SQLite3
import Testing
@testable import TokenGraphCore

struct DevinLoaderTests {
    @Test func bancoAusenteDevolveListaVazia() throws {
        let missing = FileManager.default.temporaryDirectory
            .appendingPathComponent("tokengraph-devin-\(UUID().uuidString)/sessions.db")
        let result = try DevinLoader.load(database: missing)
        #expect(result.events.isEmpty)
        #expect(result.detail == "Banco Devin ausente.")
    }

    @Test func usoPorRespostaSomaCacheNoInputEEscolheModeloDaSessao() throws {
        try fixture { root in
            let database = root.appendingPathComponent("sessions.db")
            try self.database(database, sql: """
                CREATE TABLE sessions(id TEXT, working_directory TEXT, backend_type TEXT, model TEXT,\
                 agent_mode TEXT, created_at INTEGER, last_activity_at INTEGER, title TEXT);\
                INSERT INTO sessions VALUES('s1','/tmp','windsurf','fusion-claude-fable-5-1-medium',\
                'bypass',1789481219,1789566905,'titulo');\
                CREATE TABLE message_nodes(row_id INTEGER PRIMARY KEY, session_id TEXT, node_id INTEGER,\
                 parent_node_id INTEGER, chat_message TEXT, created_at INTEGER, metadata TEXT);\
                INSERT INTO message_nodes VALUES(1,'s1',1,NULL,\
                '{"message_id":"m1","role":"user","content":"pergunta"}',1789481218,NULL);\
                INSERT INTO message_nodes VALUES(2,'s1',2,1,\
                '{"message_id":"m2","role":"assistant","content":"resposta","metadata":{"metrics":\
                {"ttft_ms":4603,"input_tokens":289,"output_tokens":736,"cache_read_tokens":159488,\
                "cache_creation_tokens":null}}}',1789481219,NULL);\
                INSERT INTO message_nodes VALUES(3,'s1',3,2,\
                '{"message_id":"m3","role":"assistant","content":"vazia","metadata":{"metrics":\
                {"ttft_ms":10,"input_tokens":0,"output_tokens":0,"cache_read_tokens":0,\
                "cache_creation_tokens":null}}}',1789481220,NULL);
                """)
            let result = try DevinLoader.load(database: database)
            #expect(result.events.count == 1)
            let event = result.events[0]
            #expect(event.date == Date(timeIntervalSince1970: 1_789_481_219))
            #expect(event.model == "fusion-claude-fable-5-1-medium")
            #expect(event.input == 289 + 159_488)
            #expect(event.output == 736)
            #expect(event.cache == 159_488)
            #expect(event.total == 289 + 159_488 + 736)
        }
    }

    @Test func modeloEfetivoPorRespostaVenceOModeloDaSessao() throws {
        try fixture { root in
            let database = root.appendingPathComponent("sessions.db")
            try self.database(database, sql: """
                CREATE TABLE sessions(id TEXT, model TEXT, created_at INTEGER);\
                INSERT INTO sessions VALUES('s1','swe-2-high',1789481219);\
                CREATE TABLE message_nodes(row_id INTEGER PRIMARY KEY, session_id TEXT, chat_message TEXT,\
                 created_at INTEGER);\
                INSERT INTO message_nodes VALUES(1,'s1','{"message_id":"m1","role":"assistant","metadata":\
                {"metrics":{"input_tokens":100,"output_tokens":40},"generation_model":\
                "claude-opus-5-5-medium"}}',1789481219);\
                INSERT INTO message_nodes VALUES(2,'s1','{"message_id":"m2","role":"assistant","metadata":\
                {"metrics":{"input_tokens":200,"output_tokens":60},"generation_model":\
                "gemini-3-8-flash-medium"}}',1789481220);\
                INSERT INTO message_nodes VALUES(3,'s1','{"message_id":"m3","role":"assistant","metadata":\
                {"metrics":{"input_tokens":300,"output_tokens":80},"generation_model":"compactor"}}',1789481221);\
                INSERT INTO message_nodes VALUES(4,'s1','{"message_id":"m4","role":"assistant","metadata":\
                {"metrics":{"input_tokens":400,"output_tokens":90}}}',1789481222);\
                INSERT INTO message_nodes VALUES(5,'s1','{"message_id":"m5","role":"assistant","metadata":\
                {"metrics":{"input_tokens":500,"output_tokens":70},"generation_model":""}}',1789481223);
                """)
            let result = try DevinLoader.load(database: database)
            #expect(result.events.count == 5)
            #expect(result.events.map(\.model) == [
                "claude-opus-5-5-medium",
                "gemini-3-8-flash-medium",
                "compactor",
                "swe-2-high",
                "swe-2-high"
            ])
            #expect(result.detail.contains("sem atribuir o consumo auxiliar ao modelo da sessao: 1"))
        }
    }

    @Test func mensagemMalformadaOuSemSessaoNaoInterrompeImportacao() throws {
        try fixture { root in
            let database = root.appendingPathComponent("sessions.db")
            try self.database(database, sql: """
                CREATE TABLE sessions(id TEXT, model TEXT, created_at INTEGER);\
                CREATE TABLE message_nodes(row_id INTEGER PRIMARY KEY, session_id TEXT, chat_message TEXT,\
                 created_at INTEGER);\
                INSERT INTO message_nodes VALUES(1,'s1','nao e json',1789481217);\
                INSERT INTO message_nodes VALUES(2,'s1','{"message_id":"m2","role":"assistant",\
                "metadata":{"metrics":{"input_tokens":100,"output_tokens":40}}}',1789481219);\
                INSERT INTO message_nodes VALUES(3,'fantasma','{"message_id":"m3","role":"assistant",\
                "metadata":{"metrics":{"input_tokens":10,"output_tokens":5}}}',1789481300);
                """)
            let result = try DevinLoader.load(database: database)
            #expect(result.events.count == 2)
            #expect(result.events[0].model == "")
            #expect(result.events[1].model == "")
            #expect(result.events.map(\.total) == [140, 15])
        }
    }

    @Test func schemaFuturoGeraErroClaro() throws {
        try fixture { root in
            let database = root.appendingPathComponent("sessions.db")
            try self.database(database, sql: """
                CREATE TABLE sessions(id TEXT, model TEXT);\
                CREATE TABLE message_nodes(row_id INTEGER PRIMARY KEY, session_id TEXT, created_at INTEGER);
                """)
            #expect(throws: LoaderError.self) {
                _ = try DevinLoader.load(database: database)
            }
        }
    }

    @Test func bancoAbertoEmWALContinuaLegivelDuranteEscrita() throws {
        try fixture { root in
            let database = root.appendingPathComponent("sessions.db")
            var connection: OpaquePointer?
            let open = sqlite3_open(database.path, &connection)
            guard open == SQLITE_OK, let connection else {
                throw LoaderError.message("Falha ao abrir banco de teste")
            }
            defer { sqlite3_close(connection) }
            let setup = """
                PRAGMA journal_mode=WAL;\
                CREATE TABLE sessions(id TEXT, model TEXT);\
                CREATE TABLE message_nodes(row_id INTEGER PRIMARY KEY, session_id TEXT, chat_message TEXT,\
                created_at INTEGER);\
                INSERT INTO sessions VALUES('s1','fusion-claude');\
                INSERT INTO message_nodes VALUES(1,'s1','{"message_id":"m1","role":"assistant",\
                "metadata":{"metrics":{"input_tokens":200,"output_tokens":50}}}',1789481219);
                """
            guard sqlite3_exec(connection, setup, nil, nil, nil) == SQLITE_OK else {
                throw LoaderError.message("Falha no SQL de teste ao manter banco aberto")
            }
            let result = try DevinLoader.load(database: database)
            #expect(result.events.count == 1)
            #expect(result.events[0].total == 250)
        }
    }

    func fixture(_ body: (URL) throws -> Void) throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(
            "tokengraph-devin-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer {
            do { try FileManager.default.removeItem(at: root) } catch {
                Issue.record("Falha ao remover fixture Devin")
            }
        }
        try body(root)
    }

    func database(_ path: URL, sql: String) throws {
        var connection: OpaquePointer?
        let result = sqlite3_open(path.path, &connection)
        defer { sqlite3_close(connection) }
        guard result == SQLITE_OK else { throw LoaderError.message("Falha ao abrir banco de teste") }
        guard sqlite3_exec(connection, sql, nil, nil, nil) == SQLITE_OK else {
            throw LoaderError.message("Falha no SQL de teste")
        }
    }

    @Test func prazoDeLeituraCresceComOBanco() throws {
        let arquivo = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: arquivo) }
        #expect(FileManager.default.createFile(atPath: arquivo.path, contents: nil))
        let handle = try FileHandle(forWritingTo: arquivo)
        try handle.truncate(atOffset: 2_400_000_000)
        try handle.close()
        #expect(DevinLoader.readTimeout(for: arquivo) == .seconds(270))
        #expect(DevinLoader.readTimeout(for: arquivo.appendingPathExtension("ausente")) == .seconds(30))
    }
}
