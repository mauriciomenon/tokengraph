import Foundation
import SQLite3
import Testing

@testable import TokenGraphCore

struct ArchiveSemanticValidationTests {
    private func withArchive(_ body: (URL, TokenEvent) throws -> Void) throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(
            "tg-semantic-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer {
            do { try FileManager.default.removeItem(at: directory) } catch { Issue.record(error) }
        }
        let url = directory.appendingPathComponent("usage.sqlite3")
        let event = TokenEvent(
            date: Date(timeIntervalSince1970: 1_700_000_000), tool: .codex, model: "modelo",
            input: 8, output: 2, cache: 3, total: 10, sourceEventID: "response-a")
        try UsageArchive.save(UsageSnapshot(savedAt: Date(), stamps: [:], events: [event]), at: url)
        try body(url, event)
    }

    @Test(arguments: [
        "reasoning", "cacheRead", "cacheWrite", "duration", "infinity", "raw", "array", "cache", "timestamps"
    ])
    func gravacaoRejeitaSemanticaInvalidaSemAlterarHistorico(_ field: String) throws {
        try withArchive { url, original in
            var invalid = original
            invalid.metadata = UsageMetadata()
            switch field {
            case "reasoning": invalid.metadata?.reasoningTokens = -1
            case "cacheRead": invalid.metadata?.cacheReadTokens = -1
            case "cacheWrite": invalid.metadata?.cacheWriteTokens = -1
            case "duration": invalid.metadata?.durationMilliseconds = -1
            case "infinity": invalid.metadata?.durationMilliseconds = .infinity
            case "raw": invalid.metadata?.rawUsageJSON = "invalido"
            case "array": invalid.metadata?.rawUsageJSON = "[]"
            case "timestamps": invalid.metadata?.sourceTimestampsJSON = "[]"
            default: invalid.cache = invalid.input + 1
            }
            #expect(throws: UsageArchive.Failure.self) {
                try UsageArchive.save(
                    UsageSnapshot(savedAt: Date().addingTimeInterval(1), stamps: [:], events: [invalid]), at: url)
            }
            let restored = try UsageArchive.events(at: url)
            #expect(restored == [original])
        }
    }

    @Test(arguments: ["", " \n\t"])
    func identidadeDeclaradaVaziaNaoPodeDeduplicarChamadas(_ identity: String) throws {
        try withArchive { url, original in
            var invalid = original
            invalid.sourceEventID = identity
            #expect(throws: UsageArchive.Failure.self) {
                try UsageArchive.save(
                    UsageSnapshot(savedAt: Date().addingTimeInterval(1), stamps: [:], events: [invalid]), at: url)
            }
            let restored = try UsageArchive.events(at: url)
            #expect(restored == [original])
        }
    }

    @Test(arguments: ["invalido", "[]", "null"])
    func evidenciaBrutaDaFonteDeveSerObjetoJson(_ raw: String) throws {
        try withArchive { url, original in
            var invalid = original
            invalid.metadata = UsageMetadata()
            invalid.metadata?.sourceUsageJSON = raw
            #expect(throws: UsageArchive.Failure.self) {
                try UsageArchive.save(
                    UsageSnapshot(savedAt: Date().addingTimeInterval(1), stamps: [:], events: [invalid]), at: url)
            }
            let restored = try UsageArchive.events(at: url)
            #expect(restored == [original])
        }
    }

    @Test(arguments: [
        "event_date=event_date+60",
        "metadata_json='{\"reasoningTokens\":-1}'",
        "metadata_json='{\"cacheReadTokens\":-1}'",
        "metadata_json='{\"cacheWriteTokens\":-1}'",
        "metadata_json='{\"durationMilliseconds\":-1}'",
        "metadata_json='{\"rawUsageJSON\":\"invalido\"}'",
        "metadata_json='{\"rawUsageJSON\":\"[]\"}'",
        "metadata_json='{\"sourceTimestampsJSON\":\"[]\"}'",
        "metadata_json='{\"sourceUsageJSON\":\"[]\"}'",
        "source_event_id=''",
        "source_event_id='   '",
        "cache_tokens=input_tokens+1"
    ])
    func leituraEValidacaoRejeitamCorrupcaoSemantica(_ mutation: String) throws {
        try withArchive { url, _ in
            var database: OpaquePointer?
            #expect(sqlite3_open(url.path, &database) == SQLITE_OK)
            defer { sqlite3_close(database) }
            #expect(sqlite3_exec(database, "UPDATE usage_events SET \(mutation)", nil, nil, nil) == SQLITE_OK)
            #expect(throws: UsageArchive.Failure.self) { _ = try UsageArchive.events(at: url) }
            #expect(throws: UsageArchive.Failure.self) { _ = try UsageArchive.load(at: url) }
            #expect(throws: UsageArchive.Failure.self) { try UsageArchive.validate(at: url) }
        }
    }

    @Test func opcionaisAusentesEJsonDesconhecidoPermanecemValidos() throws {
        try withArchive { url, original in
            var enriched = original
            enriched.metadata = UsageMetadata()
            let raw = "{\"future\":null,\"nested\":{\"future_counter\":123}}"
            enriched.metadata?.rawUsageJSON = raw
            enriched.metadata?.sourceUsageJSON = raw
            try UsageArchive.save(
                UsageSnapshot(savedAt: Date().addingTimeInterval(1), stamps: [:], events: [enriched]), at: url)
            let restored = try UsageArchive.events(at: url)
            #expect(restored == [enriched])
            try UsageArchive.validate(at: url)
        }
    }

    @Test(arguments: [Date.distantPast, Date.distantFuture, Date(timeIntervalSince1970: 1_700_000_000.123456)])
    func duasRepresentacoesDaDataPreservamPrecisao(_ date: Date) throws {
        try withArchive { url, original in
            var event = original
            event.date = date
            try UsageArchive.save(
                UsageSnapshot(savedAt: Date().addingTimeInterval(1), stamps: [:], events: [event]), at: url)
            let restored = try UsageArchive.events(at: url)
            #expect(restored == [event])
            try UsageArchive.validate(at: url)
        }
    }

    @Test func cacheLegadoSemCamposExtrasContinuaMigravel() throws {
        try withArchive { url, original in
            var legacy = original
            legacy.sourceEventID = "legado"
            let source = url.deletingLastPathComponent().appendingPathComponent("legacy.plist")
            let backup = url.deletingLastPathComponent().appendingPathComponent("backup.sqlite3")
            var snapshot = UsageSnapshot(savedAt: Date(timeIntervalSince1970: 10), stamps: [:], events: [legacy])
            snapshot.version = 4
            try UsageCache.save(snapshot, destinations: [source])
            _ = try UsageCache.loadChecked(archiveURL: url, backupURL: backup, sources: [source])
            let restored = try UsageArchive.events(at: url)
            #expect(Set(restored.compactMap(\.sourceEventID)) == ["response-a", "legado"])
            try UsageArchive.validate(at: url)
        }
    }

    @Test(arguments: ["divergente", "ausente", "invalido", "semEvidencia"])
    func horarioDeclaradoDeveCorresponderAEvidencia(_ invalidity: String) throws {
        try withArchive { url, original in
            var invalid = original
            invalid.metadata = UsageMetadata()
            invalid.metadata?.eventDateField = invalidity == "ausente" ? "time.created" : "timestamp"
            switch invalidity {
            case "divergente": invalid.metadata?.sourceTimestampsJSON = "{\"timestamp\":1700000060000}"
            case "invalido": invalid.metadata?.sourceTimestampsJSON = "{\"timestamp\":\"invalido\"}"
            case "semEvidencia": break
            default: invalid.metadata?.sourceTimestampsJSON = "{\"time\":{\"completed\":1700000000000}}"
            }
            #expect(throws: UsageArchive.Failure.self) {
                try UsageArchive.save(
                    UsageSnapshot(savedAt: Date().addingTimeInterval(1), stamps: [:], events: [invalid]), at: url)
            }
            let restored = try UsageArchive.events(at: url)
            #expect(restored == [original])
        }
    }

    @Test(arguments: ["milissegundos", "numeroTexto", "iso", "aninhado", "horariosAlternativos"])
    func horarioEscolhidoConfereSemConfundirGravacaoComResposta(_ format: String) throws {
        try withArchive { url, original in
            var event = original
            event.metadata = UsageMetadata()
            event.metadata?.eventDateField = "timestamp"
            switch format {
            case "milissegundos": event.metadata?.sourceTimestampsJSON = "{\"timestamp\":1700000000123.456}"
            case "numeroTexto": event.metadata?.sourceTimestampsJSON = "{\"timestamp\":\"1700000000123.456\"}"
            case "iso": event.metadata?.sourceTimestampsJSON = "{\"timestamp\":\"2023-11-14T22:13:20.123456Z\"}"
            case "aninhado":
                event.metadata?.eventDateField = "time.created"
                event.metadata?.sourceTimestampsJSON = "{\"time\":{\"created\":1700000000123.456}}"
            default:
                event.metadata?.eventDateField = "response_created_at"
                event.metadata?.sourceTimestampsJSON =
                    "{\"created_at\":1701373760000,\"response_created_at\":\"2023-11-14T22:13:20.123456Z\"}"
            }
            event.date = Date(timeIntervalSince1970: 1_700_000_000.123456)
            try UsageArchive.save(
                UsageSnapshot(savedAt: Date().addingTimeInterval(1), stamps: [:], events: [event]), at: url)
            let restored = try UsageArchive.events(at: url)
            #expect(restored == [event])
            try UsageArchive.validate(at: url)
        }
    }

    @Test func adulteracaoDeHorarioFalhaMesmoQuandoColunasDeDataConcordam() throws {
        try withArchive { url, original in
            var event = original
            event.metadata = UsageMetadata()
            event.metadata?.eventDateField = "timestamp"
            event.metadata?.sourceTimestampsJSON = "{\"timestamp\":1700000000000}"
            try UsageArchive.save(
                UsageSnapshot(savedAt: Date().addingTimeInterval(1), stamps: [:], events: [event]), at: url)
            var database: OpaquePointer?
            #expect(sqlite3_open(url.path, &database) == SQLITE_OK)
            defer { sqlite3_close(database) }
            #expect(sqlite3_exec(
                database, "UPDATE usage_events SET event_date=event_date+60,reference_date=reference_date+60",
                nil, nil, nil) == SQLITE_OK)
            #expect(throws: UsageArchive.Failure.self) { _ = try UsageArchive.events(at: url) }
            #expect(throws: UsageArchive.Failure.self) { try UsageArchive.validate(at: url) }
        }
    }
}
