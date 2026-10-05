import Foundation
import Testing
@testable import TokenGraphCore

extension LegacyCacheFailureTests {
    @Test func chamadasLedgerComIDsDistintosMantemConsumoMesmoComMensagemComum() throws {
        try fixture { _, archive, _ in
            var historical = try #require(snapshot("request:old", total: 7).events.first)
            historical.metadata = UsageMetadata()
            historical.metadata?.sessionID = "s"
            historical.metadata?.sourcePath = "/fixture/ledger.sqlite"
            historical.metadata?.rawUsageJSON = #"{"recordMetadata":{"assistant_message_id":"m"}}"#
            var current = historical
            current.sourceEventID = "request:new"
            let result = try ZcodeLoader.reconcile(
                [ZcodeLoader.Record(session: "s", message: "m", event: current)],
                transcripts: [:], exactIDs: ["m"], exactEvents: [], historicalEvents: [historical])
            #expect(result.events.count == 2)
            #expect(Set(result.events.compactMap(\.sourceEventID)) == ["request:new", "request:old"])
            #expect(result.events.reduce(0) { $0 + $1.total } == 14)
            #expect(try UsageIdentity.fingerprint(current) == UsageIdentity.fingerprint(historical))
            #expect(result.events.allSatisfy { $0.metadata?.supersededSourceEventIDs?.isEmpty != false })
            try UsageArchive.save(UsageSnapshot(savedAt: Date(), stamps: [:], events: [historical]), at: archive)
            try UsageArchive.save(UsageSnapshot(savedAt: Date(), stamps: [:], events: result.events), at: archive)
            let visible = try UsageArchive.events(at: archive)
            #expect(visible.count == 2)
            #expect(Set(visible.compactMap(\.sourceEventID)) == ["request:new", "request:old"])
            #expect(visible.reduce(0) { $0 + $1.total } == 14)
            #expect(try SQLite.query(archive, sql: "PRAGMA integrity_check").first?["integrity_check"] == "ok")
        }
    }

