import Foundation
import SQLite3
import Testing
@testable import TokenGraphCore

/// Leitura incremental do Devin: com o cache da recarga anterior, o resultado
/// tem de ser identico ao da leitura completa da mesma fonte (sem o JSON bruto,
/// que o cache nao guarda), e so as linhas novas ou alteradas sao refeitas.
struct DevinIncrementalLoadTests {
    private func withDatabase(_ body: (URL, OpaquePointer) throws -> Void) throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("tg-devin-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appendingPathComponent("sessions.db")
        var pointer: OpaquePointer?
        guard sqlite3_open(url.path, &pointer) == SQLITE_OK, let connection = pointer else {
            throw LoaderError.message("Falha ao abrir fixture Devin")
        }
        defer { sqlite3_close(connection) }
        try run(connection, """
            CREATE TABLE sessions(id TEXT,model TEXT);
            INSERT INTO sessions VALUES('s','modelo');
            CREATE TABLE message_nodes(row_id INTEGER PRIMARY KEY,session_id TEXT,node_id INTEGER,
              parent_node_id INTEGER,chat_message TEXT,created_at INTEGER,metadata TEXT);
            """)
        for index in 1...6 { try insert(connection, row: index, message: "m\(index)", tokens: index) }
        try body(url, connection)
    }

    private func run(_ connection: OpaquePointer, _ sql: String) throws {
        guard sqlite3_exec(connection, sql, nil, nil, nil) == SQLITE_OK else {
            throw LoaderError.message("Falha SQL na fixture Devin: \(String(cString: sqlite3_errmsg(connection)))")
        }
    }

    private func insert(_ connection: OpaquePointer, row: Int, message: String, tokens: Int) throws {
        try run(connection, """
            INSERT INTO message_nodes VALUES(\(row),'s',\(row),NULL,
            '{"role":"assistant","message_id":"\(message)","metadata":{"request_id":"req-\(message)",
            "metrics":{"input_tokens":\(tokens),"output_tokens":1}}}',1789481219,NULL);
            """)
    }

    private func slim(_ events: [TokenEvent]) -> [TokenEvent] {
        events.map { event in
            var copy = event
            copy.dropRawEvidence()
            return copy
        }
    }

    private func cache(from loaded: DevinLoader.Loaded) -> UsageSnapshot {
        var snapshot = UsageSnapshot(savedAt: Date(timeIntervalSince1970: 1), stamps: [:], events: slim(loaded.events))
        snapshot.devinRows = loaded.rows
        return snapshot
    }

    private func expectIncrementalMatchesFull(_ url: URL, cache: UsageSnapshot) throws {
        let full = try DevinLoader.loadIncremental(database: url, previous: nil)
        let incremental = try DevinLoader.loadIncremental(database: url, previous: cache)
        #expect(slim(incremental.events) == slim(full.events))
        #expect(incremental.detail == full.detail)
        #expect(incremental.rows == full.rows)
    }

    @Test func semMudancaReaproveitaTudoEIgualALeituraCompleta() throws {
        try withDatabase { url, _ in
            let first = try DevinLoader.loadIncremental(database: url, previous: nil)
            #expect(first.events.count == 6 && first.rows.count == 6)
            // Evento do cache adulterado: se aparece no resultado, houve reaproveitamento.
            var previous = cache(from: first)
            previous.events[2].model = "adulterado"
            let again = try DevinLoader.loadIncremental(database: url, previous: previous)
            #expect(again.events.map(\.model).filter { $0 == "adulterado" }.count == 1)
            previous.events[2].model = first.events[2].model
            try expectIncrementalMatchesFull(url, cache: previous)
        }
    }

    @Test func linhaAlteradaNovaEApagadaFicamIgualALeituraCompleta() throws {
        try withDatabase { url, connection in
            let previous = cache(from: try DevinLoader.loadIncremental(database: url, previous: nil))
            try run(connection, """
                UPDATE message_nodes SET chat_message=json_set(chat_message,'$.metadata.metrics.input_tokens',99)
                WHERE row_id=3;
                DELETE FROM message_nodes WHERE row_id=5;
                """)
            try insert(connection, row: 7, message: "m7", tokens: 7)
            try expectIncrementalMatchesFull(url, cache: previous)
            let incremental = try DevinLoader.loadIncremental(database: url, previous: previous)
            #expect(incremental.events.contains { $0.sourceEventID == "s:message:m3" && $0.total == 100 })
            #expect(!incremental.events.contains { $0.sourceEventID == "s:message:m5" })
            #expect(incremental.events.contains { $0.sourceEventID == "s:message:m7" })
        }
    }

