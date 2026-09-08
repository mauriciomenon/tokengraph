import Foundation
import Testing
@testable import TokenGraphCore

struct SourceSelectionTests {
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
            SourceCase(tool: .agy, directory: "agy", path: "session.jsonl", expected: true),
            SourceCase(tool: .agy, directory: "agy", path: "settings.json", expected: false),
            SourceCase(tool: .agy, directory: "agy", path: "plugins/a/session.jsonl", expected: false)
        ]
        for testCase in cases {
            let source = root.appendingPathComponent(testCase.directory)
            #expect(
                UsageSources.accepts(source.appendingPathComponent(testCase.path), tool: testCase.tool, in: source)
                    == testCase.expected)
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
