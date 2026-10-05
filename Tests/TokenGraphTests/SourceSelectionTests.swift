import Foundation
import Testing
@testable import TokenGraphCore

struct SourceSelectionTests {
    /// Layout real do CLI do Antigravity (agy): o consumo esta no transcript de
    /// cada conversa (pasta OCULTA, fora da varredura); o que a varredura ve e o
    /// `conversation_summaries.db` no topo da pasta do CLI.
    static let agyIndice = "conversation_summaries.db"

    private func withSourceDirectory(_ body: (URL) throws -> Void) throws {
        let manager = FileManager.default
        let root = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try manager.createDirectory(at: root, withIntermediateDirectories: true)
        defer {
            do { try manager.removeItem(at: root) } catch { Issue.record(error) }
        }
        try body(root.resolvingSymlinksInPath())
    }

    @Test(arguments: [false, true])
    func removedEntriesDoNotAbortEnumeration(excludedDirectory: Bool) throws {
        let manager = FileManager.default
        try withSourceDirectory { root in
            let removed = root.appendingPathComponent(excludedDirectory ? "plugins" : "removed.jsonl")
            let healthy = root.appendingPathComponent("healthy.jsonl")
            if excludedDirectory {
                try manager.createDirectory(at: removed, withIntermediateDirectories: true)
            } else {
                try Data("{}".utf8).write(to: removed)
            }
            try Data("{}".utf8).write(to: healthy)
            var removedCount = 0
            let files = try FileWalker.filesChecked(
                in: root, extensions: ["jsonl"], excludingDirectories: ["plugins"], readResources: { url, keys in
                    if url.lastPathComponent == removed.lastPathComponent {
                        try manager.removeItem(at: url)
                        removedCount += 1
                    }
                    return try URL(fileURLWithPath: url.path).resourceValues(forKeys: keys)
                }
            )
            #expect(removedCount == 1)
            #expect(files.map { $0.resolvingSymlinksInPath().path } == [healthy.resolvingSymlinksInPath().path])
        }
    }

    @Test func directoryRemovedBeforeDescentDoesNotAbortEnumeration() throws {
        let manager = FileManager.default
        try withSourceDirectory { root in
            let removed = root.appendingPathComponent("removed.jsonl")
            try manager.createDirectory(at: removed, withIntermediateDirectories: true)
            let healthy = root.appendingPathComponent("healthy.jsonl")
            try Data("{}".utf8).write(to: healthy)
            try Data("{}".utf8).write(to: removed.appendingPathComponent("child.jsonl"))
            var removedCount = 0
            let files = try FileWalker.filesChecked(in: root, extensions: ["jsonl"], readResources: { url, keys in
                let values = try url.resourceValues(forKeys: keys)
                if url.lastPathComponent == removed.lastPathComponent {
                    try manager.removeItem(at: url)
                    removedCount += 1
                }
                return values
            })
            #expect(removedCount == 1)
            #expect(files.map { $0.resolvingSymlinksInPath().path } == [healthy.resolvingSymlinksInPath().path])
        }
    }

