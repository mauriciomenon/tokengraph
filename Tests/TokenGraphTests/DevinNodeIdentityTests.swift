import Foundation
import SQLite3
import Testing
@testable import TokenGraphCore

struct DevinNodeIdentityTests {
    @Test func nodesDistintosComMesmoRequestMantemIdentidadesLogicas() throws {
        try fixture { source, _, _ in
            let events = try DevinLoader.load(database: source).events
            #expect(events.count == 2)
            #expect(Set(events.compactMap(\.sourceEventID)) == ["s:1", "s:2"])
            #expect(events.allSatisfy { $0.total == 17 && $0.input == 14 && $0.output == 3 && $0.cache == 4 })
            #expect(Set(events.compactMap { $0.metadata?.requestID }) == ["request:shared"])
            #expect(events[0].date == events[1].date && events[0].model == events[1].model)
        }
    }

    @Test func promocaoAnonimaPreservaMultiplicidadeEAtualizaSomenteNodeAlterado() throws {
        try fixture { source, archive, connection in
            let identified = try DevinLoader.load(database: source).events
            #expect(Set(identified.compactMap(\.sourceEventID)) == ["s:1", "s:2"])
            let anonymous = identified.map { event in
                var copy = event
                copy.sourceEventID = nil
                return copy
            }
            try UsageArchive.save(UsageSnapshot(savedAt: Date(timeIntervalSince1970: 1),
                                               stamps: [:], events: anonymous), at: archive)
            for stage in 2...3 {
                try UsageArchive.save(UsageSnapshot(savedAt: Date(timeIntervalSince1970: Double(stage)),
                                                   stamps: [:], events: identified), at: archive)
                let visible = try UsageArchive.events(at: archive)
                #expect(visible.count == 2 && visible.reduce(0) { $0 + $1.total } == 34)
                #expect(Set(visible.compactMap(\.sourceEventID)) == ["s:1", "s:2"])
                #expect(visible.allSatisfy { event in
                    identified.contains { $0.sourceEventID == event.sourceEventID && $0.metadata == event.metadata }
                })
                #expect(try SQLite.query(archive, sql: "SELECT event_key FROM usage_events").count == 2)
            }
            let update = """
                UPDATE message_nodes SET chat_message=json_set(chat_message,'$.metadata.metrics.input_tokens',20)
                WHERE session_id='s' AND node_id=1
                """
            guard sqlite3_exec(connection, update, nil, nil, nil) == SQLITE_OK else {
                throw LoaderError.message("Falha ao atualizar node isolado da fixture Devin")
            }
            let changed = try DevinLoader.load(
                database: source, historicalEvents: UsageArchive.events(at: archive)).events
            #expect(changed.first { $0.sourceEventID == "s:1" }?.total == 27)
            #expect(changed.first { $0.sourceEventID == "s:2" }?.total == 17)
            try UsageArchive.save(UsageSnapshot(savedAt: Date(timeIntervalSince1970: 4),
                                               stamps: [:], events: changed), at: archive)
            let visible = try UsageArchive.events(at: archive)
            #expect(visible.count == 2 && visible.reduce(0) { $0 + $1.total } == 44)
            #expect(visible.first { $0.sourceEventID == "s:2" } == identified.first { $0.sourceEventID == "s:2" })
            #expect(try SQLite.query(archive, sql: "SELECT event_key FROM usage_events").count == 2)
            #expect(try SQLite.query(archive, sql: "PRAGMA integrity_check").first?["integrity_check"] == "ok")
        }
    }

    @Test(arguments: [false, true])
    func primeiraPromocaoBloqueiaVetorAlteradoSemModificarArquivo(changed: Bool) throws {
        try fixture { source, archive, connection in
            var historical = try DevinLoader.load(database: source).events
            for index in historical.indices { historical[index].sourceEventID = nil }
            try UsageArchive.save(UsageSnapshot(savedAt: Date(timeIntervalSince1970: 1),
                                               stamps: [:], events: historical), at: archive)
            let before = try UsageArchive.events(at: archive)
            let update = """
                UPDATE message_nodes SET chat_message=json_set(chat_message,'$.metadata.metrics.input_tokens',20)
                WHERE session_id='s' AND node_id=1
                """
            if changed, sqlite3_exec(connection, update, nil, nil, nil) != SQLITE_OK {
                throw LoaderError.message("Falha ao mudar node antes da promocao Devin")
            }
            if changed {
                #expect(throws: LoaderError.self) {
                    _ = try DevinLoader.load(database: source, historicalEvents: before)
                }
                #expect(try UsageArchive.events(at: archive) == before)
            } else {
                let identified = try DevinLoader.load(database: source, historicalEvents: before).events
                #expect(Set(identified.compactMap(\.sourceEventID)) == ["s:1", "s:2"])
                try UsageArchive.save(UsageSnapshot(savedAt: Date(timeIntervalSince1970: 2),
                                                   stamps: [:], events: identified), at: archive)
            }
            let visible = try UsageArchive.events(at: archive)
            #expect(visible.count == 2 && visible.reduce(0) { $0 + $1.total } == 34)
            #expect(try SQLite.query(archive, sql: "SELECT event_key FROM usage_events").count == 2)
            #expect(try SQLite.query(archive, sql: "PRAGMA integrity_check").first?["integrity_check"] == "ok")
        }
    }

    @Test(arguments: ["request", "session", "date", "path"])
    func historicoAnonimoDeOutraOrigemNaoBloqueiaNodeAtual(field: String) throws {
        try fixture { source, archive, connection in
            var historical = try DevinLoader.load(database: source).events
            for index in historical.indices {
                historical[index].sourceEventID = nil
                switch field {
                case "request": historical[index].metadata?.requestID = "request:other"
                case "session": historical[index].metadata?.sessionID = "other"
                case "date":
                    historical[index].date = historical[index].date.addingTimeInterval(1)
                    historical[index].metadata?.eventDateField = nil
                    historical[index].metadata?.sourceTimestampsJSON = nil
                default: historical[index].metadata?.sourcePath = "/fixture/other.sqlite"
                }
            }
            try UsageArchive.save(UsageSnapshot(savedAt: Date(timeIntervalSince1970: 1),
                                               stamps: [:], events: historical), at: archive)
            let update = """
                UPDATE message_nodes SET chat_message=json_set(chat_message,'$.metadata.metrics.input_tokens',20)
                WHERE session_id='s' AND node_id=1
                """
            guard sqlite3_exec(connection, update, nil, nil, nil) == SQLITE_OK else {
                throw LoaderError.message("Falha ao mudar node da fixture de origem Devin")
            }
            let current = try DevinLoader.load(database: source, historicalEvents: historical).events
            #expect(Set(current.compactMap(\.sourceEventID)) == ["s:1", "s:2"])
            #expect(current.count == 2 && current.reduce(0) { $0 + $1.total } == 44)
            for stage in 2...3 {
                try UsageArchive.save(UsageSnapshot(savedAt: Date(timeIntervalSince1970: Double(stage)),
                                                   stamps: [:], events: current), at: archive)
                let visible = try UsageArchive.events(at: archive)
                #expect(visible.count == 4 && visible.reduce(0) { $0 + $1.total } == 78)
                #expect(visible.filter { $0.sourceEventID == nil }.count == 2)
                #expect(historical.allSatisfy { visible.contains($0) })
                #expect(try SQLite.query(archive, sql: "SELECT event_key FROM usage_events").count == 4)
                #expect(try SQLite.query(archive, sql: "PRAGMA integrity_check").first?["integrity_check"] == "ok")
            }
        }
    }

    @Test func promocaoForaDeOrdemPreservaMetadadosDaSessaoCorreta() throws {
        try fixture { source, archive, _ in
            var current = try DevinLoader.load(database: source).events
            for index in current.indices {
                let session = index == 0 ? "a" : "b"
                current[index].sourceEventID = "\(session):1"
                current[index].metadata?.sessionID = session
            }
            var historical = current
            for index in historical.indices {
                historical[index].sourceEventID = nil
                historical[index].metadata?.cost = index == 0 ? "1.11" : "2.22"
            }
            #expect(try UsageIdentity.fingerprint(historical[0]) == UsageIdentity.fingerprint(historical[1]))
            try UsageArchive.save(UsageSnapshot(savedAt: Date(timeIntervalSince1970: 1),
                                               stamps: [:], events: historical), at: archive)
            for stage in 2...3 {
                try UsageArchive.save(UsageSnapshot(savedAt: Date(timeIntervalSince1970: Double(stage)),
                                                   stamps: [:], events: Array(current.reversed())), at: archive)
                let visible = try UsageArchive.events(at: archive)
                #expect(visible.count == 2 && visible.reduce(0) { $0 + $1.total } == 34)
                #expect(visible.first { $0.sourceEventID == "a:1" }?.metadata?.cost == "1.11")
                #expect(visible.first { $0.sourceEventID == "b:1" }?.metadata?.cost == "2.22")
                #expect(try SQLite.query(archive, sql: "SELECT event_key FROM usage_events").count == 2)
            }
        }
    }

    @Test func identidadesConhecidasNaoApagamAnonimosSemProva() throws {
        try fixture { source, archive, _ in
            let identified = try #require(DevinLoader.load(database: source).events.first)
            var historical = identified
            historical.sourceEventID = nil
            historical.metadata?.cost = "1.23"
            historical.metadata?.durationMilliseconds = 777
            let raw = try #require(historical.metadata?.rawUsageJSON)
            var usage = try #require(JSONSerialization.jsonObject(with: Data(raw.utf8)) as? [String: Any])
            usage["historical_extra"] = "preservado"
            historical.metadata?.rawUsageJSON = try #require(String(
                data: JSONSerialization.data(withJSONObject: usage, options: [.sortedKeys]), encoding: .utf8))
            try UsageArchive.save(UsageSnapshot(savedAt: Date(timeIntervalSince1970: 10),
                                               stamps: [:], events: [historical]), at: archive)
            try UsageArchive.save(UsageSnapshot(savedAt: Date(timeIntervalSince1970: 9),
                                               stamps: [:], events: [identified]), at: archive)
            #expect(try SQLite.query(archive, sql: "SELECT event_key FROM usage_events").count == 2)
            for stage in 11...12 {
                try UsageArchive.save(UsageSnapshot(savedAt: Date(timeIntervalSince1970: Double(stage)),
                                                   stamps: [:], events: [identified]), at: archive)
                let visible = try UsageArchive.events(at: archive)
                #expect(visible.count == 2 && visible.reduce(0) { $0 + $1.total } == 34)
                #expect(visible.contains(identified))
                let result = try #require(visible.first { $0.sourceEventID == nil })
                #expect(result == historical)
                #expect(result.metadata?.cost == "1.23" && result.metadata?.durationMilliseconds == 777)
                let merged = try #require(result.metadata?.rawUsageJSON)
                let mergedUsage = try #require(JSONSerialization.jsonObject(with: Data(merged.utf8)) as? [String: Any])
                #expect(mergedUsage["historical_extra"] as? String == "preservado")
                #expect(try SQLite.query(archive, sql: "SELECT event_key FROM usage_events").count == 2)
                #expect(try SQLite.query(archive, sql: "PRAGMA integrity_check").first?["integrity_check"] == "ok")
            }
        }
    }

    @Test func identidadeConhecidaReapareceAposIndiceVazioSemConsumirAnonimo() throws {
        try fixture { source, archive, _ in
            let loaded = try DevinLoader.load(database: source).events
            let identified = try #require(loaded.first { $0.sourceEventID == "s:2" })
            var anonymous = try #require(loaded.first { $0.sourceEventID == "s:1" })
            anonymous.sourceEventID = nil
            anonymous.metadata?.cost = "1.23"
            anonymous.metadata?.durationMilliseconds = 777
            #expect(try UsageIdentity.fingerprint(identified) == UsageIdentity.fingerprint(anonymous))
            try UsageArchive.save(UsageSnapshot(savedAt: Date(timeIntervalSince1970: 1),
                                               stamps: [:], events: [identified, anonymous]), at: archive)
            try UsageArchive.save(UsageSnapshot(savedAt: Date(timeIntervalSince1970: 2),
                                               stamps: [:], events: []), at: archive)
            #expect(try UsageArchive.load(at: archive)?.events.isEmpty == true)
            for stage in 3...4 {
                try UsageArchive.save(UsageSnapshot(savedAt: Date(timeIntervalSince1970: Double(stage)),
                                                   stamps: [:], events: [identified]), at: archive)
                let visible = try UsageArchive.events(at: archive)
                #expect(visible.count == 2 && visible.reduce(0) { $0 + $1.total } == 34)
                #expect(visible.contains(identified) && visible.contains(anonymous))
                #expect(visible.filter { $0.sourceEventID == nil }.count == 1)
                #expect(visible.compactMap(\.sourceEventID) == ["s:2"])
                #expect(try SQLite.query(archive, sql: "SELECT event_key FROM usage_events").count == 2)
                #expect(try SQLite.query(archive, sql: "PRAGMA integrity_check").first?["integrity_check"] == "ok")
            }
        }
    }

}

