import Foundation
import SQLite3
import Testing
@testable import TokenGraphCore

/// Fixtures sinteticas de bancos e shutdowns, isoladas dos dados do usuario.
struct CopilotLoaderTests {
    private static let usageSchema = """
        CREATE TABLE assistant_usage_events(
            id INTEGER, session_id TEXT, turn_index INTEGER, agent_id TEXT,
            model TEXT, created_at TEXT, input_tokens INTEGER, output_tokens INTEGER,
            cache_read_tokens INTEGER, cache_write_tokens INTEGER, reasoning_tokens INTEGER
        );
        """

    private static let metadataSchema = """
        CREATE TABLE sessions(id TEXT PRIMARY KEY, model TEXT, created_at TEXT, updated_at TEXT);
        """

    @Test func sessionsDeMetadadosNaoEConfundidaComTotaisLegados() throws {
        try fixture(sql: Self.usageSchema + Self.metadataSchema, rows: """
            INSERT INTO sessions VALUES ('s1', 'gpt-6', '2026-10-03T10:00:00Z', '2026-10-03T11:00:00Z');
            INSERT INTO assistant_usage_events VALUES
                (1, 's1', 0, NULL, 'gpt-6', '2026-10-03T10:00:01Z', 1000, 200, 600, 300, 150);
            """) { databaseURL in
            let loaded = try CopilotLoader.load(database: databaseURL)
            #expect(loaded.events.map(\.total) == [1200])
            #expect(loaded.events.map(\.cache) == [900])
            #expect(!loaded.detail.contains("aviso"))
        }
    }

    @Test func metadadosSemFonteDeConsumoContinuamErroExplicito() throws {
        try fixture(sql: Self.metadataSchema) { databaseURL in
            #expect(throws: LoaderError.self) { try CopilotLoader.load(database: databaseURL) }
        }
    }

    @Test func chamadasDetalhadasNaoSomamCacheNemRaciocinioNovamente() throws {
        try fixture(sql: Self.usageSchema, rows: """
            INSERT INTO assistant_usage_events VALUES
                (1, 's1', 0, NULL, 'gpt-6', '2026-10-03T10:00:01Z', 1000, 200, 600, 300, 150),
                (2, 's1', 0, NULL, 'gpt-6', '2026-10-03T10:00:02Z', 2000, 300, 1000, 500, 250),
                (2, 's1', 0, NULL, 'gpt-6', '2026-10-03T10:00:02Z', 2000, 300, 1000, 500, 250);
            """) { databaseURL in
            let loaded = try CopilotLoader.load(database: databaseURL)
            #expect(loaded.events.count == 2)
            #expect(loaded.events.map(\.input) == [1000, 2000])
            #expect(loaded.events.map(\.output) == [200, 300])
            #expect(loaded.events.map(\.cache) == [900, 1500])
            #expect(loaded.events.map(\.total) == [1200, 2300])
        }
    }
    private static let schema = """
        CREATE TABLE sessions(
            id TEXT, title TEXT, session_type TEXT, mode TEXT, model TEXT,
            created_at TEXT, updated_at TEXT,
            total_input_tokens INTEGER, total_output_tokens INTEGER,
            total_cached_tokens INTEGER, total_reasoning_tokens INTEGER
        );
        """

    @Test func sessaoDoCopilotViraEventoComCacheNoIN() throws {
        try fixture(rows: """
            INSERT INTO sessions VALUES(
                's1', 'sessao', 'chat', 'agent', 'claude-sonnet-4-6',
                '2026-10-03T10:00:00.000Z', '2026-10-03T11:00:00.000Z',
                1000, 200, 4000, 50);
            """) { databaseURL in
            let loaded = try CopilotLoader.load(database: databaseURL)
            #expect(loaded.events.count == 1)
            let evento = try #require(loaded.events.first)
            #expect(evento.tool == .copilot)
            #expect(evento.model == "claude-sonnet-4-6")
            // Cache separado do input, como Claude e Pi: entra no IN.
            #expect(evento.input == 1000 + 4000, "cache fora do IN: \(evento.input)")
            #expect(evento.cache == 4000)
            // Raciocinio entra no OUT.
            #expect(evento.output == 200 + 50, "raciocinio fora do OUT: \(evento.output)")
            #expect(evento.total == 1000 + 4000 + 200 + 50)
            #expect(Calendar(identifier: .gregorian).component(.year, from: evento.date) == 2026)
        }
    }

    @Test func sessaoSemUsoNaoViraEvento() throws {
        try fixture(rows: """
            INSERT INTO sessions VALUES(
                's2', 'vazia', 'chat', 'agent', 'gpt-5',
                '2026-10-03T10:00:00.000Z', '2026-10-03T10:00:00.000Z',
                0, 0, 0, 0);
            """) { databaseURL in
            let carregado = try CopilotLoader.load(database: databaseURL)
            #expect(carregado.events.isEmpty)
        }
    }

