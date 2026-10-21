import Foundation
import Testing

@testable import TokenGraphCore

struct DeepSeekArchiveTests {
    private func withArchive(_ body: (URL, URL) throws -> Void) throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("tg-deepseek-\(UUID())")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { do { try FileManager.default.removeItem(at: root) } catch { Issue.record(error) } }
        try body(root.appendingPathComponent("usage.sqlite3"), root.appendingPathComponent("backup.sqlite3"))
    }

    private func event() -> TokenEvent {
        var metadata = UsageMetadata()
        metadata.timePrecision = "event"
        metadata.sourcePath = "/fonte/removida.jsonl"
        metadata.rawUsageJSON = #"{"tokens":12,"future_counter":9}"#
        metadata.sourceUsageJSON = #"{"model":"deepseek-v4-flash","future_source":true}"#
        return TokenEvent(
            date: Date(timeIntervalSince1970: 1_790_208_000), tool: .codex,
            model: "deepseek-v4-flash", input: 10, output: 2, cache: 3, total: 12,
            provider: "deepseek", sourceEventID: "response-deepseek", metadata: metadata)
    }

    private func removeResolution(at archive: URL, dropColumns: Bool = false) throws {
        try UsageArchive.withDatabase(archive, writing: true) { database, _ in
            try UsageArchive.execute(database, """
                UPDATE usage_events SET metadata_json=json_set(
                  json_remove(metadata_json,'$.modelResolution'),'$.futureMetadata',json('{"keep":true}'))
                """)
            if dropColumns {
                try UsageArchive.execute(database, """
                    ALTER TABLE usage_events DROP COLUMN resolved_model;
                    ALTER TABLE usage_events DROP COLUMN model_resolution_basis;
                    ALTER TABLE usage_events DROP COLUMN model_resolution_evidence;
                    """)
            }
        }
    }

    @Test func migracaoSemFontesPreservaIdentidadeEOriginaisEAtualizaBackup() throws {
        try withArchive { archive, backup in
            let original = event()
            try UsageArchive.save(UsageSnapshot(savedAt: Date(), stamps: [:], events: [original]), at: archive)
            try UsageArchive.save(UsageSnapshot(savedAt: Date(), stamps: [:], events: []), at: archive)
            try removeResolution(at: archive, dropColumns: true)
            let immutable = """
                SELECT event_key,fingerprint,event_date,reference_date,tool,model,input_tokens,output_tokens,
                  cache_tokens,total_tokens,provider,qualified_model,model_fallback,source_event_id,
                  active_generation,active_order,superseded_by,legacy_import,legacy_scope,
                  json_extract(metadata_json,'$.rawUsageJSON') AS raw_usage,
                  json_extract(metadata_json,'$.sourceUsageJSON') AS source_usage,
                  json_extract(metadata_json,'$.futureMetadata') AS future_metadata FROM usage_events
                """
            let before = try SQLite.query(archive, sql: immutable)
            let loaded = try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [])
            #expect(loaded?.events.isEmpty == true)
            #expect(try SQLite.query(archive, sql: immutable) == before)
            let archived = try #require(try UsageArchive.events(at: archive).first)
            #expect(archived.metadata?.modelResolution == DeepSeekModelResolution.resolve(original))
            let row = try #require(try SQLite.query(archive, sql: """
                SELECT resolved_model,model_resolution_basis,model_resolution_evidence FROM usage_events
                """).first)
            #expect(row["resolved_model"] == "deepseek-v4.1-flash")
            #expect(row["model_resolution_basis"] == "official-api-alias")
            #expect(row["model_resolution_evidence"]?.contains("api-docs.deepseek.com") == true)
            #expect(try UsageArchive.events(at: backup) == [archived])
            let annotations = try SQLite.query(archive, sql: "SELECT metadata_json FROM usage_events")
            #expect(try UsageArchive.annotateModelResolutions(at: archive) == false)
            _ = try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [])
            #expect(try SQLite.query(archive, sql: "SELECT metadata_json FROM usage_events") == annotations)
            let recovered = archive.deletingLastPathComponent().appendingPathComponent("recovered.sqlite3")
            _ = try UsageCache.loadChecked(archiveURL: recovered, backupURL: backup, sources: [])
            #expect(try UsageArchive.events(at: recovered) == [archived])
        }
    }

    @Test func gravacaoResolveEvidenciaMescladaSemApagarCampoFuturo() throws {
        try withArchive { archive, _ in
            var original = event()
            original.provider = "openrouter"
            original.qualifiedModel = "deepseek-ai/deepseek-v4-flash-0731"
            try UsageArchive.save(UsageSnapshot(savedAt: Date(), stamps: [:], events: [original]), at: archive)
            try removeResolution(at: archive)
            var incoming = original
            incoming.provider = nil
            incoming.qualifiedModel = nil
            incoming.metadata = nil
            try UsageArchive.save(UsageSnapshot(savedAt: Date(), stamps: [:], events: [incoming]), at: archive)
            let merged = try #require(try UsageArchive.events(at: archive).first)
            #expect(merged.metadata?.modelResolution?.canonicalModel == "deepseek-v4.0-flash")
            #expect(merged.metadata?.modelResolution?.basis == "qualified-build")
            #expect(merged.metadata?.sourceUsageJSON == original.metadata?.sourceUsageJSON)
            let row = try #require(try SQLite.query(archive, sql: """
                SELECT json_extract(metadata_json,'$.futureMetadata.keep') AS future FROM usage_events
                """).first)
            #expect(row["future"] == "1")
            incoming.metadata = UsageMetadata()
            incoming.metadata?.effectiveModel = "deepseek-v4.1-flash"
            try UsageArchive.save(UsageSnapshot(savedAt: Date(), stamps: [:], events: [incoming]), at: archive)
            let updated = try #require(try UsageArchive.events(at: archive).first)
            #expect(updated.metadata?.modelResolution?.canonicalModel == "deepseek-v4.1-flash")
            #expect(updated.metadata?.modelResolution?.basis == "response-version")
        }
    }

    @Test func falhaAntesDoCommitNaoPublicaAnotacaoHistorica() throws {
        try withArchive { archive, _ in
            let original = event()
            try UsageArchive.save(UsageSnapshot(savedAt: Date(), stamps: [:], events: [original]), at: archive)
            try removeResolution(at: archive)
            let before = try SQLite.query(archive, sql: "SELECT * FROM usage_events")
            #expect(throws: LoaderError.self) {
                try UsageArchive.save(
                    UsageSnapshot(savedAt: Date(), stamps: [:], events: []), at: archive,
                    beforeCommit: { throw LoaderError.message("interrupcao") })
            }
            #expect(try SQLite.query(archive, sql: "SELECT * FROM usage_events") == before)
            #expect(try UsageArchive.annotateModelResolutions(at: archive))
        }
    }

    @Test func anotacaoForaDaRegraNaoSobreviveNemApagaOriginais() throws {
        try withArchive { archive, _ in
            var original = event()
            original.model = "deepseek-v3.2"
            try UsageArchive.save(UsageSnapshot(savedAt: Date(), stamps: [:], events: [original]), at: archive)
            try UsageArchive.withDatabase(archive, writing: true) { database, deadline in
                try UsageArchive.execute(database, """
                    UPDATE usage_events SET metadata_json=json_set(metadata_json,'$.modelResolution',
                      json('{"canonicalModel":"errado","basis":"antiga","evidence":"antiga","ruleVersion":1}'))
                    """)
                #expect(try UsageArchive.annotateModelResolutions(database, deadline: deadline))
            }
            let restored = try #require(try UsageArchive.events(at: archive).first)
            #expect(restored == original)
            #expect(restored.metadata?.sourceUsageJSON == original.metadata?.sourceUsageJSON)
        }
    }

    @Test func cancelamentoEPrazoVencidoPreservamAnotacoesPendentes() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("tg-deepseek-cancel-\(UUID())")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { do { try FileManager.default.removeItem(at: root) } catch { Issue.record(error) } }
        let archive = root.appendingPathComponent("usage.sqlite3")
        try UsageArchive.save(UsageSnapshot(savedAt: Date(), stamps: [:], events: [event()]), at: archive)
        try removeResolution(at: archive)
        let before = try SQLite.query(archive, sql: "SELECT * FROM usage_events")
        let cancelled = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try UsageArchive.annotateModelResolutions(at: archive)
        }
        do {
            _ = try await cancelled.value
            Issue.record("Migracao cancelada nao lancou erro")
        } catch is CancellationError {
            #expect(cancelled.isCancelled)
        } catch {
            Issue.record(error)
        }
        #expect(throws: UsageArchive.Failure.self) {
            try UsageArchive.withDatabase(archive, writing: true) { database, _ in
                _ = try UsageArchive.annotateModelResolutions(
                    database, deadline: SuspendingClock.now.advanced(by: .seconds(-1)))
            }
        }
        #expect(try SQLite.query(archive, sql: "SELECT * FROM usage_events") == before)
    }
}
