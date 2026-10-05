import Foundation
import SQLite3
import Testing
@testable import TokenGraphCore

struct HermesLoaderTests {
    @Test func excessoEmOutraSessaoNaoOcultaResidualQueVoltouACrescer() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("tg-hermes-residual-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer {
            do { try FileManager.default.removeItem(at: directory) } catch { Issue.record(error) }
        }
        let source = directory.appendingPathComponent("state.db")
        let archive = directory.appendingPathComponent("usage.sqlite3")
        var connection: OpaquePointer?
        guard sqlite3_open(source.path, &connection) == SQLITE_OK, let database = connection else {
            sqlite3_close(connection)
            throw LoaderError.message("Falha ao abrir fixture Hermes.")
        }
        defer { sqlite3_close(database) }
        try #require(sqlite3_exec(database, Self.schema, nil, nil, nil) == SQLITE_OK)
        let initial = try HermesLoader.load(database: source)
        try UsageArchive.save(
            UsageSnapshot(
                savedAt: Date(timeIntervalSince1970: 1),
                stamps: [:], events: initial.events), at: archive)

        try #require(sqlite3_exec(database, Self.details, nil, nil, nil) == SQLITE_OK)
        let covered = try HermesLoader.load(
            database: source,
            historicalEvents: UsageArchive.events(at: archive))
        try UsageArchive.save(
            UsageSnapshot(
                savedAt: Date(timeIntervalSince1970: 2),
                stamps: [:], events: covered.events), at: archive)
        #expect(try UsageArchive.events(at: archive).reduce(0) { $0 + $1.total } == 12)

        try #require(
            sqlite3_exec(
                database,
                "UPDATE sessions SET input_tokens=20 WHERE id='good'", nil, nil, nil) == SQLITE_OK)
        let grown = try HermesLoader.load(
            database: source,
            historicalEvents: UsageArchive.events(at: archive))
        let residual = try #require(grown.events.first { $0.sourceEventID == "good:residual" })
        #expect(residual.total == 10)
        #expect(residual.metadata?.reconciledResidual == true)
        #expect(grown.detail.contains("acima do saldo principal: 1;"))
        try UsageArchive.save(
            UsageSnapshot(
                savedAt: Date(timeIntervalSince1970: 3),
                stamps: [:], events: grown.events), at: archive)
        #expect(try UsageArchive.events(at: archive).reduce(0) { $0 + $1.total } == 22)
        #expect(
            try UsageArchive.events(at: archive).first {
                $0.sourceEventID == "good:residual"
            }?.total == 10)
    }
    private static let schema = """
        CREATE TABLE sessions(id TEXT,model TEXT,started_at REAL,
          input_tokens INTEGER,output_tokens INTEGER);
        INSERT INTO sessions VALUES('bad','modelo',1700000000,1,0),
          ('good','modelo',1700000000,10,0);
        CREATE TABLE session_model_usage(session_id TEXT,model TEXT,task TEXT,
          input_tokens INTEGER,output_tokens INTEGER);
        """
    private static let details = """
        INSERT INTO session_model_usage VALUES('bad','modelo','',2,0),
          ('good','modelo','',10,0);
        """

}