extension DevinNodeIdentityTests {
    @Test(arguments: [false, true])
    func remocaoOuReordenacaoDeIDNaoDuplicaAnonimo(removeID: Bool) throws {
        try fixture { source, archive, _ in
            let identified = try #require(DevinLoader.load(database: source).events.first)
            var anonymous = identified
            anonymous.sourceEventID = nil
            anonymous.metadata?.cost = "1.23"
            anonymous.metadata?.durationMilliseconds = 777
            try UsageArchive.save(UsageSnapshot(savedAt: Date(timeIntervalSince1970: 1),
                                               stamps: [:], events: [identified, anonymous]), at: archive)
            let current = removeID ? [anonymous] : [anonymous, identified]
            for stage in 2...4 {
                try UsageArchive.save(UsageSnapshot(savedAt: Date(timeIntervalSince1970: Double(stage)),
                                                   stamps: [:], events: current), at: archive)
                let visible = try UsageArchive.events(at: archive)
                #expect(visible.count == 2 && visible.reduce(0) { $0 + $1.total } == 34)
                #expect(visible.contains(identified) && visible.contains(anonymous))
                #expect(visible.filter { $0.sourceEventID == nil }.count == 1)
                #expect(try SQLite.query(archive, sql: "SELECT event_key FROM usage_events").count == 2)
                #expect(try UsageArchive.load(at: archive)?.events.count == current.count)
            }
        }
    }

