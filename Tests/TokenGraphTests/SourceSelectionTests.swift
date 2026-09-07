import Foundation
import Testing
@testable import TokenGraphCore

struct SourceSelectionTests {
    @Test func dedicatedSourcesMatchPathsAndExtensions() {
        let root = URL(fileURLWithPath: "/source-selection")
        let cases: [(ToolID, String, String, Bool)] = [
            (.qwen, "qwen", "usage/token-usage-a.jsonl", true),
            (.qwen, "qwen", "usage/other.jsonl", false),
            (.qwen, "qwen", "usage/token-usage-a.json", false),
            (.qwen, "qwen", "projects/p/chats/a.jsonl", true),
            (.qwen, "qwen", "other/chats/a.jsonl", false),
            (.grok, "grok/sessions", "s/updates.jsonl", true),
            (.grok, "grok/sessions", "s/history.jsonl", false),
            (.grok, "grok/memtrace", "s/updates.jsonl", false),
            (.gemini, "gemini/tmp", "p/chats/session-a.json", true),
            (.gemini, "gemini/tmp", "p/chats/other.json", false),
            (.opencode, "opencode", "opencode-main.db", true),
            (.opencode, "opencode", "nested/opencode-main.db", false),
            (.opencode, "opencode", "other.db", false),
            (.opencode, "opencode", "storage/message/p/a.json", true),
            (.opencode, "opencode", "storage/session/a.json", false),
            (.pi, "pi", "s/a.jsonl", true),
            (.pi, "pi", "s/a.json", false),
            (.codex, "archived_sessions", "s/a.jsonl", true),
            (.zcode, "agents", "a/metadata.jsonl", true),
            (.zcode, "agents", "a/db.sqlite", false),
            (.agy, "agy", "session.jsonl", true),
            (.agy, "agy", "settings.json", false),
            (.agy, "agy", "plugins/a/session.jsonl", false),
        ]
        for (tool, directory, path, expected) in cases {
            let source = root.appendingPathComponent(directory)
            #expect(UsageSources.accepts(source.appendingPathComponent(path), tool: tool, in: source) == expected)
        }
    }

    @Test func directDatabasesAndOutsideRoots() {
        for (tool, path) in [(ToolID.zcode, "/source-selection/db.sqlite"), (.hermes, "/source-selection/state.db"), (.cursor, "/source-selection/state.vscdb")] {
            let file = URL(fileURLWithPath: path)
            #expect(UsageSources.accepts(file, tool: tool, in: file))
            #expect(!UsageSources.accepts(URL(fileURLWithPath: path + "-wal"), tool: tool, in: file))
        }
        let root = URL(fileURLWithPath: "/source-selection/codex")
        #expect(!UsageSources.accepts(URL(fileURLWithPath: "/source-selection/codex-other/a.jsonl"), tool: .codex, in: root))
        #expect(!UsageSources.accepts(root.appendingPathComponent("../other/a.jsonl"), tool: .codex, in: root))
    }
}