    @Test func copiasDaMesmaMensagemVoltamAoCaminhoCompleto() throws {
        try withDatabase { url, connection in
            // Linha 8 e copia (mesmo message_id) da linha 2.
            try insert(connection, row: 8, message: "m2", tokens: 2)
            let previous = cache(from: try DevinLoader.loadIncremental(database: url, previous: nil))
            try expectIncrementalMatchesFull(url, cache: previous)
            // Uma das copias muda: nao da para reaproveitar so a outra.
            try run(connection, """
                UPDATE message_nodes SET chat_message=json_set(chat_message,'$.metadata.metrics.input_tokens',2)
                WHERE row_id=8;
                UPDATE message_nodes SET created_at=1789481299 WHERE row_id=8;
                """)
            try expectIncrementalMatchesFull(url, cache: previous)
            // Uma das copias some.
            try run(connection, "DELETE FROM message_nodes WHERE row_id=8")
            try expectIncrementalMatchesFull(url, cache: previous)
            // Copia nova de uma mensagem ja reaproveitada.
            try insert(connection, row: 9, message: "m4", tokens: 4)
            try expectIncrementalMatchesFull(url, cache: previous)
        }
    }

    /// Banco sem coluna de identidade e mensagem sem `message_id`: o evento nao tem id para ser reencontrado
    /// no cache. A linha e refeita da fonte (nem perde o evento, nem obriga a refazer as demais).
    @Test func eventoSemIdentidadeEhRefeitoDaFonteSemPerdaESemRecarregarTudo() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("tg-devin-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appendingPathComponent("sessions.db")
        var pointer: OpaquePointer?
        #expect(sqlite3_open(url.path, &pointer) == SQLITE_OK)
        let connection = try #require(pointer)
        defer { sqlite3_close(connection) }
        try run(connection, """
            CREATE TABLE sessions(id TEXT,model TEXT);
            INSERT INTO sessions VALUES('s','modelo');
            CREATE TABLE message_nodes(row_id INTEGER PRIMARY KEY,session_id TEXT,
              parent_node_id INTEGER,chat_message TEXT,created_at INTEGER,metadata TEXT);
            """)
        for row in 1...4 {
            try run(connection, """
                INSERT INTO message_nodes VALUES(\(row),'s',NULL,
                '{"role":"assistant"\(row <= 2 ? ",\"message_id\":\"m\(row)\"" : ""),"metadata":{"request_id":"req\(row)","metrics":{"input_tokens":\(row * 10),"output_tokens":1}}}',
                178948121\(row),NULL);
                """)
        }
        let first = try DevinLoader.loadIncremental(database: url, previous: nil)
        #expect(first.events.count == 4)
        #expect(first.events.filter { $0.sourceEventID == nil }.count == 2)
        var previous = cache(from: first)
        for index in previous.events.indices { previous.events[index].model = "adulterado" }
        let again = try DevinLoader.loadIncremental(database: url, previous: previous)
        // As duas linhas com id foram reaproveitadas do cache (nao houve recarga completa); as duas
        // sem id foram refeitas da fonte e nao herdam o cache adulterado.
        #expect(again.events.filter { $0.model == "adulterado" }.count == 2)
        #expect(again.events.filter { $0.sourceEventID == nil }.allSatisfy { $0.model != "adulterado" })
        #expect(again.events.count == 4)
        #expect(again.rows == first.rows)
    }

    @Test func leitorOuForcaDiferenteIgnoramOCache() throws {
        try withDatabase { url, _ in
            var previous = cache(from: try DevinLoader.loadIncremental(database: url, previous: nil))
            previous.events[0].model = "adulterado"
            previous.devinReaderVersion = DevinLoader.readerVersion + 1
            let loaded = try DevinLoader.loadIncremental(database: url, previous: previous)
            #expect(!loaded.events.contains { $0.model == "adulterado" })
        }
    }
}