    @Test func chaveAnonimaOrdinalAntigaEReutilizadaSemInserirOutraLinha() throws {
        try fixture { source, archive, _ in
            var anonymous = try #require(DevinLoader.load(database: source).events.first)
            anonymous.sourceEventID = nil
            anonymous.metadata?.cost = "1.23"
            anonymous.metadata?.durationMilliseconds = 777
            let fingerprint = try UsageIdentity.fingerprint(anonymous)
            let oldKey = "devin:hash:\(fingerprint):1"
            try UsageArchive.save(UsageSnapshot(savedAt: Date(timeIntervalSince1970: 1),
                                               stamps: [:], events: [anonymous]), at: archive)
            try UsageArchive.withDatabase(archive, writing: true) { database, _ in
                try UsageArchive.execute(database, """
                    UPDATE usage_events SET event_key='\(oldKey)' WHERE source_event_id IS NULL
                    """)
            }
            for stage in 2...4 {
                try UsageArchive.save(UsageSnapshot(savedAt: Date(timeIntervalSince1970: Double(stage)),
                                                   stamps: [:], events: [anonymous]), at: archive)
                #expect(try UsageArchive.events(at: archive) == [anonymous])
                let physical = try SQLite.query(archive, sql: "SELECT event_key FROM usage_events")
                #expect(physical.count == 1 && physical.first?["event_key"] == oldKey)
                #expect(try SQLite.query(archive, sql: "PRAGMA integrity_check").first?["integrity_check"] == "ok")
            }
        }
    }

