import Foundation
import Testing
@testable import TokenGraphCore

extension LegacyCacheFailureTests {
    @Test func cacheV13PreservaChamadasDistintasAposRevisaoDoLeitor() throws {
        try fixture { root, archive, backup in
            try UsageArchive.save(snapshot("atual", date: 20), at: archive)
            var legacy = snapshot(nil, date: 10)
            legacy.version = 13
            let source = root.appendingPathComponent("legado-v13.json")
            try JSONEncoder().encode(legacy).write(to: source)
            _ = try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [source])
            let visible = try UsageArchive.events(at: archive)
            #expect(visible.count == 2)
            #expect(visible.reduce(0) { $0 + $1.total } == 20)
            #expect(try UsageArchive.legacyWarnings(at: archive).isEmpty)
            _ = try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [source])
            #expect(try UsageArchive.events(at: archive) == visible)
        }
    }
}
