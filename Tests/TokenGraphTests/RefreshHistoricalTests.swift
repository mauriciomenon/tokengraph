import Foundation
import Testing
@testable import TokenGraphCore

struct RefreshHistoricalTests {
    @Test func tagHistoricaNaoOcultaResidualReconciliadoDoLoteAtual() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("tg-residual-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer {
            do { try FileManager.default.removeItem(at: directory) }
            catch { Issue.record(error) }
        }
        let url = directory.appendingPathComponent("usage.sqlite3")
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        var aggregate = TokenEvent(
            date: date, tool: .dsh, model: "modelo", input: 20, output: 0,
            cache: 0, total: 20, sourceEventID: "aggregate"
        )
        var detail = TokenEvent(
            date: date, tool: .dsh, model: "modelo", input: 20, output: 0,
            cache: 0, total: 20, sourceEventID: "detail"
        )
        detail.metadata = UsageMetadata()
        detail.metadata?.supersededSourceEventIDs = ["aggregate"]
        try UsageArchive.save(
            UsageSnapshot(savedAt: Date(timeIntervalSince1970: 10), stamps: [:], events: [aggregate]), at: url
        )
        try UsageArchive.save(
            UsageSnapshot(savedAt: Date(timeIntervalSince1970: 11), stamps: [:], events: [detail]), at: url
        )
        aggregate.input = 10
        aggregate.total = 10
        aggregate.metadata = UsageMetadata()
        aggregate.metadata?.reconciledResidual = true
        let reconciled = UsageSnapshot(
            savedAt: Date(timeIntervalSince1970: 12), stamps: [:], events: [detail, aggregate]
        )
        try UsageArchive.save(reconciled, at: url)
        #expect(try UsageArchive.events(at: url).reduce(0) { $0 + $1.total } == 30)
        try UsageArchive.save(reconciled, at: url)
        #expect(try UsageArchive.events(at: url).reduce(0) { $0 + $1.total } == 30)
        detail.input = 30
        detail.total = 30
        try UsageArchive.save(
            UsageSnapshot(savedAt: Date(timeIntervalSince1970: 13), stamps: [:], events: [detail]), at: url
        )
        #expect(try UsageArchive.events(at: url) == [detail])
    }
}
