import Foundation
import SQLite3
import Testing

@testable import TokenGraphCore

struct UsageArchiveTests {
    private func withArchive(_ body: (URL) throws -> Void) throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(
            "tg-archive-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer {
            do { try FileManager.default.removeItem(at: directory) } catch { Issue.record(error) }
        }
        try body(directory.appendingPathComponent("usage.sqlite3"))
    }

    private func event(_ id: String? = nil, total: Int = 10) -> TokenEvent {
        TokenEvent(
            date: Date(timeIntervalSince1970: 1_700_000_000), tool: .codex, model: "modelo",
            input: total - 2, output: 2, cache: 3, total: total, sourceEventID: id)
    }

    @Test func historicoSobreviveFonteRemovidaSemDuplicarReimportacao() throws {
        try withArchive { url in
            let first = event("response-a")
            try UsageArchive.save(
                UsageSnapshot(savedAt: Date(timeIntervalSince1970: 10), stamps: [:], events: [first]), at: url
            )
            try UsageArchive.save(
                UsageSnapshot(savedAt: Date(timeIntervalSince1970: 11), stamps: [:], events: []), at: url)
            #expect(try UsageArchive.load(at: url)?.events.isEmpty == true)
            #expect(try UsageArchive.events(at: url) == [first])
            try UsageArchive.save(
                UsageSnapshot(savedAt: Date(timeIntervalSince1970: 12), stamps: [:], events: [first]), at: url
            )
            #expect(try UsageArchive.events(at: url) == [first])
            #expect(try SQLite.query(url, sql: "PRAGMA integrity_check").first?["integrity_check"] == "ok")
        }
    }

    @Test func indiceLegadoAtualizaBancoExistenteEPermiteBuscaDireta() throws {
        try withArchive { url in
            let snapshot = UsageSnapshot(savedAt: Date(), stamps: [:], events: [event()])
            try UsageArchive.save(snapshot, at: url)
            var database: OpaquePointer?
            #expect(sqlite3_open(url.path, &database) == SQLITE_OK)
            defer { sqlite3_close(database) }
            #expect(sqlite3_exec(database, "DROP INDEX usage_legacy_fingerprint", nil, nil, nil) == SQLITE_OK)
            try UsageArchive.save(snapshot, at: url)
            let plan = try SQLite.query(
                url,
                sql: """
                    EXPLAIN QUERY PLAN SELECT event_key FROM usage_events
                    WHERE tool='codex' AND fingerprint='fingerprint' AND source_event_id IS NULL
                    """)
            #expect(plan.contains { $0["detail"]?.contains("usage_legacy_fingerprint") == true })
            #expect(try UsageArchive.events(at: url) == snapshot.events)
        }
    }

    @Test func migracaoPromoveIdentidadeSemDuplicarEConservaMetadata() throws {
        try withArchive { url in
            let legacy = event()
            try UsageArchive.save(
                UsageSnapshot(
                    savedAt: Date(timeIntervalSince1970: 10), stamps: [:], events: [legacy, legacy]), at: url)
            var modern = event("response-a")
            var metadata = UsageMetadata()
            metadata.reasoningTokens = 2
            metadata.requestedModel = "pedido"
            metadata.effectiveModel = "modelo"
            metadata.sessionID = "sessao"
            metadata.cost = "0.123456789"
            metadata.currency = "USD"
            metadata.rawUsageJSON = "{\"unknown_future_counter\":4}"
            metadata.sourceUsageJSON = metadata.rawUsageJSON
            modern.metadata = metadata
            try UsageArchive.save(
                UsageSnapshot(
                    savedAt: Date(timeIntervalSince1970: 11), stamps: [:],
                    events: [modern, event("response-b")]), at: url)
            #expect(try UsageArchive.events(at: url).count == 2)
            #expect(
                try UsageArchive.events(at: url).first { $0.sourceEventID == "response-a" }?.metadata
                    == metadata)
            try UsageArchive.save(
                UsageSnapshot(
                    savedAt: Date(timeIntervalSince1970: 12), stamps: [:],
                    events: [event("response-a"), event("response-b")]), at: url)
            #expect(
                try UsageArchive.events(at: url).first { $0.sourceEventID == "response-a" }?.metadata
                    == metadata)
        }
    }

    @Test func loteFalhoNaoAlteraHistoricoNemIndice() throws {
        try withArchive { url in
            let original = UsageSnapshot(
                savedAt: Date(timeIntervalSince1970: 10), stamps: [:], events: [event("a")])
            try UsageArchive.save(original, at: url)
            #expect(throws: LoaderError.self) {
                try UsageArchive.save(
                    UsageSnapshot(
                        savedAt: Date(timeIntervalSince1970: 11), stamps: [:], events: [event("b")]), at: url,
                    beforeCommit: { throw LoaderError.message("interrupcao") })
            }
            #expect(try UsageArchive.events(at: url) == original.events)
            #expect(try UsageArchive.load(at: url)?.savedAt == original.savedAt)
        }
    }

    @Test func agregadoCobertoPermaneceArquivadoMasNaoSomaOutraVez() throws {
        try withArchive { url in
            try UsageArchive.save(
                UsageSnapshot(
                    savedAt: Date(timeIntervalSince1970: 10), stamps: [:], events: [event("aggregate")]),
                at: url)
            var detail = event("detail")
            detail.metadata = UsageMetadata()
            detail.metadata?.supersededSourceEventIDs = ["aggregate"]
            try UsageArchive.save(
                UsageSnapshot(savedAt: Date(timeIntervalSince1970: 11), stamps: [:], events: [detail]),
                at: url)
            #expect(try UsageArchive.events(at: url) == [detail])
            #expect(try SQLite.query(url, sql: "SELECT count(*) AS n FROM usage_events").first?["n"] == "2")
        }
    }

    @Test func snapshotAtrasadoNaoSubstituiIndiceMaisNovo() throws {
        try withArchive { url in
            let latest = UsageSnapshot(
                savedAt: Date(timeIntervalSince1970: 20), stamps: [:], events: [event("new")])
            try UsageArchive.save(latest, at: url)
            try UsageArchive.save(
                UsageSnapshot(savedAt: Date(timeIntervalSince1970: 10), stamps: [:], events: [event("old")]),
                at: url)
            #expect(try UsageArchive.load(at: url)?.events == latest.events)
            #expect(try UsageArchive.events(at: url).count == 2)
        }
    }

    @Test func enriquecimentoDeDuplicataESnapshotAtrasadoPreservaNulls() throws {
        try withArchive { url in
            var response = event("a")
            response.metadata = UsageMetadata()
            response.metadata?.rawUsageJSON = "{\"future\":null,\"total_tokens\":10}"
            try UsageArchive.save(
                UsageSnapshot(savedAt: Date(timeIntervalSince1970: 20), stamps: [:],
                              events: [response, response]), at: url)
            #expect(try UsageArchive.events(at: url).first?.metadata?.rawUsageJSON == response.metadata?.rawUsageJSON)
            try UsageArchive.save(
                UsageSnapshot(savedAt: Date(timeIntervalSince1970: 10), stamps: [:], events: [response]), at: url)
            #expect(try UsageArchive.events(at: url).first?.metadata?.rawUsageJSON == response.metadata?.rawUsageJSON)
        }
    }

    @Test func overflowAgregadoRejeitaLoteSemCorromperHistorico() throws {
        try withArchive { url in
            let existing = event("existing")
            try UsageArchive.save(
                UsageSnapshot(savedAt: Date(timeIntervalSince1970: 10), stamps: [:], events: [existing]),
                at: url)
            #expect(throws: UsageArchive.Failure.self) {
                try UsageArchive.save(
                    UsageSnapshot(
                        savedAt: Date(timeIntervalSince1970: 11), stamps: [:],
                        events: [event("large", total: Int.max)]), at: url)
            }
            #expect(try UsageArchive.events(at: url) == [existing])
        }
    }

    @Test func backupSQLitePreservaHistoricoEDescritor() throws {
        try withArchive { url in
            let data = UsageSnapshot(savedAt: Date(), stamps: [:], events: [event("a")])
            try UsageArchive.save(data, at: url)
            let backup = url.deletingLastPathComponent().appendingPathComponent("backup.sqlite3")
            try UsageArchive.backup(from: url, to: backup)
            #expect(try UsageArchive.events(at: backup) == data.events)
            #expect(try UsageArchive.load(at: backup)?.events == data.events)
        }
    }

    @Test func metadataParcialNaoApagaCamposConhecidosOuUsoBrutoAnterior() throws {
        try withArchive { url in
            var first = event("a")
            first.metadata = UsageMetadata()
            first.metadata?.cost = "0.01"
            first.metadata?.reasoningTokens = 2
            first.metadata?.rawUsageJSON = "{\"known\":7,\"future\":9}"
            try UsageArchive.save(
                UsageSnapshot(savedAt: Date(timeIntervalSince1970: 10), stamps: [:], events: [first]), at: url
            )
            var partial = event("a")
            partial.metadata = UsageMetadata()
            partial.metadata?.sessionID = "session-a"
            partial.metadata?.rawUsageJSON = "{\"known\":8}"
            try UsageArchive.save(
                UsageSnapshot(savedAt: Date(timeIntervalSince1970: 11), stamps: [:], events: [partial]),
                at: url)
            let metadata = try #require(try UsageArchive.events(at: url).first?.metadata)
            #expect(metadata.cost == "0.01")
            #expect(metadata.reasoningTokens == 2)
            #expect(metadata.sessionID == "session-a")
            let raw =
                try JSONSerialization.jsonObject(with: Data(#require(metadata.rawUsageJSON).utf8))
                as? [String: Int]
            #expect(raw == ["known": 8, "future": 9])
        }
    }

    @Test func substituicaoLegadaPrecisaNaoConsomeOutraOcorrenciaNaReleitura() throws {
        try withArchive { url in
            let old = event(total: 20)
            try UsageArchive.save(
                UsageSnapshot(savedAt: Date(timeIntervalSince1970: 10), stamps: [:], events: [old, old]),
                at: url)
            var replacement = event("a", total: 20)
            replacement.metadata = UsageMetadata()
            replacement.metadata?.sourcePath = "/source/a.jsonl"
            replacement.metadata?.supersededLegacyFingerprints = [try UsageIdentity.fingerprint(old)]
            for generation in 11...13 {
                try UsageArchive.save(
                    UsageSnapshot(
                        savedAt: Date(timeIntervalSince1970: Double(generation)), stamps: [:],
                        events: [replacement]), at: url)
                #expect(try UsageArchive.events(at: url).count == 2)
                #expect(try UsageArchive.events(at: url).reduce(0) { $0 + $1.total } == 40)
            }
        }
    }

    @Test func migracaoPreservaOriginaisECorrigeBreakdownOpenCodexComContratoConhecido() throws {
        try withArchive { url in
            let codex = event()
            let old = TokenEvent(
                date: codex.date, tool: .opencodex, model: "modelo",
                input: 130, output: 25, cache: 30, total: 120)
            let snapshot = UsageSnapshot(
                version: 12, savedAt: Date(timeIntervalSince1970: 10), stamps: [:],
                events: [codex, old], fileRanges: ["/source/codex.jsonl": 0..<1])
            let migrated = normalized(snapshot)
            #expect(snapshot.events[1].input == 130)
            #expect(migrated.events[0].metadata?.sourcePath == "/source/codex.jsonl")
            #expect(migrated.events[1].input == 100)
            #expect(migrated.events[1].output == 20)
            #expect(migrated.events[1].total == 120)
            try UsageArchive.save(migrated, at: url)
            var modern = migrated.events[1]
            modern.sourceEventID = "request-a"
            try UsageArchive.save(
                UsageSnapshot(savedAt: Date(timeIntervalSince1970: 11), stamps: [:], events: [modern]),
                at: url)
            #expect(try UsageArchive.events(at: url).count == 2)
        }
    }

    @Test func metadataCompactaPreservaCopiasEFormatoCodable() throws {
        var original = event("a")
        original.metadata = UsageMetadata()
        original.metadata?.cost = "0.01"
        var copy = original
        copy.metadata?.cost = "0.02"
        #expect(original.metadata?.cost == "0.01")
        #expect(copy.metadata?.cost == "0.02")
        #expect(MemoryLayout<TokenEvent>.stride <= 192)
        let encoded = try JSONEncoder().encode(copy)
        let json = try JSONSerialization.jsonObject(with: encoded) as? [String: Any]
        #expect((json?["metadata"] as? [String: Any])?["cost"] as? String == "0.02")
        #expect(try JSONDecoder().decode(TokenEvent.self, from: encoded) == copy)
    }
}

struct PreferencesIntegrityTests {
    private func withSettings(_ body: (URL) throws -> Void) throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(
            "tg-pref-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer {
            do { try FileManager.default.removeItem(at: directory) } catch { Issue.record(error) }
        }
        try body(directory.appendingPathComponent("settings.json"))
    }

    @Test(.enabled(if: geteuid() != 0)) func arquivoIlegivelNuncaEhSubstituidoPorDefaults() throws {
        try withSettings { url in
            var original = AppSettings()
            original.modelBarLimit = 7
            let data = try JSONEncoder().encode(original)
            try data.write(to: url)
            try FileManager.default.setAttributes([.posixPermissions: 0o200], ofItemAtPath: url.path)
            defer {
                do {
                    try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
                } catch { Issue.record(error) }
            }
            #expect(throws: (any Error).self) { try SettingsStore.loadChecked(from: url) }
            #expect(throws: (any Error).self) { try SettingsStore.save(AppSettings(), to: url) }
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
            #expect(try Data(contentsOf: url) == data)
        }
    }

    @Test func concorrenciaNaoSobrescrevePreferenciasDeOutraInstancia() throws {
        try withSettings { url in
            let original = AppSettings()
            try SettingsStore.save(original, to: url)
            var other = original
            other.modelBarLimit = 7
            try SettingsStore.save(other, to: url, expectedOriginal: original)
            var stale = original
            stale.modelBarLimit = 9
            #expect(throws: SettingsStore.WriteConflict.self) {
                try SettingsStore.save(stale, to: url, expectedOriginal: original)
            }
            #expect(try SettingsStore.loadChecked(from: url).modelBarLimit == 7)
        }
    }

    @Test func arquivoCorrompidoRecuperaCopiaAnteriorComprovada() throws {
        try withSettings { url in
            var settings = AppSettings()
            settings.modelBarLimit = 7
            try SettingsStore.save(settings, to: url)
            settings.modelBarLimit = 9
            try SettingsStore.save(settings, to: url)
            try Data("invalid".utf8).write(to: url)
            #expect(try SettingsStore.loadChecked(from: url).modelBarLimit == 7)
            #expect(try SettingsStore.loadChecked(from: url).modelBarLimit == 7)
            let backups = try FileManager.default.contentsOfDirectory(
                at: url.deletingLastPathComponent(), includingPropertiesForKeys: nil
            )
            .filter { $0.lastPathComponent.hasPrefix("settings.corrupt-") }
            #expect(backups.count == 1)
            #expect(try Data(contentsOf: #require(backups.first)) == Data("invalid".utf8))
        }
    }

    @Test func regravacaoMesmoTamanhoEMtimeInvalidaStamp() throws {
        try withSettings { url in
            try Data("old".utf8).write(to: url)
            let original = try UsageCache.checkedStamp(for: url)
            try Data("new".utf8).write(to: url, options: .atomic)
            try FileManager.default.setAttributes(
                [.modificationDate: Date(timeIntervalSince1970: original.mtime)], ofItemAtPath: url.path)
            #expect(try UsageCache.checkedStamp(for: url) != original)
        }
    }
}

