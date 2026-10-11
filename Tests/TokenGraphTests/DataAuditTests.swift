import Foundation
import SQLite3
import Testing
@testable import TokenGraphCore

/// Trilha de auditoria e copia semanal do backup: o banco e a unica copia do historico, entao
/// queda ou salto de total por ferramenta e copia contaminada nao podem passar despercebidos.
struct DataAuditTests {
    private let fixture = ArchiveMigrationTests()

    private func total(_ events: Int, _ tokens: Int) -> UsageArchive.AuditTotal { .init(events: events, tokens: tokens) }

    @Test func variacaoNormalNaoEAnotada() {
        #expect(UsageArchive.auditAnomaly(tool: "codex", previous: total(100, 1_000_000), current: total(120, 1_200_000)) == nil)
        #expect(UsageArchive.auditAnomaly(tool: "codex", previous: total(100, 1_000_000), current: total(100, 996_000)) == nil)
    }

    @Test func quedaESaltoSaoAnotados() {
        let drop = UsageArchive.auditAnomaly(tool: "codex", previous: total(100, 1_000_000), current: total(99, 1_000_000))
        #expect(drop?.contains("caiu") == true)
        let tokens = UsageArchive.auditAnomaly(tool: "codex", previous: total(100, 10_000_000), current: total(100, 9_000_000))
        #expect(tokens?.contains("caiu") == true)
        let jump = UsageArchive.auditAnomaly(tool: "codex", previous: total(100, 10_000_000), current: total(300, 40_000_000))
        #expect(jump?.contains("subiu") == true)
        // Ferramenta pequena ou nova nao dispara salto.
        #expect(UsageArchive.auditAnomaly(tool: "grok", previous: total(1, 1_000), current: total(10, 100_000)) == nil)
    }

    @Test func gravacaoRegistraTotaisEAlertaQuandoLinhaSomeDaContagem() throws {
        try fixture.fixture { _, archive, _ in
            let events = (1...3).map {
                TokenEvent(date: Date(timeIntervalSince1970: 1_700_000_000 + Double($0)), tool: .codex, model: "m",
                           input: $0 * 1_000_000, output: 0, total: $0 * 1_000_000, sourceEventID: "e\($0)")
            }
            try UsageArchive.save(fixture.snapshot(events, saved: 10), at: archive)
            try fixture.sql(archive, "UPDATE usage_events SET superseded_by='teste' WHERE source_event_id='e3'")
            try UsageArchive.save(fixture.snapshot(events, saved: 20), at: archive)
            let alerts = try UsageArchive.withDatabase(archive, writing: false) { database, _ in
                try UsageArchive.recentAuditAlerts(database)
            }
            #expect(alerts.count == 1)
            #expect(alerts.first?.contains("codex") == true)
            let warnings = try UsageArchive.legacyWarnings(at: archive)
            #expect(warnings == alerts)
        }
    }

    @Test func copiaSemanalCriaUmaVezPorSemanaSemSobrescrever() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("tg-semanal-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let backup = root.appendingPathComponent("usage-backup.sqlite3")
        try Data("primeiro".utf8).write(to: backup)
        let day = Date(timeIntervalSince1970: 1_791_000_000)
        UsageArchive.keepWeeklyCopy(of: backup, now: day)
        try Data("segundo".utf8).write(to: backup)
        UsageArchive.keepWeeklyCopy(of: backup, now: day.addingTimeInterval(86_400))  // mesma semana
        let copies = try FileManager.default.contentsOfDirectory(atPath: root.path).filter { $0.contains("-semana-") }
        #expect(copies.count == 1)
        let kept = try Data(contentsOf: root.appendingPathComponent(try #require(copies.first)))
        #expect(kept == Data("primeiro".utf8))
        UsageArchive.keepWeeklyCopy(of: backup, now: day.addingTimeInterval(8 * 86_400))  // semana seguinte
        #expect(try FileManager.default.contentsOfDirectory(atPath: root.path).filter { $0.contains("-semana-") }.count == 2)
    }
}
