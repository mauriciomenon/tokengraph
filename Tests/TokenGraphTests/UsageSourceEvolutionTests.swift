import Foundation
import Testing
@testable import TokenGraphCore

struct UsageSourceEvolutionTests {
    @Test func catalogoIncluiFontesNovasSemLogsOuCredenciais() {
        let root = URL(fileURLWithPath: "/fixture/.copilot")
        for path in ["data.db", "session-store.db", "session-state/s/events.jsonl"] {
            #expect(UsageSources.accepts(root.appendingPathComponent(path), tool: .copilot, in: root))
        }
        for path in ["logs/events.jsonl", "config.json", "backup/session-store.db", "session-store.db-wal"] {
            #expect(!UsageSources.accepts(root.appendingPathComponent(path), tool: .copilot, in: root))
        }
        let database = root.appendingPathComponent("session-store.db")
        #expect(UsageSources.accepts(database, tool: .copilot, in: database))
        let state = root.appendingPathComponent("session-state")
        #expect(UsageSources.accepts(state.appendingPathComponent("s/events.jsonl"), tool: .copilot, in: state))
        let dsh = URL(fileURLWithPath: "/fixture/.dsh/sessions")
        #expect(UsageSources.accepts(dsh.appendingPathComponent("p/s/session.v3.jsonl.zstd"), tool: .dsh, in: dsh))
        #expect(!UsageSources.accepts(dsh.appendingPathComponent("config.zstd"), tool: .dsh, in: dsh))
    }

    @Test func stampsCobremBancoNovoWalTranscriptEComprimido() throws {
        let manager = FileManager.default
        let root = manager.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent(UUID().uuidString)
        try manager.createDirectory(at: root, withIntermediateDirectories: true)
        defer {
            do { try manager.removeItem(at: root) } catch { Issue.record(error) }
        }
        let copilot = root.appendingPathComponent(".copilot")
        let dsh = root.appendingPathComponent(".dsh/sessions")
        let paths = [copilot.appendingPathComponent("session-store.db"),
                     copilot.appendingPathComponent("session-state/s/events.jsonl"),
                     dsh.appendingPathComponent("p/s/session.v3.jsonl.zstd")]
        for file in paths {
            try manager.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data("fixture".utf8).write(to: file)
        }
        let wal = URL(fileURLWithPath: paths[0].path + "-wal")
        try Data("wal".utf8).write(to: wal)
        let sources: (ToolID) -> [URL] = { tool in
            switch tool {
            case .copilot: [copilot]
            case .dsh: [dsh]
            default: []
            }
        }
        let before = try UsageCache.currentStamps(roots: sources)
        let names = before.keys.map { URL(fileURLWithPath: $0).lastPathComponent }
        #expect(Set(names) == Set(paths.map(\.lastPathComponent)))
        #expect(before.count == paths.count)
        let databasePath = try #require(before.keys.first { $0.hasSuffix("/.copilot/session-store.db") })
        let compressedPath = try #require(before.keys.first { $0.hasSuffix("/session.v3.jsonl.zstd") })
        #expect(before[databasePath]?.walSize == 3)
        try Data("wal alterado".utf8).write(to: wal)
        try Data("comprimido alterado".utf8).write(to: paths[2])
        let after = try UsageCache.currentStamps(roots: sources)
        #expect(before[databasePath] != after[databasePath])
        #expect(before[compressedPath] != after[compressedPath])
    }

    @Test func refreshPersisteIdentidadeEMarcacaoCodexModerno() throws {
        let file = ToolID.codex.sessionRoots[0].appendingPathComponent("fixture.jsonl").path
        let event = TokenEvent(date: Date(timeIntervalSince1970: 1_790_000_000), tool: .codex,
                               input: 10, output: 2, total: 12, sourceEventID: "codex-response:fixture")
        var storage = UsageRefreshIO()
        storage.save = { _ in }
        storage.load = { tool, _, _, _, _ in
            UsageLoadResult(
                events: tool == .codex ? [event] : [],
                status: ToolStatus(tool: tool, available: tool == .codex, eventCount: tool == .codex ? 1 : 0),
                fileRanges: tool == .codex ? [file: 0..<1] : [:],
                codexModernFiles: tool == .codex ? [file] : [])
        }
        let result = UsageRefresh.run(previous: nil, stamps: [:], force: true, refreshRemote: false, io: storage)
        #expect(result.snapshot.hasValidFileRanges)
        #expect(result.snapshot.codexModernFiles == [file])
        let data = try PropertyListEncoder().encode(result.snapshot)
        let decoded = try PropertyListDecoder().decode(UsageSnapshot.self, from: data)
        #expect(decoded.codexModernFiles == [file])
        #expect(decoded.events.first?.sourceEventID == event.sourceEventID)
        let cached = UsageRefresh.run(previous: decoded, stamps: [:], force: false, refreshRemote: false, io: storage)
        #expect(cached.fromCache)
        #expect(cached.snapshot.codexModernFiles == [file])
    }
}
