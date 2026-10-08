import Foundation
import SQLite3
import Testing

@testable import TokenGraphCore

struct SQLiteSessionTests {
    private func fixture(_ body: (URL, OpaquePointer) throws -> Void) throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(
            "tg-session-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer {
            do { try FileManager.default.removeItem(at: root) } catch {
                Issue.record("Falha ao limpar fixture SQLite: \(error)")
            }
        }
        let path = root.appendingPathComponent("source.db")
        var writer: OpaquePointer?
        #expect(sqlite3_open(path.path, &writer) == SQLITE_OK)
        let connection = try #require(writer)
        defer { sqlite3_close(connection) }
        #expect(
            sqlite3_exec(
                connection,
                "PRAGMA journal_mode=WAL; CREATE TABLE t(n INTEGER); INSERT INTO t VALUES(1)",
                nil, nil, nil) == SQLITE_OK)
        try body(path, connection)
    }

    @Test func snapshotMantemMesmoEstadoEntreConsultasComWriter() throws {
        try fixture { path, writer in
            try SQLite.withSnapshot(of: path) { session in
                let first = try SQLite.query(session, sql: "SELECT n FROM t")
                #expect(first.first?["n"] == "1")
                #expect(sqlite3_exec(writer, "UPDATE t SET n=2", nil, nil, nil) == SQLITE_OK)
                let second = try SQLite.query(session, sql: "SELECT n FROM t")
                #expect(second.first?["n"] == "1")
            }
            #expect(try SQLite.query(path, sql: "SELECT n FROM t").first?["n"] == "2")
        }
    }

    @Test(.enabled(if: geteuid() != 0)) func bancoCheckpointadoSemAuxiliaresNaoModificaFonte() throws {
        try fixture { path, writer in
            #expect(sqlite3_exec(writer, "PRAGMA wal_checkpoint(TRUNCATE)", nil, nil, nil) == SQLITE_OK)
            let directory = path.deletingLastPathComponent().appendingPathComponent("readonly")
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let source = directory.appendingPathComponent("closed.db")
            try FileManager.default.copyItem(at: path, to: source)
            let before = try Data(contentsOf: source)
            try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: directory.path)
            defer {
                do {
                    try FileManager.default.setAttributes(
                        [.posixPermissions: 0o755], ofItemAtPath: directory.path)
                } catch { Issue.record(error) }
            }
            #expect(try SQLite.query(source, sql: "SELECT n FROM t").first?["n"] == "1")
            #expect(try Data(contentsOf: source) == before)
            #expect(!FileManager.default.fileExists(atPath: source.path + "-wal"))
            #expect(!FileManager.default.fileExists(atPath: source.path + "-shm"))
        }
    }

    @Test func erroDeNegocioNaoRepeteCallbackNemCopiaBanco() throws {
        try fixture { path, _ in
            var calls = 0
            do {
                try SQLite.withSnapshot(of: path) { session in
                    _ = try SQLite.query(session, sql: "SELECT n FROM t")
                    calls += 1
                    throw LoaderError.message("contador invalido")
                }
                Issue.record("Erro de negocio foi ocultado")
            } catch {
                #expect(error.localizedDescription == "contador invalido")
            }
            #expect(calls == 1)
        }
    }

    @Test func consultaLongaRespeitaDeadline() throws {
        try fixture { path, _ in
            let started = ContinuousClock.now
            do {
                _ = try SQLite.withSnapshot(of: path, timeout: .milliseconds(30)) {
                    try SQLite.query(
                        $0,
                        sql: """
                            WITH RECURSIVE nums(n) AS (VALUES(1) UNION ALL SELECT n+1 FROM nums WHERE n<100000000)
                            SELECT sum(n) FROM nums
                            """)
                }
                Issue.record("Consulta excedeu deadline sem erro")
            } catch SQLiteError.timeout(let name) {
                #expect(name == path.lastPathComponent)
            }
            #expect(started.duration(to: .now) < .seconds(1))
        }
    }

    @Test func sessaoNaoPermiteEscritaENaoModificaArquivosDaFonte() throws {
        try fixture { path, _ in
            let paths = [path, URL(fileURLWithPath: path.path + "-wal")]
            let before = try paths.map { try Data(contentsOf: $0) }
            try SQLite.withSnapshot(of: path) { session in
                let rows = try SQLite.query(session, sql: "SELECT n FROM t")
                #expect(rows.first?["n"] == "1")
                #expect(throws: SQLiteError.self) {
                    try SQLite.query(session, sql: "UPDATE t SET n=9")
                }
            }
            #expect(try paths.map { try Data(contentsOf: $0) } == before)
        }
    }

    @Test func tarefaCanceladaNaoIniciaConsultaOuBackup() async throws {
        let path = FileManager.default.temporaryDirectory.appendingPathComponent(
            "tg-cancel-\(UUID().uuidString).db")
        let task = Task.detached {
            while !Task.isCancelled { await Task.yield() }
            return try SQLite.withSnapshot(of: path) { _ in 1 }
        }
        task.cancel()
        do {
            _ = try await task.value
            Issue.record("Cancelamento nao foi propagado")
        } catch is CancellationError {
            #expect(task.isCancelled)
        }
    }

    @Test func cancelamentoInterrompeConsultaEmExecucao() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(
            "tg-cancel-query-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer {
            do { try FileManager.default.removeItem(at: root) } catch {
                Issue.record("Falha na limpeza: \(error)")
            }
        }
        let path = root.appendingPathComponent("source.db")
        var writer: OpaquePointer?
        #expect(sqlite3_open(path.path, &writer) == SQLITE_OK)
        #expect(sqlite3_close(writer) == SQLITE_OK)
        let started = AsyncStream<Void>.makeStream()
        let task = Task.detached {
            defer { started.continuation.finish() }
            _ = try SQLite.withSnapshot(of: path) { session in
                started.continuation.yield(())
                return try SQLite.query(
                    session,
                    sql: """
                        WITH RECURSIVE nums(n) AS (VALUES(1) UNION ALL SELECT n+1 FROM nums WHERE n<100000000)
                        SELECT sum(n) FROM nums
                        """)
            }
        }
        var signalled = false
        for await _ in started.stream {
            signalled = true
            break
        }
        #expect(signalled)
        try await Task.sleep(for: .milliseconds(20))
        let cancelled = ContinuousClock.now
        task.cancel()
        do {
            _ = try await task.value
            Issue.record("Consulta ignorou cancelamento")
        } catch is CancellationError {
            #expect(cancelled.duration(to: .now) < .seconds(1))
        }
    }

    @Test func lockRespeitaDeadlineCompletoSemRepetirCallback() throws {
        try fixture { path, writer in
            #expect(
                sqlite3_exec(writer, "PRAGMA journal_mode=DELETE; BEGIN EXCLUSIVE", nil, nil, nil)
                    == SQLITE_OK)
            var calls = 0
            let started = ContinuousClock.now
            do {
                try SQLite.withSnapshot(of: path, timeout: .milliseconds(100)) { _ in calls += 1 }
                Issue.record("Lock foi ignorado")
            } catch SQLiteError.timeout(let name) {
                #expect(name == path.lastPathComponent)
            }
            #expect(calls == 0)
            #expect(started.duration(to: .now) < .seconds(1))
            #expect(sqlite3_exec(writer, "ROLLBACK", nil, nil, nil) == SQLITE_OK)
        }
    }

    @Test func limpezaDeBackupPreservaProcessoAtivoEArquivosAlheios() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(
            "tg-cleanup-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer {
            do { try FileManager.default.removeItem(at: root) } catch {
                Issue.record("Falha na limpeza: \(error)")
            }
        }
        let active = root.appendingPathComponent(
            "tokengraph-sqlite-\(ProcessInfo.processInfo.processIdentifier)-\(UUID().uuidString)")
        let dead = root.appendingPathComponent("tokengraph-sqlite-2147483647-\(UUID().uuidString)")
        let unrelated = root.appendingPathComponent("tokengraph-arquivo-usuario")
        for folder in [active, dead, unrelated] {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        SQLite.cleanupTemporaryBackups(in: root)
        #expect(FileManager.default.fileExists(atPath: active.path))
        #expect(!FileManager.default.fileExists(atPath: dead.path))
        #expect(FileManager.default.fileExists(atPath: unrelated.path))
    }

    @Test func prazoDeLeituraSQLiteCresceComOBanco() throws {
        let arquivo = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: arquivo) }
        #expect(FileManager.default.createFile(atPath: arquivo.path, contents: nil))
        let handle = try FileHandle(forWritingTo: arquivo)
        try handle.truncate(atOffset: 2_400_000_000)
        try handle.close()
        #expect(SQLite.readTimeout(for: arquivo) == .seconds(270))
        #expect(SQLite.readTimeout(for: arquivo.appendingPathExtension("ausente")) == .seconds(30))
    }
}
