import Foundation
import os
import Testing
@testable import TokenGraphCore

/// Linhas Codex gravadas antes da captura de metadados recebem os campos na
/// releitura, sem duplicar consumo.
struct CodexEnrichmentTests {
    private let date = Date(timeIntervalSince1970: 1_790_000_000)

    private func withArchive(_ body: (URL) throws -> Void) throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try body(root.appendingPathComponent("usage.sqlite3"))
    }

    private func legacyRow(id: String?) -> TokenEvent {
        var event = TokenEvent(date: date, tool: .codex, model: "gpt-6-sol",
                               input: 100, output: 20, cache: 60, total: 120, sourceEventID: id)
        var metadata = UsageMetadata()
        metadata.sourcePath = "/tmp/rollout.jsonl"
        event.metadata = metadata
        return event
    }

    private func enriched(id: String) throws -> TokenEvent {
        var event = legacyRow(id: id)
        var metadata = try UsageMetadataCapture.capture(
            usage: ["input_tokens": 100, "cached_input_tokens": 60, "output_tokens": 20,
                    "reasoning_output_tokens": 7, "total_tokens": 120],
            record: ["turn_id": "t1", "effort": "high", "timestamp": date.ISO8601Format()],
            model: "gpt-6-sol", origin: "selected",
            dateField: "timestamp")
        metadata.sourcePath = "/tmp/rollout.jsonl"
        metadata.sessionID = "sessao"
        event.metadata = metadata
        return event
    }

    @Test(arguments: ["codex-response:resp_1", "codex-legacy:sessao:1790000000.0:0"])
    func releituraEnriqueceLinhaComIdSemDuplicar(id: String) throws {
        try withArchive { url in
            try UsageArchive.save(UsageSnapshot(savedAt: date, stamps: [:], events: [legacyRow(id: id)]), at: url)
            let novo = try enriched(id: id)
            try UsageArchive.save(UsageSnapshot(savedAt: date.addingTimeInterval(1), stamps: [:], events: [novo]),
                                  at: url)
            let rows = try UsageArchive.events(at: url)
            #expect(rows.count == 1)
            #expect(rows.first?.total == 120)
            #expect(rows.first?.metadata?.reasoningTokens == 7)
            #expect(rows.first?.metadata?.sessionID == "sessao")
            #expect(rows.first?.metadata?.sourceUsageJSON?.contains("reasoning_output_tokens") == true)
        }
    }

    @Test func leitorNovoForcaReleituraSomenteDoCodex() throws {
        let now = Date(timeIntervalSince1970: 1_791_216_000)
        var fresh = UsageSnapshot(savedAt: now, stamps: [:], events: [])
        fresh.cursorSavedAt = now
        fresh.fileRanges = [:]
        fresh.statuses = ToolID.allCases.map { ToolStatus(tool: $0, available: true, eventCount: 0) }
        var object = try #require(JSONValue.object(JSONValue.parse(try JSONEncoder().encode(fresh))))
        object.removeValue(forKey: "codexReaderVersion")
        let old = try JSONDecoder().decode(UsageSnapshot.self, from: JSONSerialization.data(withJSONObject: object))
        #expect(!UsageCache.canReuse(old, stamps: [:], now: now))
        #expect(!UsageCache.canReuseTool(.codex, snapshot: old, stamps: [:], now: now))
        #expect(UsageCache.canReuse(fresh, stamps: [:], now: now))

        let calls = OSAllocatedUnfairLock(initialState: [String]())
        let storage = UsageRefreshIO(loadCache: { nil }, save: { _ in }, size: { 0 },
            load: { tool, _, _, force, _ in
                calls.withLock { $0.append("\(tool.rawValue):\(force)") }
                return UsageLoadResult(events: [], status: ToolStatus(tool: tool, available: true, eventCount: 0),
                                       fileRanges: [:])
            })
        let refreshed = UsageRefresh.run(previous: old, stamps: [:], force: false,
                                         refreshRemote: false, now: now, io: storage)
        #expect(calls.withLock { $0 } == ["codex:true"])
        #expect(refreshed.snapshot.codexReaderVersion == CodexLoader.readerVersion)
    }

    @Test func releituraDeLinhaAnonimaNaoDuplicaConsumo() throws {
        try withArchive { url in
            try UsageArchive.save(UsageSnapshot(savedAt: date, stamps: [:], events: [legacyRow(id: nil)]), at: url)
            let novo = try enriched(id: "codex-legacy:sessao:1790000000.0:0")
            try UsageArchive.save(UsageSnapshot(savedAt: date.addingTimeInterval(1), stamps: [:], events: [novo]),
                                  at: url)
            let rows = try UsageArchive.events(at: url)
            #expect(rows.reduce(0) { $0 + $1.total } == 120)
            #expect(rows.count == 1)
            #expect(rows.first?.metadata?.reasoningTokens == 7)
        }
    }
}
