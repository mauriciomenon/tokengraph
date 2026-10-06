import Foundation
import Testing
@testable import TokenGraphCore

extension DevinLoaderTests {
    @Test func horarioDaRespostaEDuplicatasDeNodesNaoViraramNovasChamadas() throws {
        try fixture { root in
            let source = root.appendingPathComponent("sessions.db")
            try timelineDatabase(source)
            let events = try DevinLoader.load(database: source).events
            #expect(events.count == 2)
            #expect(Set(events.compactMap(\.sourceEventID)) == ["s:message:a", "s:message:b"])
            #expect(events.map(\.date) == [
                JSONValue.date("2026-10-05T12:30:05.123456Z")!,
                JSONValue.date("2026-10-05T12:31:05.123456Z")!
            ])
            #expect(events.map(\.total) == [100, 900])
            let start = try #require(JSONValue.date("2026-10-05T12:30:00Z"))
            #expect(Aggregation.totals(events: events, range: start...start.addingTimeInterval(59),
                                       tools: [.devin]).total == 100)
            #expect(Aggregation.totals(events: events,
                                       range: start.addingTimeInterval(60)...start.addingTimeInterval(119),
                                       tools: [.devin]).total == 900)
        }
    }

    @Test func duplicataComContadoresDivergentesFalhaSemEscolherCopia() throws {
        try fixture { root in
            let source = root.appendingPathComponent("sessions.db")
            try timelineDatabase(source, conflictingCopy: true)
            #expect(throws: LoaderError.self) { _ = try DevinLoader.load(database: source) }
        }
    }

    @Test func dataDaRespostaInvalidaNaoViraHorarioDaGravacao() throws {
        try fixture { root in
            let source = root.appendingPathComponent("sessions.db")
            try timelineDatabase(source, invalidDate: true)
            #expect(throws: LoaderError.self) { _ = try DevinLoader.load(database: source) }
        }
    }

    @Test(arguments: [true, false])
    func copiaSemHorarioProprioNaoInvalidaMensagem(withOwnDate: Bool) throws {
        try fixture { root in
            let source = root.appendingPathComponent("sessions.db")
            try timelineDatabase(source)
            try database(source, sql: """
                UPDATE message_nodes SET chat_message=json_remove(chat_message,'$.metadata.created_at')
                WHERE node_id=2 \(withOwnDate ? "" : "OR node_id=1");
                """)
            let events = try DevinLoader.load(database: source).events
            #expect(events.count == 2)
            #expect(events.first?.metadata?.timePrecision == (withOwnDate ? "event" : "storage"))
            #expect(events.first?.date == (withOwnDate
                ? JSONValue.date("2026-10-05T12:30:05.123456Z")
                : Date(timeIntervalSince1970: 1_791_216_000)))
        }
    }

    @Test func schemaAntigoSemDataDaRespostaDeclaraPrecisaoDeArmazenamento() throws {
        try fixture { root in
            let source = root.appendingPathComponent("sessions.db")
            try database(source, sql: """
                CREATE TABLE sessions(id TEXT,model TEXT);
                INSERT INTO sessions VALUES('s','modelo');
                CREATE TABLE message_nodes(node_id INTEGER,session_id TEXT,created_at INTEGER,chat_message TEXT);
                INSERT INTO message_nodes VALUES(1,'s',1791216000,
                  '{"metadata":{"metrics":{"input_tokens":10}}}');
                """)
            let result = try DevinLoader.load(database: source)
            #expect(result.events.first?.metadata?.timePrecision == "storage")
            #expect(result.detail.contains("sem horario proprio da resposta: 1"))
        }
    }

    @Test func migracaoDoLoaderAoArquivoCorrigeMinutosSemPerderOriginaisOuMetadados() throws {
        try fixture { root in
            let source = root.appendingPathComponent("sessions.db")
            let archive = root.appendingPathComponent("usage.sqlite")
            try timelineDatabase(source)
            let incoming = try DevinLoader.load(database: source).events
            var first = incoming[0]
            first.date = Date(timeIntervalSince1970: 1_791_216_000)
            first.sourceEventID = "s:1"
            first.metadata?.cost = "0.12"
            first.metadata?.durationMilliseconds = 123
            first.metadata?.eventDateField = nil
            first.metadata?.sourceTimestampsJSON = nil
            first.metadata?.rawUsageJSON = "{\"context\":{\"future\":7},\"custom\":true}"
            var copied = first
            copied.sourceEventID = "s:2"
            var anonymous = first
            anonymous.sourceEventID = nil
            var second = incoming[1]
            second.date = first.date
            second.sourceEventID = "s:3"
            second.metadata?.eventDateField = nil
            second.metadata?.sourceTimestampsJSON = nil
            let historical = [first, copied, anonymous, anonymous, second]
            try UsageArchive.save(UsageSnapshot(savedAt: Date(), stamps: [:], events: historical), at: archive)
            for stage in 1...6 {
                let old = try UsageArchive.events(at: archive, tools: [.devin])
                let canonical = try DevinLoader.load(database: source, historicalEvents: old).events
                try UsageArchive.save(UsageSnapshot(savedAt: Date(), stamps: [:], events: canonical), at: archive)
                let visible = try UsageArchive.events(at: archive)
                #expect(visible.count == 2, "passada \(stage)")
                #expect(visible.map(\.total) == [100, 900])
                #expect(visible.map(\.date) == incoming.map(\.date))
                #expect(visible.first?.metadata?.cost == "0.12")
                #expect(visible.first?.metadata?.durationMilliseconds == 123)
                #expect(visible.first?.metadata?.rawUsageJSON?.contains("future") == true)
                #expect(try SQLite.query(archive, sql: "SELECT event_key FROM usage_events").count == 7)
            }
        }
    }

    @Test func requestCompartilhadoNaoAutorizaAposentarHistoricoAmbiguo() throws {
        try fixture { root in
            let source = root.appendingPathComponent("sessions.db")
            try timelineDatabase(source)
            var responses = try DevinLoader.load(database: source).events
            let request = responses[0].metadata?.requestID
            responses[1].metadata?.requestID = request
            var anonymous = responses[0]
            anonymous.sourceEventID = nil
            let reconciled = try DevinLoader.reconcileMessages(responses, historicalEvents: [anonymous])
            #expect(reconciled.count == 2)
            #expect(reconciled.allSatisfy { $0.metadata?.supersededLegacyFingerprints == nil })
        }
    }

    @Test func copiasPreservamCamposOpcionaisERawContextoAninhado() throws {
        try fixture { root in
            let source = root.appendingPathComponent("sessions.db")
            try timelineDatabase(source)
            var responses = try DevinLoader.load(database: source).events
            responses[0].metadata?.rawUsageJSON = "{\"context\":{\"current\":1}}"
            var copied = responses[0]
            copied.metadata?.cost = "0.12"
            copied.metadata?.rawUsageJSON = "{\"context\":{\"future\":7}}"
            let reconciled = try DevinLoader.reconcileMessages(responses + [copied], historicalEvents: [])
            #expect(reconciled.count == 2)
            #expect(reconciled.first?.metadata?.cost == "0.12")
            #expect(reconciled.first?.metadata?.rawUsageJSON?.contains("future") == true)
            #expect(reconciled.first?.metadata?.rawUsageJSON?.contains("current") == true)
        }
    }

    @Test func mensagemCanonicaAusenteNaFonteNaoViraAliasDeOutroMinuto() throws {
        try fixture { root in
            let source = root.appendingPathComponent("sessions.db")
            let archive = root.appendingPathComponent("usage.sqlite")
            try timelineDatabase(source)
            let first = try #require(DevinLoader.load(database: source).events.first)
            var other = first
            other.sourceEventID = "s:message:other"
            other.date = first.date.addingTimeInterval(60)
            other.metadata?.eventDateField = nil
            other.metadata?.sourceTimestampsJSON = nil
            try UsageArchive.save(UsageSnapshot(savedAt: Date(), stamps: [:], events: [first, other]), at: archive)
            for _ in 1...6 {
                let historical = try UsageArchive.events(at: archive, tools: [.devin])
                let canonical = try DevinLoader.reconcileMessages([first], historicalEvents: historical)
                #expect(canonical.first?.metadata?.supersededSourceEventIDs?.contains("s:message:other") != true)
                try UsageArchive.save(UsageSnapshot(savedAt: Date(), stamps: [:], events: canonical), at: archive)
                let visible = try UsageArchive.events(at: archive)
                #expect(visible.count == 2)
                #expect(visible.map(\.sourceEventID) == [first.sourceEventID, other.sourceEventID])
                #expect(visible.map(\.date) == [first.date, other.date])
                #expect(visible.map(\.total) == [first.total, other.total])
            }
        }
    }

    private func timelineDatabase(
        _ path: URL, conflictingCopy: Bool = false, invalidDate: Bool = false
    ) throws {
        let firstDate = invalidDate ? "invalida" : "2026-10-05T12:30:05.123456Z"
        let first = """
            {"message_id":"a","metadata":{"created_at":"\(firstDate)","request_id":"r-a",
            "generation_model":"modelo","metrics":{"input_tokens":100}}}
            """
        let copy = conflictingCopy ? first.replacingOccurrences(of: ":100", with: ":101") : first
        let second = """
            {"message_id":"b","metadata":{"created_at":"2026-10-05T12:31:05.123456Z",
            "request_id":"r-b","generation_model":"modelo","metrics":{"input_tokens":900}}}
            """
        try database(path, sql: """
            CREATE TABLE sessions(id TEXT,model TEXT);
            INSERT INTO sessions VALUES('s','modelo');
            CREATE TABLE message_nodes(node_id INTEGER,session_id TEXT,created_at INTEGER,chat_message TEXT);
            INSERT INTO message_nodes VALUES(1,'s',1791216000,'\(first)');
            INSERT INTO message_nodes VALUES(2,'s',1791216060,'\(copy)');
            INSERT INTO message_nodes VALUES(3,'s',1791216060,'\(second)');
            """)
    }
}
