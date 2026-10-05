import Foundation
import Testing
@testable import TokenGraphCore

extension SourceSelectionTests {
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
            SourceCase(tool: .agy, directory: "agy", path: "conversa/.system_generated/logs/transcript.jsonl",
                expected: false)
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
