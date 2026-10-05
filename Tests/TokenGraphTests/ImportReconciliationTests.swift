import Foundation
import SQLite3
import Testing
@testable import TokenGraphCore

extension ImportMetadataTests {
    @Test func dshCompletaSomenteResidualComprovadoEMarcaCoberturaIntegral() throws {
        try fixture { root in
            let session = root.appendingPathComponent("sessions/s/session.v3.jsonl")
            let usage: [String: Any] = [
                "inputTokens": 10, "outputTokens": 2, "cacheReadTokens": 3, "cacheWriteTokens": 0, "totalTokens": 15
            ]
            try write(
                [
                    ["type": "session", "id": "s", "version": 3],
                    [
                        "type": "assistant/message", "time": timestamp, "seq": 1,
                        "data": ["usage": usage, "message": ["id": "m", "source": ["model": "modelo"]]]
                    ]
                ], to: session)
            let cache = root.appendingPathComponent("usage-stats-cache.json")
            func saveCache(_ tokens: [String: Any]) throws {
                let record: [String: Any] = [
                    "version": 5, "sessions": ["s": ["days": ["2026-10-03": ["models": ["modelo": tokens]]]]]
                ]
                try JSONSerialization.data(withJSONObject: record).write(to: cache)
            }
            var calendar = Calendar(identifier: .gregorian); calendar.timeZone = TimeZone(secondsFromGMT: 0)!
            try saveCache([
                "inputTokens": 20, "outputTokens": 4, "cacheReadTokens": 6, "cacheWriteTokens": 0, "totalTokens": 30
            ])
            let partial = try DSHLoader.load(roots: [root], calendar: calendar).events
            #expect(partial.count == 2 && partial.reduce(0) { $0 + $1.total } == 30)
            #expect(partial.first(where: { $0.metadata?.timePrecision == "day" })?.total == 15)
            try saveCache(usage)
            let complete = try DSHLoader.load(roots: [root], calendar: calendar).events
            #expect(complete.count == 1 && complete.first?.total == 15)
            #expect(complete.first?.metadata?.supersededSourceEventIDs == ["daily:s:2026-10-03:modelo"])
            let archive = root.appendingPathComponent("history.sqlite")
            try UsageArchive.save(
                UsageSnapshot(
                    savedAt: Date(timeIntervalSince1970: 1), stamps: [:],
                    events: partial.filter { $0.metadata?.timePrecision == "day" }), at: archive)
            try UsageArchive.save(
                UsageSnapshot(savedAt: Date(timeIntervalSince1970: 2), stamps: [:], events: complete), at: archive)
            #expect(try UsageArchive.events(at: archive).reduce(0) { $0 + $1.total } == 15)
        }
    }

    @Test func dshAgregadoReapareceMaiorSemDuplicarDetalhesHistoricos() throws {
        try fixture { root in
            let cache = root.appendingPathComponent("usage-stats-cache.json")
            let transcript = root.appendingPathComponent("sessions/s/session.v3.jsonl")
            let archive = root.appendingPathComponent("history.sqlite")
            var calendar = Calendar(identifier: .gregorian); calendar.timeZone = TimeZone(secondsFromGMT: 0)!
            try writeDSHAggregate(18, 2, to: cache)
            let initial = try DSHLoader.load(roots: [root], calendar: calendar).events
            try UsageArchive.save(
                UsageSnapshot(savedAt: Date(timeIntervalSince1970: 1), stamps: [:], events: initial), at: archive)
            try write(
                [
                    ["type": "session", "id": "s", "version": 3],
                    [
                        "type": "assistant/message", "time": timestamp, "seq": 1,
                        "data": [
                            "usage": ["inputTokens": 18, "outputTokens": 2, "totalTokens": 20],
                            "message": ["id": "m", "source": ["model": "modelo"]]
                        ]
                    ]
                ], to: transcript)
            let detailed = try DSHLoader.load(
                roots: [root], calendar: calendar, historicalEvents: UsageArchive.events(at: archive)
            ).events
            try UsageArchive.save(
                UsageSnapshot(savedAt: Date(timeIntervalSince1970: 2), stamps: [:], events: detailed), at: archive)
            #expect(try UsageArchive.events(at: archive).reduce(0) { $0 + $1.total } == 20)
            try FileManager.default.removeItem(at: transcript)
            try writeDSHAggregate(27, 3, to: cache)
            let remaining = try DSHLoader.load(
                roots: [root], calendar: calendar, historicalEvents: UsageArchive.events(at: archive)
            ).events
            #expect(remaining.count == 1 && remaining[0].total == 10)
            #expect(remaining[0].metadata?.reconciledResidual == true)
            try UsageArchive.save(
                UsageSnapshot(savedAt: Date(timeIntervalSince1970: 3), stamps: [:], events: remaining), at: archive)
            #expect(try UsageArchive.events(at: archive).reduce(0) { $0 + $1.total } == 30)
        }
    }

