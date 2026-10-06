import Foundation
import SQLite3
import Testing

@testable import TokenGraphCore

struct LegacyAnonymousOrderTests {
    private func inputs(partial: Bool, reversed: Bool) -> (previous: [TokenEvent], incoming: [TokenEvent]) {
        var first = TokenEvent(
            date: Date(timeIntervalSince1970: 1_700_000_000), tool: .hermes,
            model: "modelo", input: 10, output: 0, total: 10)
        first.metadata = UsageMetadata()
        first.metadata?.sessionID = "A"
        var second = first
        second.metadata?.sessionID = partial ? "A" : "B"
        if partial {
            first.metadata?.requestID = "X"
            second.metadata?.requestID = "Y"
        }
        var broad = first
        var constrained = first
        if partial {
            broad.metadata?.requestID = nil
            constrained.metadata?.sessionID = nil
        } else {
            broad.metadata = nil
        }
        let incoming = reversed ? [constrained, broad] : [broad, constrained]
        return ([first, second], incoming)
    }

    private func source(_ root: URL, events: [TokenEvent]) throws -> URL {
        let source = root.appendingPathComponent("captura.json")
        let snapshot = UsageSnapshot(savedAt: Date(timeIntervalSince1970: 10), stamps: [:], events: events)
        try JSONEncoder().encode(snapshot).write(to: source)
        return source
    }

