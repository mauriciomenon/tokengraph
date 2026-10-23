import Foundation
import SQLite3
import Testing

@testable import TokenGraphCore

struct ArchiveRawJSONMergeTests {
    private let oldRaw = """
        {"old_null":null,"nested":{"old":null,"replace":3,"stable":7},"array":[null,1]}
        """
    private let newRaw = """
        {"new_null":null,"nested":{"replace":null,"future":null},"array":[2,null]}
        """

    private func withArchive(_ body: (URL, TokenEvent) throws -> Void) throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(
            "tg-raw-merge-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer {
            do { try FileManager.default.removeItem(at: directory) } catch { Issue.record(error) }
        }
        var metadata = UsageMetadata()
        metadata.rawUsageJSON = oldRaw
        metadata.sourceUsageJSON = oldRaw
        let event = TokenEvent(
            date: Date(timeIntervalSince1970: 1_700_000_000), tool: .codex, model: "modelo",
            input: 8, output: 2, cache: 3, total: 10, sourceEventID: "response-a", metadata: metadata)
        try body(directory.appendingPathComponent("usage.sqlite3"), event)
    }

    private func expectRaw(_ event: TokenEvent?, equals expected: String) throws {
        let raw = try #require(event?.metadata?.rawUsageJSON)
        let actualObject = try JSONSerialization.jsonObject(with: Data(raw.utf8))
        let expectedObject = try JSONSerialization.jsonObject(with: Data(expected.utf8))
        let actualData = try JSONSerialization.data(withJSONObject: actualObject, options: [.sortedKeys])
        let expectedData = try JSONSerialization.data(withJSONObject: expectedObject, options: [.sortedKeys])
        #expect(actualData == expectedData)
    }

    @Test func atualizacaoFundeRawDiferenteSemApagarNulls() throws {
        try withArchive { url, original in
            try UsageArchive.save(
                UsageSnapshot(savedAt: Date(timeIntervalSince1970: 10), stamps: [:], events: [original]), at: url)
            var newer = original
            newer.metadata?.rawUsageJSON = newRaw
            newer.metadata?.sourceUsageJSON = newRaw
            try UsageArchive.save(
                UsageSnapshot(savedAt: Date(timeIntervalSince1970: 20), stamps: [:], events: [newer]), at: url)
            let restored = try UsageArchive.events(at: url).first
            try expectRaw(restored, equals: """
                {"old_null":null,"new_null":null,"nested":{"old":null,"replace":null,"stable":7,"future":null},
                 "array":[2,null]}
                """)
            #expect(restored?.metadata?.sourceUsageJSON == newRaw)
        }
    }

    @Test(arguments: [false, true])
    func enriquecimentoFundeRawDiferentePreservandoPreferenciaAtual(_ stale: Bool) throws {
        try withArchive { url, original in
            var additional = original
            additional.metadata?.rawUsageJSON = newRaw
            additional.metadata?.sourceUsageJSON = newRaw
            if stale {
                try UsageArchive.save(
                    UsageSnapshot(savedAt: Date(timeIntervalSince1970: 20), stamps: [:], events: [original]), at: url)
                try UsageArchive.save(
                    UsageSnapshot(savedAt: Date(timeIntervalSince1970: 10), stamps: [:], events: [additional]), at: url)
            } else {
                try UsageArchive.save(
                    UsageSnapshot(savedAt: Date(timeIntervalSince1970: 20), stamps: [:],
                                  events: [original, additional]), at: url)
            }
            let restored = try UsageArchive.events(at: url).first
            try expectRaw(restored, equals: """
                {"old_null":null,"new_null":null,"nested":{"old":null,"replace":3,"stable":7,"future":null},
                 "array":[null,1]}
                """)
            #expect(restored?.metadata?.sourceUsageJSON == oldRaw)
        }
    }

    @Test(arguments: ["NULL", "'[]'", "'invalido'"])
    func callbackRejeitaObjetoInvalidoComErroSqlite(_ invalid: String) throws {
        try withArchive { url, original in
            try UsageArchive.save(UsageSnapshot(savedAt: Date(), stamps: [:], events: [original]), at: url)
            #expect(throws: UsageArchive.Failure.self) {
                try UsageArchive.withDatabase(url, writing: true) { database, _ in
                    let statement = try UsageArchive.prepare(database, "SELECT tg_raw_usage_merge('{}',\(invalid))")
                    defer { sqlite3_finalize(statement) }
                    guard sqlite3_step(statement) == SQLITE_ROW else { throw UsageArchive.databaseError(database) }
                }
            }
            let restored = try UsageArchive.events(at: url)
            #expect(restored == [original])
        }
    }

    /// Identidade do banco para o cache do Claude: estavel sem gravacao nova; muda com outra gravacao e
    /// com backup copiado por cima (mesmo inode, outra gravacao).
    @Test func identidadeDoBancoMudaComOutraGravacaoOuCopiaPorCima() throws {
        try withArchive { url, original in
            try UsageArchive.save(
                UsageSnapshot(savedAt: Date(timeIntervalSince1970: 10), stamps: [:], events: [original]), at: url)
            let antiga = try #require(UsageArchive.contentIdentity(at: url))
            #expect(UsageArchive.contentIdentity(at: url) == antiga)
            let copia = url.deletingLastPathComponent().appendingPathComponent("copia.sqlite3")
            try UsageArchive.backup(from: url, to: copia)
            try UsageArchive.save(
                UsageSnapshot(savedAt: Date(timeIntervalSince1970: 20), stamps: [:], events: [original]), at: url)
            let nova = try #require(UsageArchive.contentIdentity(at: url))
            #expect(nova != antiga)
            // Copia por cima do mesmo arquivo: o inode fica, a gravacao volta a ser a antiga.
            let handle = try FileHandle(forWritingTo: url)
            try handle.truncate(atOffset: 0)
            try handle.write(contentsOf: try Data(contentsOf: copia))
            try handle.close()
            for sufixo in ["-wal", "-shm"] {
                try? FileManager.default.removeItem(atPath: url.path + sufixo)
            }
            #expect(UsageArchive.contentIdentity(at: url) != nova)
        }
    }

    /// Gravacao com identidade esperada diferente da do banco (trocado durante a leitura): desiste sem
    /// gravar nada; com a identidade certa, grava.
    @Test func gravacaoDesisteSeOBancoMudouDesdeALeitura() throws {
        try withArchive { url, original in
            try UsageArchive.save(
                UsageSnapshot(savedAt: Date(timeIntervalSince1970: 10), stamps: [:], events: [original]), at: url)
            let atual = try #require(UsageArchive.contentIdentity(at: url))
            var outro = original
            outro.sourceEventID = "response-b"
            var errado = UsageSnapshot(savedAt: Date(timeIntervalSince1970: 20), stamps: [:], events: [original, outro])
            errado.expectedArchive = atual &+ 1
            #expect(throws: CancellationError.self) { try UsageArchive.save(errado, at: url) }
            #expect(try UsageArchive.events(at: url).count == 1)
            var certo = errado
            certo.expectedArchive = atual
            try UsageArchive.save(certo, at: url)
            #expect(try UsageArchive.events(at: url).count == 2)
            // A identidade registrada na gravacao e a que a recarga seguinte le: o cache do Claude acerta.
            let registrada = UsageArchive.writtenIdentities.withLock { $0[url.path] }
            #expect(registrada != nil)
            #expect(registrada == UsageArchive.contentIdentity(at: url))
            #expect(registrada != atual)
        }
    }

    /// Evento ja gravado que volta sem o JSON bruto (cache do Claude, ferramentas reaproveitadas do
    /// snapshot): a gravacao nova conserva a evidencia que o banco ja tinha.
    @Test func regravacaoSemJSONBrutoConservaEvidencia() throws {
        try withArchive { url, original in
            try UsageArchive.save(
                UsageSnapshot(savedAt: Date(timeIntervalSince1970: 10), stamps: [:], events: [original]), at: url)
            var slim = original
            slim.dropRawEvidence()
            try UsageArchive.save(
                UsageSnapshot(savedAt: Date(timeIntervalSince1970: 20), stamps: [:], events: [slim]), at: url)
            let restored = try UsageArchive.events(at: url).first
            try expectRaw(restored, equals: oldRaw)
            #expect(restored?.metadata?.sourceUsageJSON == oldRaw)
        }
    }
}
