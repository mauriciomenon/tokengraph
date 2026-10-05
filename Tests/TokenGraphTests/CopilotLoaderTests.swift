import Foundation
import SQLite3
import Testing
@testable import TokenGraphCore

/// GitHub Copilot: o consumo vive em `~/.copilot/data.db`, tabela `sessions`
/// (totais acumulados por sessao, ISO8601 nas datas). Este teste monta o banco
/// com o MESMO esquema real e confere o evento gerado — sem tocar no dado do
/// usuario.
struct CopilotLoaderTests {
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
            """) { db in
            let loaded = try CopilotLoader.load(database: db)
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
            """) { db in
            let carregado = try CopilotLoader.load(database: db)
            #expect(carregado.events.isEmpty)
        }
    }

    @Test func schemaDesconhecidoFalhaAlto() throws {
        try fixture(sql: "CREATE TABLE outra(id INTEGER);") { db in
            #expect(throws: (any Error).self) { try CopilotLoader.load(database: db) }
        }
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
        let db = root.appendingPathComponent("data.db")
        try database(db, sql: (sql ?? Self.schema) + rows)
        try body(db)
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
}