    @Test func anonimosDeSessoesDistintasPreservamChavesAoInverterOrdem() throws {
        try fixture { source, archive, _ in
            var events = try DevinLoader.load(database: source).events
            for index in events.indices {
                events[index].sourceEventID = nil
                events[index].metadata?.sessionID = index == 0 ? "a" : "b"
                events[index].metadata?.cost = index == 0 ? "1.11" : "2.22"
            }
            #expect(try UsageIdentity.fingerprint(events[0]) == UsageIdentity.fingerprint(events[1]))
            try UsageArchive.save(UsageSnapshot(savedAt: Date(timeIntervalSince1970: 1),
                                               stamps: [:], events: events), at: archive)
            let oldRows = try SQLite.query(archive,
                sql: "SELECT event_key,metadata_json FROM usage_events ORDER BY event_key")
            for stage in 2...4 {
                try UsageArchive.save(UsageSnapshot(savedAt: Date(timeIntervalSince1970: Double(stage)),
                                                   stamps: [:], events: Array(events.reversed())), at: archive)
                let visible = try UsageArchive.events(at: archive)
                #expect(visible.count == 2 && visible.reduce(0) { $0 + $1.total } == 34)
                #expect(events.allSatisfy { visible.contains($0) })
                #expect(try SQLite.query(archive,
                    sql: "SELECT event_key,metadata_json FROM usage_events ORDER BY event_key") == oldRows)
            }
        }
    }

    @Test(arguments: [false, true], [false, true])
    func anonimoExplicitamenteAtualNaoPodeSerConsumidoPorIDComMesmoVetor(
        identifiedFirst: Bool, seeded: Bool
    ) throws {
        try fixture { source, archive, _ in
            let identified = try #require(DevinLoader.load(database: source).events.first)
            var anonymous = identified
            anonymous.sourceEventID = nil
            anonymous.metadata?.cost = "1.23"
            anonymous.metadata?.durationMilliseconds = 777
            let raw = try #require(anonymous.metadata?.rawUsageJSON)
            var usage = try #require(JSONSerialization.jsonObject(with: Data(raw.utf8)) as? [String: Any])
            usage["historical_extra"] = "preservado"
            anonymous.metadata?.rawUsageJSON = try #require(String(
                data: JSONSerialization.data(withJSONObject: usage, options: [.sortedKeys]), encoding: .utf8))
            #expect(try UsageIdentity.fingerprint(identified) == UsageIdentity.fingerprint(anonymous))
            if seeded {
                try UsageArchive.save(UsageSnapshot(savedAt: Date(timeIntervalSince1970: 1),
                                                   stamps: [:], events: [anonymous]), at: archive)
            }
            let current = identifiedFirst ? [identified, anonymous] : [anonymous, identified]
            for stage in 2...4 {
                try UsageArchive.save(UsageSnapshot(savedAt: Date(timeIntervalSince1970: Double(stage)),
                                                   stamps: [:], events: current), at: archive)
                let visible = try UsageArchive.events(at: archive)
                #expect(visible.count == 2 && visible.reduce(0) { $0 + $1.total } == 34)
                #expect(visible.contains(identified) && visible.contains(anonymous))
                #expect(visible.filter { $0.sourceEventID == nil }.count == 1)
                #expect(visible.compactMap(\.sourceEventID) == ["s:1"])
                #expect(try SQLite.query(archive, sql: "SELECT event_key FROM usage_events").count == 2)
                #expect(try SQLite.query(archive, sql: "PRAGMA integrity_check").first?["integrity_check"] == "ok")
            }
        }
    }

    private func fixture(_ body: (URL, URL, OpaquePointer) throws -> Void) throws {
        try LegacyCacheFailureTests().fixture { root, archive, _ in
            let source = root.appendingPathComponent("sessions.db")
            var pointer: OpaquePointer?
            let opened = sqlite3_open(source.path, &pointer)
            defer { sqlite3_close(pointer) }
            guard opened == SQLITE_OK, let connection = pointer else {
                throw LoaderError.message("Falha ao abrir fixture de node Devin")
            }
            let sql = """
                CREATE TABLE sessions(id TEXT,model TEXT);
                INSERT INTO sessions VALUES('s','modelo');
                CREATE TABLE message_nodes(row_id INTEGER PRIMARY KEY,session_id TEXT,node_id INTEGER,
                parent_node_id INTEGER,chat_message TEXT,created_at INTEGER,metadata TEXT);
                INSERT INTO message_nodes VALUES(41,'s',1,NULL,
                '{"role":"assistant","metadata":{"request_id":"request:shared","metrics":
                {"input_tokens":10,"output_tokens":3,"cache_read_tokens":4}}}',1789481219,NULL);
                INSERT INTO message_nodes VALUES(42,'s',2,1,
                '{"role":"assistant","metadata":{"request_id":"request:shared","metrics":
                {"input_tokens":10,"output_tokens":3,"cache_read_tokens":4}}}',1789481219,NULL);
                """
            guard sqlite3_exec(connection, sql, nil, nil, nil) == SQLITE_OK else {
                throw LoaderError.message("Falha ao criar schema real de node Devin")
            }
            try body(source, archive, connection)
        }
    }
}
