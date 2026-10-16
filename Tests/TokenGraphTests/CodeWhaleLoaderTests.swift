import Foundation
import Testing
@testable import TokenGraphCore

struct CodeWhaleLoaderTests {
    private let sampleID = "958750bf-64fe-46ae-9b16-2a63262c2e14"
    private let otherID = "11111111-1111-1111-1111-111111111111"
    private let zeroID = "00000000-0000-0000-0000-000000000000"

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

    private func meta(
        id: String, total: Int, updated: String = "2026-10-16T14:46:52.780538Z",
        created: String = "2026-10-16T14:46:06.356444Z"
    ) -> [String: Any] {
        [
            "id": id,
            "title": "teste",
            "created_at": created,
            "updated_at": updated,
            "message_count": 2,
            "total_tokens": total,
            "model": "deepseek-v4-flash",
            "model_provider": "deepseek",
            "cost": ["session_cost_usd": 0.004402992]
        ]
    }

    @Test func sessaoComTokensViraUmEvento() throws {
        try withRoot { root in
            try writeSession(meta(id: sampleID, total: 22_736), to: root.appendingPathComponent("\(sampleID).json"))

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
            #expect(event.sourceEventID == sampleID)
            #expect(event.metadata?.sessionID == sampleID)
            #expect(
                event.metadata?.sourcePath
                    == root.appendingPathComponent("\(sampleID).json").resolvingSymlinksInPath().path
                    || event.metadata?.sourcePath?.hasSuffix("/\(sampleID).json") == true)
            #expect(event.metadata?.currency == "USD")
            #expect(event.metadata?.cost != nil)
            #expect(event.date == JSONValue.date("2026-10-16T14:46:52.780538Z"))
        }
    }

    @Test func sessaoZeradaEIgnorada() throws {
        try withRoot { root in
            try writeSession(
                meta(id: zeroID, total: 0, updated: "2026-10-01T19:43:22.272621Z",
                     created: "2026-10-01T19:43:22.272621Z"),
                to: root.appendingPathComponent("\(zeroID).json"))
            #expect(try CodeWhaleLoader.load(roots: [root]).events.isEmpty)
        }
    }

    @Test func naoUUIDEBootOwnersFicamDeFora() throws {
        try withRoot { root in
            try Data("{nao-json".utf8).write(to: root.appendingPathComponent("quebrado.json"))
            try writeSession(meta(id: otherID, total: 100), to: root.appendingPathComponent("\(otherID).json"))
            let sub = root.appendingPathComponent("uuid-dir/devices")
            try FileManager.default.createDirectory(at: sub, withIntermediateDirectories: true)
            try writeSession(
                meta(id: sampleID, total: 999), to: sub.appendingPathComponent("\(sampleID).json"))
            try Data("{}".utf8).write(to: root.appendingPathComponent("session_boot_owners.json"))

            let events = try CodeWhaleLoader.load(roots: [root]).events
            #expect(events.count == 1)
            #expect(events.first?.sourceEventID == otherID)
            #expect(events.first?.total == 100)
        }
    }

    @Test func sessaoIlegivelLancaFileErrorAposSegundaTentativa() throws {
        try withRoot { root in
            let file = root.appendingPathComponent("\(sampleID).json")
            try Data("{nao-json".utf8).write(to: file)
            #expect(throws: ExtraJSONLLoader.FileError.self) {
                _ = try CodeWhaleLoader.load(roots: [root])
            }
        }
    }

    @Test func acceptsSoUUIDJsonNaRaizOuRaizArquivo() {
        let root = URL(fileURLWithPath: "/tmp/codewhale-sessions")
        let session = root.appendingPathComponent("\(sampleID).json")
        #expect(UsageSources.accepts(session, tool: .codewhale, in: root))
        #expect(!UsageSources.accepts(
            root.appendingPathComponent("session_boot_owners.json"), tool: .codewhale, in: root))
        #expect(!UsageSources.accepts(
            root.appendingPathComponent("abc.json"), tool: .codewhale, in: root))
        #expect(!UsageSources.accepts(
            root.appendingPathComponent("abc/devices/\(sampleID).json"), tool: .codewhale, in: root))
        #expect(UsageSources.accepts(session, tool: .codewhale, in: session))
    }

    @Test func raizArquivoDeSessaoELida() throws {
        try withRoot { dir in
            let file = dir.appendingPathComponent("\(sampleID).json")
            try writeSession(meta(id: sampleID, total: 42), to: file)
            let events = try CodeWhaleLoader.load(roots: [file]).events
            #expect(events.count == 1)
            #expect(events.first?.total == 42)
            #expect(events.first?.sourceEventID == sampleID)
        }
    }

    @Test func totalAcimaDoLimiteEErroDoArquivo() throws {
        try withRoot { root in
            try writeSession(
                meta(id: sampleID, total: CodeWhaleLoader.maxTotalTokens + 1),
                to: root.appendingPathComponent("\(sampleID).json"))
            #expect(throws: ExtraJSONLLoader.FileError.self) {
                _ = try CodeWhaleLoader.load(roots: [root])
            }
        }
    }

    @Test func dataNoFuturoAlemDeUmDiaEErroDoArquivo() throws {
        try withRoot { root in
            let now = Date(timeIntervalSince1970: 1_700_000_000)
            let future = now.addingTimeInterval(CodeWhaleLoader.maxFutureSkew + 60)
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            try writeSession(
                meta(id: sampleID, total: 10, updated: formatter.string(from: future)),
                to: root.appendingPathComponent("\(sampleID).json"))
            #expect(throws: ExtraJSONLLoader.FileError.self) {
                _ = try CodeWhaleLoader.load(roots: [root], now: now)
            }
        }
    }

    @Test func historicoComTotalMaiorNaoEReduzidoPelaFonte() throws {
        try withRoot { root in
            try writeSession(meta(id: sampleID, total: 400), to: root.appendingPathComponent("\(sampleID).json"))
            var historical = TokenEvent(
                date: Date(timeIntervalSince1970: 1_700_000_000), tool: .codewhale, model: "old",
                input: 0, output: 0, cache: 0, total: 1000, sourceEventID: sampleID)
            historical.metadata = UsageMetadata()
            historical.metadata?.sessionID = sampleID
            let events = try CodeWhaleLoader.load(roots: [root], historicalEvents: [historical]).events
            #expect(events.count == 1)
            #expect(events.first?.total == 1000)
            #expect(events.first?.sourceEventID == sampleID)
        }
    }

    @Test func idsRepetidosEmRaizesFicamComMaiorTotal() throws {
        try withRoot { rootA in
            try withRoot { rootB in
                try writeSession(
                    meta(id: sampleID, total: 400, updated: "2026-10-16T12:00:00Z"),
                    to: rootA.appendingPathComponent("\(sampleID).json"))
                try writeSession(
                    meta(id: sampleID, total: 900, updated: "2026-10-15T12:00:00Z"),
                    to: rootB.appendingPathComponent("\(sampleID).json"))
                let events = try CodeWhaleLoader.load(roots: [rootA, rootB]).events
                #expect(events.count == 1)
                #expect(events.first?.total == 900)
            }
        }
    }

    @Test func usageLoadersEncaminhaCodeWhaleComFixture() throws {
        // UUID proprio: stampRoots inclui ~/.codewhale/sessions real (mesmo ID do sample colidiria).
        let wiredID = "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee"
        try withRoot { root in
            try writeSession(meta(id: wiredID, total: 55), to: root.appendingPathComponent("\(wiredID).json"))
            let result = UsageLoaders.load(.codewhale, force: true, customRoots: [root])
            #expect(result.status.warning == nil)
            let match = result.events.first { $0.sourceEventID == wiredID }
            #expect(match?.tool == .codewhale)
            #expect(match?.total == 55)
        }
    }
}