    @Test(arguments: [false, true], [false, true])
    func uniaoAnonimaNaoDependeDaOrdemDeEscoposParciais(partial: Bool, reversed: Bool) throws {
        try ArchiveMigrationTests().fixture { root, archive, backup in
            let input = inputs(partial: partial, reversed: reversed)
            try UsageArchive.save(
                UsageSnapshot(savedAt: Date(timeIntervalSince1970: 20), stamps: [:], events: input.previous),
                at: archive)
            let capture = try source(root, events: input.incoming)
            for _ in 0..<2 {
                _ = try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [capture])
                let events = try UsageArchive.events(at: archive)
                #expect(events.count == 2)
                #expect(events.reduce(0) { $0 + $1.total } == 20)
                #expect(
                    try SQLite.query(archive, sql: "SELECT count(*) AS n FROM usage_events").first?["n"] == "2")
            }
        }
    }

    @Test(arguments: [false, true], [false, true])
    func aliasIdentificadoNaoDependeDaOrdemDeEscoposParciais(partial: Bool, reversed: Bool) throws {
        try ArchiveMigrationTests().fixture { root, archive, backup in
            var input = inputs(partial: partial, reversed: reversed)
            input.previous[0].sourceEventID = "id-A"
            input.previous[1].sourceEventID = "id-B"
            try UsageArchive.save(
                UsageSnapshot(savedAt: Date(timeIntervalSince1970: 20), stamps: [:], events: input.previous),
                at: archive)
            let capture = try source(root, events: input.incoming)
            for _ in 0..<2 {
                _ = try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [capture])
                let events = try UsageArchive.events(at: archive)
                #expect(events.count == 2)
                #expect(events.reduce(0) { $0 + $1.total } == 20)
                #expect(Set(events.compactMap(\.sourceEventID)) == ["id-A", "id-B"])
                #expect(events.allSatisfy { $0.sourceEventID != nil })
            }
        }
    }

    @Test(arguments: [false, true], [[0, 1, 2], [1, 0, 2], [1, 2, 0]])
    func tresCandidatosComMesmoGrauPermitemRealocacao(identified: Bool, order: [Int]) throws {
        try ArchiveMigrationTests().fixture { root, archive, backup in
            var previous = inputs(partial: true, reversed: false).previous
            var third = previous[0]
            third.metadata?.sessionID = "B"
            previous.append(third)
            var request = previous[0]
            request.metadata?.sessionID = nil
            var session = previous[0]
            session.metadata?.requestID = nil
            let available = [request, session, session]
            if identified {
                for index in previous.indices { previous[index].sourceEventID = "id-\(index)" }
            }
            try UsageArchive.save(
                UsageSnapshot(savedAt: Date(timeIntervalSince1970: 20), stamps: [:], events: previous),
                at: archive)
            let capture = try source(root, events: order.map { available[$0] })
            for _ in 0..<2 {
                _ = try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [capture])
                let events = try UsageArchive.events(at: archive)
                #expect(events.count == 3)
                #expect(events.reduce(0) { $0 + $1.total } == 30)
                #expect(
                    try SQLite.query(archive, sql: "SELECT count(*) AS n FROM usage_events").first?["n"] == "3")
                if identified { #expect(Set(events.compactMap(\.sourceEventID)) == ["id-0", "id-1", "id-2"]) }
            }
        }
    }

    @Test func realocacaoAtualizaProtecaoDoResiduoParaOProprietarioFinal() throws {
        try ArchiveMigrationTests().fixture { root, archive, _ in
            var input = inputs(partial: false, reversed: false)
            input.incoming[0].metadata = UsageMetadata()
            input.incoming[0].metadata?.reconciledResidual = true
            input.incoming[1].metadata?.reconciledResidual = false
            try UsageArchive.save(
                UsageSnapshot(savedAt: Date(timeIntervalSince1970: 20), stamps: [:], events: input.previous),
                at: archive)
            let source = root.appendingPathComponent("captura.json")
            let options = UsageArchive.WriteOptions(
                legacyImport: (source.path, FileStamp(path: source.path, size: 0, mtime: 1)),
                retiredLegacyScopes: [], unverifiedLegacyScopes: [], legacyWarning: nil,
                unverifiedLegacyFingerprints: [], legacyContent: nil, legacyReplay: false)
            try UsageArchive.withDatabase(archive, writing: true) { database, deadline in
                try UsageArchive.execute(database, "BEGIN IMMEDIATE")
                defer { UsageArchive.rollback(database) }
                let writer = try UsageArchiveWriter(
                    database: database, deadline: deadline,
                    snapshot: UsageSnapshot(
                        savedAt: Date(timeIntervalSince1970: 10), stamps: [:], events: input.incoming),
                    options: options)
                try writer.prepareStatements()
                try writer.appendEvents()
                let statement = try UsageArchive.prepare(database, """
                    SELECT json_extract(metadata_json,'$.sessionID'),reconciled_residual
                    FROM current_keys JOIN usage_events USING(event_key) ORDER BY 1
                    """)
                defer { sqlite3_finalize(statement) }
                #expect(sqlite3_step(statement) == SQLITE_ROW)
                #expect(UsageArchive.text(statement, 0) == "A")
                #expect(sqlite3_column_int(statement, 1) == 0)
                #expect(sqlite3_step(statement) == SQLITE_ROW)
                #expect(UsageArchive.text(statement, 0) == "B")
                #expect(sqlite3_column_int(statement, 1) == 1)
                #expect(sqlite3_step(statement) == SQLITE_DONE)
            }
        }
    }

    @Test func chaveLivreRealocadaNaoPodeSerReutilizadaPelaOcorrenciaSeguinte() throws {
        try ArchiveMigrationTests().fixture { root, archive, backup in
            var input = inputs(partial: false, reversed: false)
            input.incoming.append(input.previous[1])
            try UsageArchive.save(
                UsageSnapshot(savedAt: Date(timeIntervalSince1970: 20), stamps: [:], events: input.previous),
                at: archive)
            let capture = try source(root, events: input.incoming)
            for _ in 0..<2 {
                _ = try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [capture])
                let events = try UsageArchive.events(at: archive)
                #expect(events.count == 3)
                #expect(events.reduce(0) { $0 + $1.total } == 30)
                #expect(events.filter { $0.metadata?.sessionID == "B" }.count == 2)
                #expect(
                    try SQLite.query(archive, sql: "SELECT count(*) AS n FROM usage_events").first?["n"] == "3")
            }
        }
    }

    @Test(arguments: [false, true])
    func realocacaoLongaSincronizaFlagsNoPlanoENaGravacao(aposGravacao: Bool) throws {
        try ArchiveMigrationTests().fixture { _, archive, _ in
            var previous = inputs(partial: true, reversed: false).previous
            var third = previous[1]
            third.metadata?.sessionID = "B"
            previous.append(third)
            var incoming = [previous[0], previous[1], previous[0]]
            incoming[0].metadata?.requestID = nil
            incoming[0].metadata?.reconciledResidual = true
            for index in [1, 2] {
                incoming[index].metadata?.sessionID = nil
                incoming[index].metadata?.reconciledResidual = false
            }
            try UsageArchive.save(
                UsageSnapshot(savedAt: Date(timeIntervalSince1970: 20), stamps: [:], events: previous), at: archive)
            let options = UsageArchive.WriteOptions(
                legacyImport: nil, retiredLegacyScopes: [], unverifiedLegacyScopes: [], legacyWarning: nil,
                unverifiedLegacyFingerprints: [], legacyContent: nil, legacyReplay: false)
            try UsageArchive.withDatabase(archive, writing: true) { database, deadline in
                try UsageArchive.execute(database, "BEGIN IMMEDIATE")
                defer { UsageArchive.rollback(database) }
                let writer = try UsageArchiveWriter(
                    database: database, deadline: deadline,
                    snapshot: UsageSnapshot(
                        savedAt: Date(timeIntervalSince1970: 30), stamps: [:], events: incoming), options: options)
                try writer.prepareStatements()
                if aposGravacao { try writer.appendEvents() } else { try writer.planAnonymousEvents() }
                let statement = try UsageArchive.prepare(database, """
                    SELECT json_extract(metadata_json,'$.sessionID') || '/' ||
                      json_extract(metadata_json,'$.requestID'),reconciled_residual
                    FROM current_keys JOIN usage_events USING(event_key) ORDER BY 1
                    """)
                defer { sqlite3_finalize(statement) }
                for (scope, expected) in [("A/X", 0), ("A/Y", 1), ("B/Y", 0)] {
                    #expect(sqlite3_step(statement) == SQLITE_ROW)
                    #expect(UsageArchive.text(statement, 0) == scope)
                    #expect(sqlite3_column_int(statement, 1) == expected)
                }
                #expect(sqlite3_step(statement) == SQLITE_DONE)
            }
        }
    }
}