    @Test @MainActor func historicoSemSessaoOuCaminhoSobreviveIndiceVazioEBootstrap() async throws {
        var stored: [TokenEvent] = []
        var loaded: UsageSnapshot?
        try fixture { _, archive, _ in
            let original = snapshot("request:old", total: 7)
            try UsageArchive.save(original, at: archive)
            var active = UsageSnapshot(savedAt: Date(), stamps: [:], events: [])
            active.fileRanges = [:]
            try UsageArchive.save(active, at: archive)
            stored = try UsageArchive.events(at: archive)
            loaded = try UsageArchive.load(at: archive)
            #expect(stored == original.events)
            #expect(stored.first?.metadata?.sessionID == nil)
            #expect(stored.first?.metadata?.sourcePath == nil)
            #expect(loaded?.events.isEmpty == true)
        }
        let historical = stored
        let cached = try #require(loaded)
        var injected = UsageRefreshIO(loadCache: { cached }, save: { _ in
            Issue.record("Bootstrap com indice reutilizavel nao deve regravar o arquivo")
        }, size: { 0 })
        injected.stamps = { _ in .empty }
        injected.history = { _ in historical }
        injected.reconciliationHistory = { historical }
        injected.archiveWarnings = { [] }
        injected.load = { tool, _, _, _, _ in
            Issue.record("Bootstrap com cache valido nao deve reler fontes")
            return UsageLoadResult(events: [], status: ToolStatus(tool: tool, available: false, eventCount: 0))
        }
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        store.detectionScan = { [] }
        store.unsupportedScan = { [] }
        store.skillEventsLoader = { [] }
        store.refreshIO = injected
        await store.bootstrap()
        #expect(store.events == historical)
        #expect(store.events.compactMap(\.sourceEventID) == ["request:old"])
        #expect(store.events.reduce(0) { $0 + $1.total } == 7)
        #expect(store.diskSnapshot?.events.isEmpty == true)
        #expect(store.loadedFromCache)
        #expect(store.lastError == nil)
    }
    @Test func rotacaoLedgerTranscriptLedgerMantemHistoricoSemCicloDeSubstituicao() throws {
        try fixture { _, archive, _ in
            var metadata = UsageMetadata()
            metadata.sessionID = "s"
            metadata.sourcePath = "/fixture/ledger.sqlite"
            metadata.rawUsageJSON = #"{"recordMetadata":{"assistant_message_id":"m"}}"#
            let date = Date(timeIntervalSince1970: 1_700_000_000)
            let first = TokenEvent(date: date, tool: .zcode, model: "modelo", input: 10, output: 2,
                                   cache: 8, total: 12, sourceEventID: "request:a", metadata: metadata)
            let second = TokenEvent(date: date, tool: .zcode, model: "modelo", input: 20, output: 3,
                                    cache: 9, total: 23, sourceEventID: "request:b", metadata: metadata)
            let records = [first, second].map { ZcodeLoader.Record(session: "s", message: "m", event: $0) }
            metadata.sourcePath = "/fixture/transcript.jsonl"
            metadata.rawUsageJSON = #"{"recordMetadata":{"assistantMessageId":"m"}}"#
            let transcript = TokenEvent(date: date, tool: .zcode, model: "modelo", input: 30, output: 5,
                                        cache: 17, total: 35, sourceEventID: "m", metadata: metadata)
            var historical: [TokenEvent] = []
            for stage in 1...6 {
                let usesTranscript = stage == 2 || stage == 5
                let expectedIDs: Set<String> = usesTranscript ? ["m"] : ["request:a", "request:b"]
                let expectedCount = usesTranscript ? 1 : 2
                let result = try ZcodeLoader.reconcile(
                    usesTranscript ? [] : records, transcripts: [:],
                    exactIDs: usesTranscript ? ["m"] : [], exactEvents: usesTranscript ? [transcript] : [],
                    historicalEvents: historical)
                #expect(result.events.count == expectedCount, "Passada \(stage): contagem do loader")
                #expect(result.events.reduce(0) { $0 + $1.total } == 35, "Passada \(stage): TOTAL do loader")
                #expect(Set(result.events.compactMap(\.sourceEventID)) == expectedIDs)
                try UsageArchive.save(UsageSnapshot(savedAt: date.addingTimeInterval(Double(stage)),
                                                   stamps: [:], events: result.events), at: archive)
                historical = try UsageArchive.events(at: archive)
                #expect(historical.count == expectedCount, "Passada \(stage): contagem visivel do SQLite")
                #expect(historical.reduce(0) { $0 + $1.total } == 35, "Passada \(stage): TOTAL visivel do SQLite")
                #expect(Set(historical.compactMap(\.sourceEventID)) == expectedIDs)
                let physical = try SQLite.query(archive, sql: "SELECT source_event_id FROM usage_events")
                let physicalIDs = Set(physical.compactMap { $0["source_event_id"] })
                #expect(physical.count == (stage == 1 ? 2 : 3), "Passada \(stage): linhas fisicas preservadas")
                #expect(physicalIDs == (stage == 1 ? ["request:a", "request:b"] : ["request:a", "request:b", "m"]))
                #expect(try SQLite.query(archive, sql: "PRAGMA integrity_check").first?["integrity_check"] == "ok")
            }
        }
    }

    @Test func cicloPreexistenteRecuperaLedgerAtualSemNovosMarkers() throws {
        try fixture { _, archive, _ in
            var metadata = UsageMetadata()
            metadata.sessionID = "s"
            metadata.sourcePath = "/fixture/ledger.sqlite"
            metadata.rawUsageJSON = #"{"recordMetadata":{"assistant_message_id":"m"}}"#
            var first = try #require(snapshot("request:a", date: 10, total: 12).events.first)
            first.metadata = metadata
            var second = try #require(snapshot("request:b", date: 10, total: 23).events.first)
            second.metadata = metadata
            let records = [first, second].map { ZcodeLoader.Record(session: "s", message: "m", event: $0) }
            var transcript = try #require(snapshot("m", date: 10, total: 35).events.first)
            transcript.metadata = metadata
            transcript.metadata?.sourcePath = "/fixture/transcript.jsonl"
            var historical: [TokenEvent] = []
            for stage in 1...3 {
                let usesTranscript = stage == 2
                let result = try ZcodeLoader.reconcile(
                    usesTranscript ? [] : records, transcripts: [:], exactIDs: usesTranscript ? ["m"] : [],
                    exactEvents: usesTranscript ? [transcript] : [], historicalEvents: historical)
                if stage == 3 {
                    #expect(result.events.contains { $0.metadata?.supersededSourceEventIDs?.contains("m") == true })
                }
                try UsageArchive.save(UsageSnapshot(savedAt: Date(timeIntervalSince1970: Double(stage)),
                                                   stamps: [:], events: result.events), at: archive)
                historical = try UsageArchive.events(at: archive)
                #expect(historical.count == (usesTranscript ? 1 : 2))
                #expect(historical.reduce(0) { $0 + $1.total } == 35)
            }
            try UsageArchive.withDatabase(archive, writing: true) { database, _ in
                try UsageArchive.execute(database, """
                    UPDATE usage_events SET superseded_by='zcode:id:m'
                    WHERE source_event_id IN ('request:a','request:b')
                    """)
            }
            historical = try UsageArchive.events(at: archive)
            #expect(historical.isEmpty)
            let recovered = try ZcodeLoader.reconcile(
                records, transcripts: [:], exactIDs: [], exactEvents: [], historicalEvents: historical)
            #expect(recovered.events.allSatisfy { $0.metadata?.supersededSourceEventIDs?.isEmpty != false })
            try UsageArchive.save(UsageSnapshot(savedAt: Date(timeIntervalSince1970: 4),
                                               stamps: [:], events: recovered.events), at: archive)
            let visible = try UsageArchive.events(at: archive)
            #expect(Set(visible.compactMap(\.sourceEventID)) == ["request:a", "request:b"])
            #expect(visible.count == 2 && visible.reduce(0) { $0 + $1.total } == 35)
            let physical = try SQLite.query(archive, sql: "SELECT source_event_id,superseded_by FROM usage_events")
            #expect(physical.count == 3)
            #expect(physical.first { $0["source_event_id"] == "m" }?["superseded_by"] == "zcode:id:request:a")
            #expect(try SQLite.query(archive, sql: "PRAGMA integrity_check").first?["integrity_check"] == "ok")
        }
    }