    @Test(arguments: [false, true])
    func zcodeBancoAusenteTranscritoMaiorSubstituiHistoricoDaSessao(exact: Bool) throws {
        try fixture { root in
            let databaseFile = root.appendingPathComponent("db.sqlite")
            let agents = root.appendingPathComponent("agents")
            let archive = root.appendingPathComponent("history.sqlite")
            try database(
                databaseFile,
                sql: """
                    CREATE TABLE model_usage(id TEXT PRIMARY KEY,session_id TEXT,assistant_message_id TEXT,
                        model_id TEXT,started_at INTEGER,completed_at INTEGER,
                        input_tokens INTEGER,output_tokens INTEGER,
                        cache_read_input_tokens INTEGER,cache_creation_input_tokens INTEGER,
                        computed_total_tokens INTEGER);
                    INSERT INTO model_usage VALUES('r','s',\(exact ? "'m'" : "NULL"),'modelo',
                        1791024000000,1791024001000,18,2,0,0,20);
                    """)
            let initial = try ZcodeLoader.load(database: databaseFile, agents: agents).events
            try UsageArchive.save(
                UsageSnapshot(savedAt: Date(timeIntervalSince1970: 1), stamps: [:], events: initial), at: archive)
            try FileManager.default.removeItem(at: databaseFile)
            var payload: [String: Any] = [
                "model": "modelo", "usage": ["inputTokens": 27, "outputTokens": 3, "totalTokens": 30]
            ]
            if exact { payload["assistantMessageId"] = "m" }
            try write(
                [["type": "model_complete", "id": "t", "sessionId": "s", "timestamp": timestamp, "payload": payload]],
                to: agents.appendingPathComponent("transcript.jsonl"))
            let next = try ZcodeLoader.load(
                database: databaseFile, agents: agents, historicalEvents: UsageArchive.events(at: archive)
            ).events
            #expect(next.count == 1 && next[0].total == 30)
            #expect(next[0].metadata?.supersededSourceEventIDs == ["request:r"])
            try UsageArchive.save(
                UsageSnapshot(savedAt: Date(timeIntervalSince1970: 2), stamps: [:], events: next), at: archive)
            #expect(try UsageArchive.events(at: archive).reduce(0) { $0 + $1.total } == 30)
        }
    }

    @Test func qwenAgregadoRepetidoNaoDuplicaEComplementaAPI() throws {
        try fixture { root in
            let api: [String: Any] = [
                "schemaVersion": 1, "id": "r", "sessionId": "s", "timestamp": timestamp,
                "model": "modelo", "inputTokens": 10, "outputTokens": 2, "totalTokens": 12
            ]
            try write([api], to: root.appendingPathComponent("usage/token-usage-2026-10.jsonl"))
            let aggregate: [String: Any] = [
                "version": 1, "sessionId": "s", "timestamp": 1_791_024_000_000,
                "models": ["modelo": ["inputTokens": 20, "outputTokens": 4, "totalTokens": 24, "cachedTokens": 0]]
            ]
            try write([aggregate, aggregate], to: root.appendingPathComponent("usage_record.jsonl"))
            let result = try QwenLoader.load(root: root)
            #expect(result.count == 2)
            #expect(result.reduce(0) { $0 + $1.total } == 24)
        }
    }

    @Test func eventoAntigoDecodificaSemMetadata() throws {
        let json = Data(
            "{\"date\":0,\"tool\":\"codex\",\"model\":\"m\",\"input\":1,\"output\":2,\"cache\":0,\"total\":3}".utf8)
        #expect(try JSONDecoder().decode(TokenEvent.self, from: json).metadata == nil)
    }

    private func writeDSHAggregate(_ input: Int, _ output: Int, to cache: URL) throws {
        let record: [String: Any] = [
            "version": 5,
            "sessions": [
                "s": [
                    "days": [
                        "2026-10-03": [
                            "models": [
                                "modelo":
                                    [
                                        "inputTokens": input, "outputTokens": output,
                                        "totalTokens": input + output
                                    ]
                            ]
                        ]
                    ]
                ]
            ]
        ]
        try JSONSerialization.data(withJSONObject: record).write(to: cache)
    }

}
