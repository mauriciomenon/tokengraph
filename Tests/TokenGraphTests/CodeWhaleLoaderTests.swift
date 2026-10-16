import Foundation
import Testing
@testable import TokenGraphCore

struct CodeWhaleLoaderTests {
    private func withRoot(_ body: (URL) throws -> Void) throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("tokengraph-codewhale-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer {
            do { try FileManager.default.removeItem(at: root) } catch { Issue.record(error) }
        }
        try body(root)
    }

    private func writeSession(
        _ meta: [String: Any], to file: URL, extras: [String: Any] = [:]
    ) throws {
        var object: [String: Any] = [
            "schema_version": 1,
            "metadata": meta,
            "messages": [] as [Any],
            "journal": [] as [Any],
            "system_prompt": ""
        ]
        for (key, value) in extras { object[key] = value }
        try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
            .write(to: file)
    }

    @Test func sessaoComTokensViraUmEvento() throws {
        try withRoot { root in
            let id = "958750bf-64fe-46ae-9b16-2a63262c2e14"
            try writeSession([
                "id": id,
                "title": "Responda apenas com a palavra: ok",
                "created_at": "2026-10-16T14:46:06.356444Z",
                "updated_at": "2026-10-16T14:46:52.780538Z",
                "message_count": 2,
                "total_tokens": 22_736,
                "model": "deepseek-v4-flash",
                "model_provider": "deepseek",
                "cost": ["session_cost_usd": 0.004402992]
            ], to: root.appendingPathComponent("\(id).json"))

            let events = try CodeWhaleLoader.load(roots: [root]).events
            #expect(events.count == 1)
            let event = try #require(events.first)
            #expect(event.total == 22_736)
            #expect(event.input == 0)
            #expect(event.output == 0)
            #expect(event.cache == 0)
            #expect(event.model == "deepseek-v4-flash")
            #expect(event.provider == "deepseek")
            #expect(event.tool == .codewhale)
            #expect(event.sourceEventID == id)
            #expect(event.metadata?.sessionID == id)
            #expect(
                event.metadata?.sourcePath
                    == root.appendingPathComponent("\(id).json").resolvingSymlinksInPath().path
                    || event.metadata?.sourcePath?.hasSuffix("/\(id).json") == true)
            #expect(event.metadata?.currency == "USD")
            #expect(event.metadata?.cost != nil)
            #expect(event.date == JSONValue.date("2026-10-16T14:46:52.780538Z"))
        }
    }

    @Test func sessaoZeradaEIgnorada() throws {
        try withRoot { root in
            try writeSession([
                "id": "zero",
                "created_at": "2026-10-01T19:43:22.272621Z",
                "updated_at": "2026-10-01T19:43:22.272621Z",
                "message_count": 0,
                "total_tokens": 0,
                "model": "deepseek-v4-flash",
                "model_provider": "deepseek"
            ], to: root.appendingPathComponent("zero.json"))
            #expect(try CodeWhaleLoader.load(roots: [root]).events.isEmpty)
        }
    }

    @Test func arquivoInvalidoNaoDerrubaOsDemais() throws {
        try withRoot { root in
            try Data("{nao-json".utf8).write(to: root.appendingPathComponent("quebrado.json"))
            try writeSession([
                "id": "ok",
                "created_at": "2026-10-16T12:00:00Z",
                "updated_at": "2026-10-16T12:00:00Z",
                "message_count": 1,
                "total_tokens": 100,
                "model": "deepseek-v4-flash",
                "model_provider": "deepseek"
            ], to: root.appendingPathComponent("ok.json"))
            // Subpasta e boot owners nao entram.
            let sub = root.appendingPathComponent("uuid-dir/devices")
            try FileManager.default.createDirectory(at: sub, withIntermediateDirectories: true)
            try writeSession([
                "id": "dentro",
                "updated_at": "2026-10-16T12:00:00Z",
                "total_tokens": 999,
                "model": "x"
            ], to: sub.appendingPathComponent("dentro.json"))
            try Data("{}".utf8).write(to: root.appendingPathComponent("session_boot_owners.json"))

            let events = try CodeWhaleLoader.load(roots: [root]).events
            #expect(events.count == 1)
            #expect(events.first?.sourceEventID == "ok")
            #expect(events.first?.total == 100)
        }
    }

    @Test func acceptsSoJsonNaRaiz() {
        let root = URL(fileURLWithPath: "/tmp/codewhale-sessions")
        #expect(UsageSources.accepts(
            root.appendingPathComponent("abc.json"), tool: .codewhale, in: root))
        #expect(!UsageSources.accepts(
            root.appendingPathComponent("session_boot_owners.json"), tool: .codewhale, in: root))
        #expect(!UsageSources.accepts(
            root.appendingPathComponent("abc/devices/x.json"), tool: .codewhale, in: root))
    }
}