    @Test(arguments: ["missing-current", "stale", "legacy", "residual"])
    func restauracaoDeAliasRespeitaAtualidadeOrigemEResidual(scenario: String) throws {
        try fixture { root, archive, _ in
            var first = try #require(snapshot("request:a", date: 10, total: 12).events.first)
            let second = try #require(snapshot("request:b", date: 10, total: 23).events.first)
            try UsageArchive.save(UsageSnapshot(savedAt: Date(timeIntervalSince1970: 10),
                                               stamps: [:], events: [first, second]), at: archive)
            var aggregate = try #require(snapshot("m", date: 20, total: 35).events.first)
            aggregate.metadata = UsageMetadata()
            aggregate.metadata?.supersededSourceEventIDs = ["request:a", "request:b"]
            try UsageArchive.save(UsageSnapshot(savedAt: Date(timeIntervalSince1970: 20),
                                               stamps: [:], events: [aggregate]), at: archive)
            #expect(try UsageArchive.events(at: archive).map(\.sourceEventID) == ["m"])
            first.metadata = UsageMetadata()
            first.metadata?.supersededSourceEventIDs = ["m"]
            aggregate.metadata?.reconciledResidual = true
            let current = scenario == "residual" ? [first, aggregate] : [first]
            var restoration = UsageSnapshot(savedAt: Date(timeIntervalSince1970: scenario == "stale" ? 19 : 30),
                                            stamps: [:], events: current)
            let source = root.appendingPathComponent("old.plist").path
            let importing = scenario == "legacy"
            if importing { restoration.version = 12 }
            let legacy: (String, FileStamp)? = importing ? (source, FileStamp(path: source, size: 1, mtime: 30)) : nil
            try UsageArchive.save(restoration, at: archive, legacyImport: legacy)
            let visible = try UsageArchive.events(at: archive)
            let expectedID = scenario == "missing-current" ? "request:a" : "m"
            let expectedTotal = scenario == "missing-current" ? 12 : 35
            #expect(visible.compactMap(\.sourceEventID) == [expectedID])
            #expect(visible.reduce(0) { $0 + $1.total } == expectedTotal)
            let physical = try SQLite.query(archive,
                sql: "SELECT source_event_id,superseded_by FROM usage_events ORDER BY source_event_id")
            #expect(physical.count == 3)
            #expect(physical.first { $0["source_event_id"] == "request:b" }?["superseded_by"] == "zcode:id:m")
            if scenario != "missing-current" {
                #expect(physical.first { $0["source_event_id"] == "request:a" }?["superseded_by"] == "zcode:id:m")
            }
            if scenario == "stale" || importing {
                #expect(try UsageArchive.load(at: archive)?.events.compactMap(\.sourceEventID) == ["m"])
            }
            #expect(try SQLite.query(archive, sql: "PRAGMA integrity_check").first?["integrity_check"] == "ok")
        }
    }

}