extension UsageArchiveTests {
    @Test(arguments: [-1e300, 1e300, Double.infinity]) func datasForaDosLimitesRejeitamLote(timestamp: Double)
        throws {
        try withArchive { url in
            let original = event("original")
            try UsageArchive.save(
                UsageSnapshot(savedAt: Date(timeIntervalSince1970: 10), stamps: [:], events: [original]),
                at: url)
            var invalid = event("invalid")
            invalid.date = Date(timeIntervalSinceReferenceDate: timestamp)
            #expect(throws: UsageArchive.Failure.self) {
                try UsageArchive.save(
                    UsageSnapshot(savedAt: Date(timeIntervalSince1970: 11), stamps: [:], events: [invalid]),
                    at: url)
            }
            #expect(try UsageArchive.events(at: url) == [original])
        }
    }

    @Test(arguments: ["input_tokens='invalid'", "model_fallback=2", "reference_date=1e300"])
    func leituraRejeitaTiposEDataInvalidos(mutation: String) throws {
        try withArchive { url in
            try UsageArchive.save(
                UsageSnapshot(savedAt: Date(), stamps: [:], events: [event("original")]), at: url)
            var pointer: OpaquePointer?
            #expect(sqlite3_open_v2(url.path, &pointer, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK)
            let database = try #require(pointer)
            defer { sqlite3_close(database) }
            #expect(sqlite3_exec(database, "UPDATE usage_events SET \(mutation)", nil, nil, nil) == SQLITE_OK)
            #expect(throws: UsageArchive.Failure.self) { try UsageArchive.events(at: url) }
            #expect(throws: UsageArchive.Failure.self) { try UsageArchive.load(at: url) }
        }
    }
}

private func normalized(_ snapshot: UsageSnapshot) -> UsageSnapshot {
    var copy = snapshot
    UsageCache.normalizeLegacySnapshot(&copy)
    return copy
}
