import Foundation
import Testing
@testable import TokenGraphCore

struct ArchiveDescriptorConsistencyTests {
    @Test func descritorAnteriorSemManifestoContinuaCompativel() throws {
        let fixture = ArchiveMigrationTests()
        try fixture.fixture { _, archive, backup in
            let baseline = fixture.snapshot([fixture.event("original")], saved: 10)
            try UsageArchive.save(baseline, at: archive)
            try fixture.sql(archive, """
                UPDATE import_state SET snapshot=CAST(
                  json_remove(CAST(snapshot AS TEXT),'$.activeEventCount') AS BLOB);
                """)
            let loaded = try #require(try UsageArchive.load(at: archive))
            #expect(loaded.activeEventCount == nil && loaded.events == baseline.events)
            try UsageArchive.validate(at: archive)
            try UsageArchive.backup(from: archive, to: backup)
            try UsageArchive.save(baseline, at: archive)
            #expect(try UsageArchive.load(at: archive)?.activeEventCount == 1)
        }
    }

    @Test func manifestoNegativoNaoETratadoComoCacheAntigo() throws {
        let fixture = ArchiveMigrationTests()
        try fixture.fixture { _, archive, _ in
            try UsageArchive.save(fixture.snapshot([], saved: 10), at: archive)
            try fixture.sql(archive, """
                UPDATE import_state SET snapshot=CAST(
                  json_set(CAST(snapshot AS TEXT),'$.activeEventCount',-1) AS BLOB);
                """)
            #expect(throws: UsageArchive.Failure.self) { try UsageArchive.load(at: archive) }
            #expect(throws: UsageArchive.Failure.self) { try UsageArchive.validate(at: archive) }
        }
    }

    @Test(arguments: ["UPDATE import_state SET generation='missing-generation'", "DELETE FROM usage_events"])
    func descritorNaoPodeApontarParaLinhasAusentes(_ mutation: String) throws {
        let fixture = ArchiveMigrationTests()
        try fixture.fixture { _, archive, backup in
            let baseline = fixture.snapshot([fixture.event("original")], saved: 10)
            try UsageArchive.save(baseline, at: archive)
            try UsageArchive.backup(from: archive, to: backup)
            try fixture.sql(archive, mutation)
            #expect(throws: UsageArchive.Failure.self) { try UsageArchive.load(at: archive) }
            #expect(throws: UsageArchive.Failure.self) { try UsageArchive.validate(at: archive) }
            #expect(throws: UsageArchive.Failure.self) { try UsageArchive.backup(from: archive, to: backup) }
            let recovered = try #require(try UsageCache.loadChecked(
                archiveURL: archive, backupURL: backup, sources: []))
            #expect(recovered.events == baseline.events)
            #expect(recovered.savedAt == baseline.savedAt)
            try UsageArchive.validate(at: archive)
        }
    }

    @Test func vazioLegitimoEDuplicatasConservamContagemExata() throws {
        let fixture = ArchiveMigrationTests()
        try fixture.fixture { _, archive, backup in
            let first = fixture.event("first")
            let second = fixture.event("second")
            try UsageArchive.save(fixture.snapshot([first, first, second], saved: 10), at: archive)
            #expect(try UsageArchive.load(at: archive)?.events.count == 2)
            try UsageArchive.validate(at: archive)
            try UsageArchive.save(fixture.snapshot([], saved: 20), at: archive)
            #expect(try UsageArchive.load(at: archive)?.events.isEmpty == true)
            #expect(try UsageArchive.events(at: archive).count == 2)
            try UsageArchive.validate(at: archive)
            try UsageArchive.backup(from: archive, to: backup)
            #expect(try UsageArchive.load(at: backup)?.events.isEmpty == true)
        }
    }
}
