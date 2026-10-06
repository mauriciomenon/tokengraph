import Foundation
import Testing

@testable import TokenGraphCore

struct ArchiveBoundaryConsistencyTests {
    @Test func duplicatasLegadasDivergentesDaFonteAtualConservamContratoDeImportacao() throws {
        let fixture = ArchiveMigrationTests()
        try fixture.fixture { root, archive, backup in
            let current = fixture.event("igual", total: 20)
            try UsageArchive.save(fixture.snapshot([current], saved: 20), at: archive)
            let old = fixture.event("igual", total: 10)
            let snapshot = fixture.snapshot([old, old], saved: 10)
            let source = root.appendingPathComponent("legado.json")
            let content = try JSONEncoder().encode(snapshot)
            try content.write(to: source)
            _ = try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [source])
            #expect(try UsageArchive.events(at: archive) == [current])
            #expect(try UsageArchive.legacyImports(at: archive)[source.path] != nil)
            #expect(try UsageArchive.hasLegacyFailure(path: source.path, at: archive) == false)
            #expect(try UsageArchive.legacyWarnings(at: archive).count == 1)
            #expect(try UsageArchive.legacyContent(
                at: archive, source: source, stamp: UsageCache.checkedStamp(for: source)) == content)
        }
    }

    private func event(_ field: String, value: String) -> TokenEvent {
        var event = TokenEvent(
            date: Date(timeIntervalSince1970: 1_700_000_000), tool: .hermes,
            model: "modelo", input: 7, output: 3, total: 10, sourceEventID: "resposta")
        event.metadata = UsageMetadata()
        event.metadata?.sourcePath = "/fixture/shared.jsonl"
        switch field {
        case "session": event.metadata?.sessionID = value
        case "thread": event.metadata?.threadID = value
        case "turn": event.metadata?.turnID = value
        case "request": event.metadata?.requestID = value
        case "reasoning": event.metadata?.reasoningTokens = Int(value)
        case "cacheRead": event.metadata?.cacheReadTokens = Int(value)
        case "cacheWrite": event.metadata?.cacheWriteTokens = Int(value)
        case "provider": event.provider = value
        case "qualified": event.qualifiedModel = value
        default: event.modelFallback = value == "1"
        }
        return event
    }

    @Test(arguments: ["session", "thread", "turn", "request", "reasoning", "cacheRead", "cacheWrite",
                      "provider", "qualified", "fallback"], [false, true])
    func duplicataComContextoConflitanteReverteLote(_ field: String, gradual: Bool) throws {
        let fixture = ArchiveMigrationTests()
        try fixture.fixture { _, archive, _ in
            let original = fixture.event("anterior")
            let baseline = fixture.snapshot([original], saved: 10)
            try UsageArchive.save(baseline, at: archive)
            let first = event(field, value: "1")
            let conflicting = event(field, value: "2")
            var missing = first
            missing.metadata = nil
            missing.provider = nil
            missing.qualifiedModel = nil
            missing.modelFallback = nil
            #expect(throws: UsageArchive.Failure.self) {
                try UsageArchive.save(
                    fixture.snapshot(gradual ? [missing, first, conflicting] : [first, conflicting], saved: 20),
                    at: archive)
            }
            #expect(try UsageArchive.events(at: archive) == [original])
            let loaded = try #require(try UsageArchive.load(at: archive))
            #expect(loaded.events == baseline.events && loaded.savedAt == baseline.savedAt)
        }
    }

    @Test(arguments: ["session", "thread", "turn", "request", "reasoning", "cacheRead", "cacheWrite",
                      "provider", "qualified", "fallback"], [false, true])
    func legadoConflitanteNaoEApagadoPorIdentidadeNova(_ field: String, same: Bool) throws {
        let fixture = ArchiveMigrationTests()
        try fixture.fixture { root, archive, backup in
            var old = event(field, value: "1")
            old.sourceEventID = nil
            let source = root.appendingPathComponent("legado.plist")
            try UsageCache.save(fixture.snapshot([old], saved: 10), destinations: [source])
            _ = try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [source])
            let current = event(field, value: same ? "1" : "2")
            try UsageArchive.save(fixture.snapshot([current], saved: 20), at: archive)
            let history = try UsageArchive.events(at: archive)
            #expect(history.count == (same ? 1 : 2))
            #expect(history.reduce(0) { $0 + $1.total } == (same ? 10 : 20))
            #expect(history.contains(current))
            if !same { #expect(history.contains(old)) }
        }
    }

    @Test func backupERecuperacaoRejeitamOverflowGlobalSemSubstituirCopiaValida() throws {
        let fixture = ArchiveMigrationTests()
        try fixture.fixture { root, archive, backup in
            let baseline = fixture.snapshot([fixture.event("anterior")], saved: 10)
            try UsageArchive.save(baseline, at: archive)
            try UsageArchive.backup(from: archive, to: backup)
            try fixture.sql(archive, """
                UPDATE usage_events SET input_tokens=0,cache_tokens=0,
                  output_tokens=9223372036854775807,total_tokens=9223372036854775807;
                INSERT INTO usage_events(event_key,fingerprint,event_date,reference_date,tool,model,
                  input_tokens,output_tokens,cache_tokens,total_tokens,active_generation,active_order)
                SELECT 'extra','extra',event_date,reference_date,tool,model,input_tokens,output_tokens,
                  cache_tokens,total_tokens,'historical-overflow',1 FROM usage_events LIMIT 1;
                """)
            let current = try #require(try UsageArchive.load(at: archive))
            #expect(current.activeEventCount == 1 && current.events.count == 1)
            #expect(throws: UsageArchive.Failure.self) { try UsageArchive.validate(at: archive) }
            #expect(throws: UsageArchive.Failure.self) { try UsageArchive.backup(from: archive, to: backup) }
            let loaded = try #require(try UsageArchive.load(at: backup))
            #expect(loaded.events == baseline.events && loaded.savedAt == baseline.savedAt)
            let destination = root.appendingPathComponent("recuperado.sqlite3")
            #expect(throws: UsageArchive.Failure.self) {
                try UsageArchive.recover(from: archive, to: destination)
            }
            #expect(!FileManager.default.fileExists(atPath: destination.path))
        }
    }

    @Test(arguments: ["session", "thread", "turn", "request", "reasoning", "cacheRead", "cacheWrite",
                      "provider", "qualified", "fallback"], [false, true])
    func aberturaReparaSomenteCoberturaComContradicaoComprovada(_ field: String, same: Bool) throws {
        let fixture = ArchiveMigrationTests()
        try fixture.fixture { root, archive, backup in
            var old = event(field, value: "1")
            old.sourceEventID = nil
            let source = root.appendingPathComponent("legado.plist")
            try UsageCache.save(fixture.snapshot([old], saved: 10), destinations: [source])
            let stamp = try UsageCache.checkedStamp(for: source)
            let content = try Data(contentsOf: source)
            _ = try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [source])
            let current = event(field, value: same ? "1" : "2")
            try UsageArchive.save(fixture.snapshot([current], saved: 20), at: archive)
            // Representacao criada pelo writer anterior, sem depender do arquivo original.
            try fixture.sql(archive, """
                UPDATE usage_events SET superseded_by='legacy-covered-event:hermes:id:resposta'
                WHERE source_event_id IS NULL;
                """)
            try UsageArchive.backup(from: archive, to: backup)
            try FileManager.default.removeItem(at: source)
            #expect(try UsageArchive.events(at: archive).count == 1)
            for _ in 0..<2 {
                _ = try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [])
                let history = try UsageArchive.events(at: archive)
                #expect(history.count == (same ? 1 : 2))
                #expect(history.reduce(0) { $0 + $1.total } == (same ? 10 : 20))
                if !same { #expect(history.contains(old)) }
                #expect(try UsageArchive.events(at: backup) == history)
                #expect(try UsageArchive.legacyContent(at: archive, source: source, stamp: stamp) == content)
                #expect(try UsageCache.importLegacyCaches(at: archive, sources: []) == false)
            }
        }
    }
}