    @Test func enumerationPreservesRealMetadataErrors() throws {
        try withSourceDirectory { root in
            try Data("{}".utf8).write(to: root.appendingPathComponent("usage.jsonl"))
            #expect(throws: CocoaError(.fileReadNoPermission)) {
                try FileWalker.filesChecked(in: root, extensions: ["jsonl"], readResources: { _, _ in
                    throw CocoaError(.fileReadNoPermission)
                })
            }
        }
    }

    private func withBlockedDirectory(
        _ name: String, body: (URL, URL) throws -> Void
    ) throws {
        let manager = FileManager.default
        let root = manager.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent(UUID().uuidString)
        let source = root.appendingPathComponent("agy")
        let healthy = root.appendingPathComponent("omp")
        let blocked = source.appendingPathComponent(name)
        try manager.createDirectory(at: blocked, withIntermediateDirectories: true)
        defer {
            do {
                try manager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: blocked.path)
                try manager.removeItem(at: root)
            } catch { Issue.record(error, "Falha ao limpar fixture de permissoes") }
        }
        try manager.createDirectory(at: healthy, withIntermediateDirectories: true)
        let usage = Data("""
        {"timestamp":"2026-09-01T12:00:00Z","input_tokens":10,"output_tokens":2,"total_tokens":12}
        """.utf8)
        // Agy: o que entra na varredura e o INDICE de conversas no topo da pasta
        // do CLI (o transcript de cada conversa fica em pasta oculta e o loader
        // le direto pelo caminho). O `session.jsonl` fica ao lado para os testes
        // da varredura generica de jsonl.
        try usage.write(to: source.appendingPathComponent(Self.agyIndice))
        try usage.write(to: source.appendingPathComponent("session.jsonl"))
        for directory in [healthy, blocked] {
            try usage.write(to: directory.appendingPathComponent("session.jsonl"))
        }
        try manager.setAttributes([.posixPermissions: 0], ofItemAtPath: blocked.path)
        try body(source, healthy)
    }

    /// Passe tolerante: a ferramenta com pasta ilegivel entra em `failedTools`
    /// (a recarga preserva os eventos dela) e as outras continuam sendo lidas.
    @Test(.enabled(if: geteuid() != 0, "Requer usuario sem privilegios de root."))
    func passeDeStampsIsolaFalhaPorFerramenta() throws {
        try withBlockedDirectory("sessions") { source, healthy in
            let scan = UsageCache.scanStamps(roots: { tool in
                switch tool {
                case .agy: [source]
                case .omp: [healthy]
                default: []
                }
            })
            #expect(scan.failedTools.contains(.agy))
            #expect(!scan.failedTools.contains(.omp))
            let caminhos = scan.stamps.keys.map {
                URL(fileURLWithPath: $0).resolvingSymlinksInPath().path
            }
            let esperado = healthy.appendingPathComponent("session.jsonl")
                .resolvingSymlinksInPath().path
            #expect(caminhos.contains(esperado))
        }
    }

    @Test(.enabled(if: geteuid() != 0, "Requer usuario sem privilegios de root."),
          arguments: ["plugins", "node_modules"])
    func excludedUnreadableDirectoriesDoNotBlockHealthySources(directory: String) throws {
        try withBlockedDirectory(directory) { source, healthy in
            let blocked = source.appendingPathComponent(directory)
            #expect(throws: (any Error).self) {
                try FileManager.default.contentsOfDirectory(atPath: blocked.path)
            }
            let stamps = try UsageCache.currentStamps(roots: { tool in
                switch tool {
                case .agy: [source]
                case .omp: [healthy]
                default: []
                }
            })
            let actualPaths = stamps.keys.map { URL(fileURLWithPath: $0).resolvingSymlinksInPath().path }
            let expectedPaths = [
                source.appendingPathComponent(Self.agyIndice).resolvingSymlinksInPath().path,
                healthy.appendingPathComponent("session.jsonl").resolvingSymlinksInPath().path,
            ]
            #expect(Set(actualPaths) == Set(expectedPaths))
            // Leitura de evento pelo caminho JSONL generico: o agy tem loader
            // dedicado (indice SQLite + transcripts), coberto em
            // AntigravityCLITests; aqui o caminho generico e o do omp.
            for (tool, root) in [(ToolID.omp, healthy)] {
                let loaded = try ExtraJSONLLoader.loadWithCoverage(tool, roots: [root])
                #expect(loaded.events.count == 1)
                #expect(loaded.events.first?.tool == tool)
                #expect(loaded.events.first?.total == 12)
                #expect(loaded.undatedEventCount == 0)
            }
        }
    }

    @Test(.enabled(if: geteuid() != 0, "Requer usuario sem privilegios de root."))
    func unreadableUsageDirectoriesStillFail() throws {
        try withBlockedDirectory("sessions") { source, _ in
            #expect(throws: (any Error).self) {
                try UsageCache.currentStamps(roots: { $0 == .agy ? [source] : [] })
            }
            #expect(throws: (any Error).self) {
                try ExtraJSONLLoader.loadWithCoverage(.agy, roots: [source])
            }
        }
    }

    @Test(.enabled(if: geteuid() != 0, "Requer usuario sem privilegios de root."))
    func codexKeepsDirectoriesExcludedOnlyByGenericLoaders() throws {
        try withBlockedDirectory("plugins") { source, _ in
            #expect(throws: (any Error).self) {
                try UsageCache.currentStamps(roots: { $0 == .codex ? [source] : [] })
            }
            try FileManager.default.setAttributes(
                [.posixPermissions: 0o700], ofItemAtPath: source.appendingPathComponent("plugins").path
            )
            let files = try FileWalker.filesChecked(in: source, extensions: ["jsonl"])
            let stamps = try UsageCache.currentStamps(roots: { $0 == .codex ? [source] : [] })
            #expect(files.count == 2)
            #expect(Set(files.map(\.path)) == Set(stamps.keys))
        }
    }

    private struct SourceCase {
        let tool: ToolID
        let directory: String
        let path: String
        let expected: Bool
    }

    @Test func dedicatedSourcesMatchPathsAndExtensions() {
        let root = URL(fileURLWithPath: "/source-selection")
        let cases: [SourceCase] = [
            SourceCase(tool: .qwen, directory: "qwen", path: "usage/token-usage-a.jsonl", expected: true),
            SourceCase(tool: .qwen, directory: "qwen", path: "usage/other.jsonl", expected: false),
            SourceCase(tool: .qwen, directory: "qwen", path: "usage/token-usage-a.json", expected: false),
            SourceCase(tool: .qwen, directory: "qwen", path: "projects/p/chats/a.jsonl", expected: true),
            SourceCase(tool: .qwen, directory: "qwen", path: "other/chats/a.jsonl", expected: false),
            SourceCase(tool: .grok, directory: "grok/sessions", path: "s/updates.jsonl", expected: true),
            SourceCase(tool: .grok, directory: "grok/sessions", path: "s/history.jsonl", expected: false),
            SourceCase(tool: .grok, directory: "grok/memtrace", path: "s/updates.jsonl", expected: false),
            SourceCase(tool: .gemini, directory: "gemini/tmp", path: "p/chats/session-a.json", expected: true),
            SourceCase(tool: .gemini, directory: "gemini/tmp", path: "p/chats/other.json", expected: false),
            SourceCase(tool: .opencode, directory: "opencode", path: "opencode-main.db", expected: true),
            SourceCase(tool: .opencode, directory: "opencode", path: "nested/opencode-main.db", expected: false),
            SourceCase(tool: .opencode, directory: "opencode", path: "other.db", expected: false),
            SourceCase(tool: .opencode, directory: "opencode", path: "storage/message/p/a.json", expected: true),
            SourceCase(tool: .opencode, directory: "opencode", path: "storage/session/a.json", expected: false),
            SourceCase(tool: .piCLI, directory: "pi", path: "s/a.jsonl", expected: true),
            SourceCase(tool: .piCLI, directory: "pi", path: "s/a.json", expected: false),
            SourceCase(tool: .codex, directory: "archived_sessions", path: "s/a.jsonl", expected: true),
            SourceCase(tool: .zcode, directory: "agents", path: "a/metadata.jsonl", expected: true),
            SourceCase(tool: .zcode, directory: "agents", path: "a/db.sqlite", expected: false),
            SourceCase(tool: .agy, directory: "agy", path: Self.agyIndice, expected: true),
            SourceCase(tool: .agy, directory: "agy", path: "settings.json", expected: false),
            SourceCase(tool: .agy, directory: "agy", path: "conversa/.system_generated/logs/transcript.jsonl", expected: false)
        ]
        for testCase in cases {
            let source = root.appendingPathComponent(testCase.directory)
            #expect(
                UsageSources.accepts(source.appendingPathComponent(testCase.path), tool: testCase.tool, in: source)
                    == testCase.expected)
        }
    }

    @Test(arguments: [false, true])
    func geminiSelecionaSomenteSessoesDiretasEmChats(rootIsTmp: Bool) throws {
        try withSourceDirectory { root in
            let source = rootIsTmp ? root.appendingPathComponent("tmp") : root
            let prefix = rootIsTmp ? "p/chats/" : "tmp/p/chats/"
            let valid = source.appendingPathComponent(prefix + "session-valid.json")
            let rejected = ["session-dir/metadata.json", "session-dir/session-nested.json",
                            "other.json", "session-wrong.jsonl"]
            for path in rejected {
                let file = source.appendingPathComponent(prefix + path)
                try FileManager.default.createDirectory(at: file.deletingLastPathComponent(),
                                                        withIntermediateDirectories: true)
                try Data("[]".utf8).write(to: file)
                #expect(!UsageSources.accepts(file, tool: .gemini, in: source))
            }
            let object: [String: Any] = ["sessionId": "valid", "messages": [
                ["id": "one", "type": "gemini", "timestamp": "2026-09-01T12:00:00Z",
                 "tokens": ["input": 10, "output": 2, "total": 12]]
            ]]
            try JSONSerialization.data(withJSONObject: object).write(to: valid)
            #expect(UsageSources.accepts(valid, tool: .gemini, in: source))
            let stamps = try UsageCache.currentStamps(roots: { $0 == .gemini ? [source] : [] })
            let paths = Set(stamps.keys.map { URL(fileURLWithPath: $0).resolvingSymlinksInPath().path })
            #expect(paths == [valid.resolvingSymlinksInPath().path])
            let events = try GeminiLoader.load(root: source)
            #expect(events.map(\.total) == [12])
        }
    }

    @Test func directDatabasesAndOutsideRoots() {
        for (tool, path) in [
            (ToolID.zcode, "/source-selection/db.sqlite"), (.hermes, "/source-selection/state.db"),
            (.cursor, "/source-selection/state.vscdb")
        ] {
            let file = URL(fileURLWithPath: path)
            #expect(UsageSources.accepts(file, tool: tool, in: file))
            #expect(!UsageSources.accepts(URL(fileURLWithPath: path + "-wal"), tool: tool, in: file))
        }
        let root = URL(fileURLWithPath: "/source-selection/codex")
        #expect(
            !UsageSources.accepts(URL(fileURLWithPath: "/source-selection/codex-other/a.jsonl"), tool: .codex, in: root)
        )
        #expect(!UsageSources.accepts(root.appendingPathComponent("../other/a.jsonl"), tool: .codex, in: root))
    }
}
