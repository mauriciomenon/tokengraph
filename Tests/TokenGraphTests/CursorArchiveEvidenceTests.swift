import Foundation
import Testing
@testable import TokenGraphCore

struct CursorArchiveEvidenceTests {
    @Test func exportAtualNaoSomaRepresentacaoAntigaSemIdentidade() throws {
        try fixture { archive in
            let original = try exported([100, 200])
            try save(original, at: archive, time: 1)
            let updated = try exported([150, 200])
            try save(updated, at: archive, time: 2)
            #expect(try total(archive) == 350)
            #expect(try physicalCount(archive) == 3)
            let warnings = try UsageArchive.legacyWarnings(at: archive)
            #expect(warnings.contains { $0.contains("Cursor:") && $0.contains("Nao sao duplicatas confirmadas") })
            #expect(try SQLite.query(archive, sql: "PRAGMA integrity_check").first?["integrity_check"] == "ok")
        }
    }

    @Test func duasChamadasLegitimasNoMesmoHorarioPermanecemNaSoma() throws {
        try fixture { archive in
            let events = try exported([100, 200])
            for time in 1...3 { try save(events, at: archive, time: time) }
            #expect(try total(archive) == 300)
            #expect(try physicalCount(archive) == 2)
            #expect(try UsageArchive.legacyWarnings(at: archive).isEmpty)
        }
    }

    @Test func outroPeriodoEMetadataSemProvaContinuamPreservados() throws {
        try fixture { archive in
            let otherPeriod = try #require(exported([50], timestamp: "2026-10-05T14:59:00.123Z").first)
            var unproven = try #require(exported([75]).first)
            unproven.metadata = nil
            var anotherSource = try #require(exported([25]).first)
            anotherSource.metadata?.sourcePath = "/tmp/arquivo-customizado.csv"
            try save(try exported([100]) + [otherPeriod, unproven, anotherSource], at: archive, time: 1)
            try save(try exported([150]), at: archive, time: 2)
            #expect(try total(archive) == 300)
            #expect(try physicalCount(archive) == 5)
        }
    }

    @Test func falhaDeAtualizacaoNaoAposentaHistoricoCursor() throws {
        try fixture { archive in
            try save(try exported([100, 200]), at: archive, time: 1)
            try save([], at: archive, time: 2)
            #expect(try total(archive) == 300)
            #expect(try physicalCount(archive) == 2)
            #expect(try UsageArchive.legacyWarnings(at: archive).isEmpty)
        }
    }

    @Test func reapresentacaoDoCSVReativaMesmaLinhaPreservada() throws {
        try fixture { archive in
            let original = try exported([100, 200])
            try save(original, at: archive, time: 1)
            try save(try exported([150, 200]), at: archive, time: 2)
            try save(original, at: archive, time: 3)
            #expect(try total(archive) == 300)
            #expect(try physicalCount(archive) == 3)
            #expect(try UsageArchive.events(at: archive).map(\.total).sorted() == [100, 200])
        }
    }

    @Test func exportCapturaCamposTecnicosDaFonteSemIdentidadeInventada() throws {
        let event = try #require(exported([100]).first)
        #expect(event.sourceEventID == nil)
        #expect(event.metadata?.sourcePath == CursorLoader.exportSourcePath)
        #expect(event.metadata?.eventDateField == "Date")
        let raw = try #require(event.metadata?.sourceUsageJSON)
        let object = try #require(JSONSerialization.jsonObject(with: Data(raw.utf8)) as? [String: Any])
        #expect(object["Date"] as? String == Self.timestamp)
        #expect(object["Kind"] as? String == "Included")
        #expect(object["Cloud Agent ID"] as? String == "cloud")
        #expect(object["Automation ID"] as? String == "automation")
        #expect(object["Max Mode"] as? String == "false")
    }

    private static let timestamp = "2026-10-05T15:00:00.123Z"

    private func exported(_ totals: [Int], timestamp: String = Self.timestamp) throws -> [TokenEvent] {
        let header = "Date,Cloud Agent ID,Automation ID,Kind,Model,Max Mode,"
            + "Input (w/ Cache Write),Input (w/o Cache Write),Cache Read,Output Tokens,Total Tokens,Cost\n"
        let rows = totals.map {
            "\(timestamp),cloud,automation,Included,modelo,false,0,\($0),0,0,\($0),0.01"
        }.joined(separator: "\n")
        return try CursorLoader.parseCSV(header + rows).events
    }

    private func save(_ events: [TokenEvent], at archive: URL, time: Int) throws {
        try UsageArchive.save(
            UsageSnapshot(savedAt: Date(timeIntervalSince1970: Double(time)), stamps: [:], events: events), at: archive)
    }

    private func total(_ archive: URL) throws -> Int {
        try UsageArchive.events(at: archive).reduce(0) { $0 + $1.total }
    }

    private func physicalCount(_ archive: URL) throws -> Int {
        let rows = try SQLite.query(archive, sql: "SELECT count(*) AS total FROM usage_events")
        let value = try #require(rows.first?["total"])
        return try #require(Int(value))
    }

    private func fixture(_ body: (URL) throws -> Void) throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("tg-cursor-evidence-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer {
            do { try FileManager.default.removeItem(at: directory) } catch { Issue.record(error) }
        }
        try body(directory.appendingPathComponent("usage.sqlite3"))
    }
}