    @Test func schemaDesconhecidoFalhaAlto() throws {
        try fixture(sql: "CREATE TABLE outra(id INTEGER);") { databaseURL in
            #expect(throws: (any Error).self) { try CopilotLoader.load(database: databaseURL) }
        }
    }

    @Test func walAbertoParticipaDaLeitura() throws {
        try fixture(sql: Self.usageSchema) { databaseURL in
            var connection: OpaquePointer?
            #expect(sqlite3_open(databaseURL.path, &connection) == SQLITE_OK)
            defer { sqlite3_close(connection) }
            #expect(sqlite3_exec(connection,
                "PRAGMA journal_mode=WAL; PRAGMA wal_autocheckpoint=0;", nil, nil, nil) == SQLITE_OK)
            #expect(sqlite3_exec(connection, """
                INSERT INTO assistant_usage_events VALUES
                    (1, 's1', 0, NULL, 'gpt-6', '2026-10-03T10:00:01Z', 1000, 200, 600, 300, 150);
                """, nil, nil, nil) == SQLITE_OK)
            #expect(FileManager.default.fileExists(atPath: databaseURL.path + "-wal"))
            let loaded = try CopilotLoader.load(database: databaseURL)
            #expect(loaded.events.map(\.total) == [1200])
        }
    }

    @Test func shutdownCompletaMigracaoParcialSemRepetirChamadas() throws {
        try fixture(sql: Self.usageSchema, rows: """
            INSERT INTO assistant_usage_events VALUES
                (1, 's1', 0, NULL, 'gpt-6', '2026-10-03T10:00:01Z', 1000, 200, 600, 300, 150);
            """) { databaseURL in
            let file = databaseURL.deletingLastPathComponent().appendingPathComponent("events.jsonl")
            try writeEvents([
                start("s1", at: "2026-10-03T10:00:00Z"),
                shutdown(at: "2026-10-03T10:01:00Z", input: 3000, output: 500, cache: 1600, cacheWrite: 800)
            ], to: file)
            let loaded = try CopilotLoader.load(roots: [databaseURL, file, file])
            #expect(loaded.events.map(\.input) == [1000, 2000])
            #expect(loaded.events.map(\.output) == [200, 300])
            #expect(loaded.events.map(\.cache) == [900, 1500])
            #expect(!loaded.detail.contains("aviso"))
        }
    }

    @Test func resumePreservaSegmentoAntigoEModeloSemChamadasDetalhadas() throws {
        try fixture(sql: Self.usageSchema, rows: """
            INSERT INTO assistant_usage_events VALUES
                (1, 's1', 0, NULL, 'gpt-6', '2026-10-03T11:00:01Z', 2000, 300, 1000, 500, 250);
            """) { databaseURL in
            let file = databaseURL.deletingLastPathComponent().appendingPathComponent("events.jsonl")
            try writeEvents([
                start("s1", at: "2026-10-03T10:00:00Z"),
                shutdown(at: "2026-10-03T10:01:00Z", input: 1000, output: 200, cache: 600),
                ["type": "session.resume", "timestamp": "2026-10-03T11:00:00Z", "data": [:]],
                shutdown(at: "2026-10-03T11:01:00Z", input: 2000, output: 300, cache: 1000, cacheWrite: 500),
                ["type": "session.shutdown", "timestamp": "2026-10-03T11:01:00Z", "data": ["modelMetrics": [
                    "other": ["usage": ["inputTokens": 400, "outputTokens": 50, "cacheReadTokens": 20]]
                ]]]
            ], to: file)
            let loaded = try CopilotLoader.load(roots: [databaseURL, file])
            #expect(loaded.events.count == 3)
            #expect(loaded.events.reduce(0) { $0 + $1.input } == 3400)
            #expect(loaded.events.reduce(0) { $0 + $1.output } == 550)
            #expect(Set(loaded.events.map(\.model)) == ["gpt-6", "other"])
        }
    }

    @Test func fontesSobrepostasEShutdownMenorGeramAvisoSemInflarUso() throws {
        try fixture(sql: Self.usageSchema, rows: """
            INSERT INTO assistant_usage_events VALUES
                (1, 's1', 0, NULL, 'gpt-6', '2026-10-03T10:00:01Z', 1000, 200, 600, 300, 150);
            """) { databaseURL in
            let root = databaseURL.deletingLastPathComponent()
            let mirror = root.appendingPathComponent("session-store.db")
            try FileManager.default.copyItem(at: databaseURL, to: mirror)
            let file = root.appendingPathComponent("events.jsonl")
            try writeEvents([
                start("s1", at: "2026-10-03T10:00:00Z"),
                shutdown(at: "2026-10-03T10:01:00Z", input: 900, output: 200, cache: 600)
            ], to: file)
            let loaded = try CopilotLoader.load(roots: [root, databaseURL, mirror, file])
            #expect(loaded.events.map(\.total) == [1200])
            #expect(loaded.detail.contains("Acumulado menor"))
        }
    }

    @Test func totalLegadoCompletaHistoricoNaMesmaSessao() throws {
        try fixture(sql: Self.usageSchema + Self.schema, rows: """
            INSERT INTO assistant_usage_events VALUES
                (1, 's1', 0, NULL, 'gpt-6', '2026-10-03T10:00:01Z', 1000, 200, 600, 300, 150);
            INSERT INTO sessions VALUES
                ('s1', '', '', '', 'gpt-6', '2026-10-03T10:00:00Z', NULL, 2100, 500, 900, 0);
            """) { databaseURL in
            let loaded = try CopilotLoader.load(database: databaseURL)
            #expect(loaded.events.count == 2)
            #expect(loaded.events.reduce(0) { $0 + $1.input } == 3000)
            #expect(loaded.events.reduce(0) { $0 + $1.output } == 500)
        }
    }

    @Test func copiaZeradaNaoBloqueiaChamadaFinalEBackupsNaoEntram() throws {
        try fixture(sql: Self.usageSchema, rows: """
            INSERT INTO assistant_usage_events VALUES
                (1, 's1', 0, NULL, 'gpt-6', '2026-10-03T10:00:01Z', 0, 0, 0, 0, 0);
            """) { databaseURL in
            let root = databaseURL.deletingLastPathComponent()
            let final = root.appendingPathComponent("session-store.db")
            try FileManager.default.copyItem(at: databaseURL, to: final)
            try database(final, sql: """
                UPDATE assistant_usage_events SET input_tokens=1000, output_tokens=200,
                    cache_read_tokens=600, cache_write_tokens=300;
                """)
            let backup = root.appendingPathComponent("backups", isDirectory: true)
            try FileManager.default.createDirectory(at: backup, withIntermediateDirectories: true)
            let backupDatabase = backup.appendingPathComponent("data.db")
            try FileManager.default.copyItem(at: final, to: backupDatabase)
            try database(backupDatabase, sql: "UPDATE assistant_usage_events SET session_id='backup';")
            let loaded = try CopilotLoader.load(roots: [root])
            #expect(loaded.events.map(\.total) == [1200])
            #expect(loaded.events.map(\.cache) == [900])
        }
    }

    @Test(arguments: ["'invalid'", "9223372036854775808", "NULL"])
    func contadorDetalhadoInvalidoNaoViraZero(input: String) throws {
        try fixture(sql: Self.usageSchema, rows: """
            INSERT INTO assistant_usage_events VALUES
                (1, 's1', 0, NULL, 'gpt-6', '2026-10-03T10:00:01Z', \(input), 200, 0, 0, 0);
            """) { databaseURL in
            #expect(throws: LoaderError.self) { try CopilotLoader.load(database: databaseURL) }
        }
    }

    @Test func somaDeContadoresNaoPodeEstourarLimite() throws {
        try fixture(sql: Self.usageSchema, rows: """
            INSERT INTO assistant_usage_events VALUES
                (1, 's1', 0, NULL, 'gpt-6', '2026-10-03T10:00:01Z', \(Int.max), 1, 0, 0, 0);
            """) { databaseURL in
            #expect(throws: LoaderError.self) { try CopilotLoader.load(database: databaseURL) }
        }
    }

    @Test(arguments: ["'invalid'", "-100"])
    func componenteInvalidoDeCacheNaoECompensadoPeloOutro(cacheRead: String) throws {
        try fixture(sql: Self.usageSchema, rows: """
            INSERT INTO assistant_usage_events VALUES
                (1, 's1', 0, NULL, 'gpt-6', '2026-10-03T10:00:01Z', 1000, 200, \(cacheRead), 300, 0);
            """) { databaseURL in
            #expect(throws: LoaderError.self) { try CopilotLoader.load(database: databaseURL) }
        }
    }

    private func start(_ session: String, at timestamp: String) -> [String: Any] {
        ["type": "session.start", "timestamp": timestamp, "data": ["sessionId": session, "startTime": timestamp]]
    }

    private func shutdown(
        at timestamp: String, input: Int, output: Int, cache: Int, cacheWrite: Int = 0
    ) -> [String: Any] {
        ["type": "session.shutdown", "timestamp": timestamp, "data": ["modelMetrics": [
            "gpt-6": ["usage": ["inputTokens": input, "outputTokens": output,
                "cacheReadTokens": cache, "cacheWriteTokens": cacheWrite, "reasoningTokens": 150]]
        ]]]
    }

    private func fixture(sql: String? = nil, rows: String = "", _ body: (URL) throws -> Void) throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("tokengraph-copilot-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer {
            do { try FileManager.default.removeItem(at: root) } catch {
                Issue.record("Falha ao remover fixture do Copilot")
            }
        }
        let databaseURL = root.appendingPathComponent("data.db")
        try database(databaseURL, sql: (sql ?? Self.schema) + rows)
        try body(databaseURL)
    }

}

extension CopilotLoaderTests {
    @Test(arguments: ["inputTokens", "outputTokens", "cacheReadTokens", "cacheWriteTokens"],
        ["true", "1.25", "\"invalid\"", "9223372036854775808", "-1"])
    func contadorShutdownInvalidoNaoViraConsumo(column: String, rawValue: String) throws {
        try fixture(sql: Self.usageSchema) { databaseURL in
            let parsed = try JSONSerialization.jsonObject(with: Data("[\(rawValue)]".utf8))
            let value = try #require((parsed as? [Any])?.first)
            var usage: [String: Any] = ["inputTokens": 1000, "outputTokens": 200,
                "cacheReadTokens": 0, "cacheWriteTokens": 0]
            usage[column] = value
            let file = databaseURL.deletingLastPathComponent().appendingPathComponent("events.jsonl")
            try writeEvents([
                start("s1", at: "2026-10-03T10:00:00Z"),
                ["type": "session.shutdown", "timestamp": "2026-10-03T10:01:00Z",
                    "data": ["modelMetrics": ["gpt-6": ["usage": usage]]]]
            ], to: file)
            #expect(throws: LoaderError.self) { try CopilotLoader.load(roots: [databaseURL, file]) }
        }
    }

    @Test func contadorShutdownNuloEAusenteMantemZero() throws {
        try fixture(sql: Self.usageSchema) { databaseURL in
            let file = databaseURL.deletingLastPathComponent().appendingPathComponent("events.jsonl")
            try writeEvents([
                start("s1", at: "2026-10-03T10:00:00Z"),
                ["type": "session.shutdown", "timestamp": "2026-10-03T10:01:00Z", "data": ["modelMetrics": [
                    "gpt-6": ["usage": ["inputTokens": NSNull(), "outputTokens": 200, "cacheWriteTokens": NSNull()]]
                ]]]
            ], to: file)
            let loaded = try CopilotLoader.load(roots: [databaseURL, file])
            #expect(loaded.events.map(\.input) == [0])
            #expect(loaded.events.map(\.output) == [200])
            #expect(loaded.events.map(\.cache) == [0])
        }
    }

    @Test func contadoresLegadosNulosEAusentesMantemZero() throws {
        for schema in [Self.schema, """
            CREATE TABLE sessions(id TEXT, model TEXT, created_at TEXT,
                total_input_tokens INTEGER, total_output_tokens INTEGER);
            """] {
            try fixture(sql: schema, rows: """
                INSERT INTO sessions(id, model, created_at, total_input_tokens, total_output_tokens)
                    VALUES ('s1', 'gpt-6', '2026-10-03T10:00:01Z', NULL, 200);
                """) { databaseURL in
                let loaded = try CopilotLoader.load(database: databaseURL)
                #expect(loaded.events.map(\.input) == [0])
                #expect(loaded.events.map(\.output) == [200])
                #expect(loaded.events.map(\.cache) == [0])
            }
        }
    }

    @Test(arguments: ["total_input_tokens", "total_output_tokens", "total_cached_tokens", "total_reasoning_tokens"],
        ["'invalid'", "9223372036854775808"])
    func contadorLegadoPresenteInvalidoNaoViraZero(column: String, value: String) throws {
        try fixture(rows: """
            INSERT INTO sessions(id, model, created_at, total_input_tokens, total_output_tokens)
                VALUES ('s1', 'gpt-6', '2026-10-03T10:00:01Z', 1000, 200);
            UPDATE sessions SET \(column)=\(value);
            """) { databaseURL in
            #expect(throws: LoaderError.self) { try CopilotLoader.load(database: databaseURL) }
        }
    }
}

private func writeEvents(_ events: [[String: Any]], to file: URL) throws {
    var data = Data()
    for event in events {
        data.append(try JSONSerialization.data(withJSONObject: event, options: [.sortedKeys]))
        data.append(0x0A)
    }
    try data.write(to: file)
}

private func database(_ path: URL, sql: String) throws {
    var connection: OpaquePointer?
    let aberto = sqlite3_open(path.path, &connection)
    defer { sqlite3_close(connection) }
    guard aberto == SQLITE_OK else { throw LoaderError.message("Falha ao abrir banco de teste") }
    guard sqlite3_exec(connection, sql, nil, nil, nil) == SQLITE_OK else {
        throw LoaderError.message("Falha ao preparar banco de teste")
    }
}
