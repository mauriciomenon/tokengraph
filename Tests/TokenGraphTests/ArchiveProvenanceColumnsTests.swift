import Foundation
import Testing

@testable import TokenGraphCore

struct ArchiveProvenanceColumnsTests {
    @Test func colunasConsultaveisMantemUmaFonteDeVerdadeEReabertura() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("tg-columns-\(UUID())")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { do { try FileManager.default.removeItem(at: root) } catch { Issue.record(error) } }
        let archive = root.appendingPathComponent("usage.sqlite3")
        let source: [String: Any] = [
            "timestamp": "2026-10-05T12:00:00Z", "created_at": "2026-10-05T13:00:00Z",
            "requestedModel": "pedido", "servedModel": "efetivo", "session_id": "s", "request_id": "r",
            "effort": "high", "perTurnEffort": "max", "thinkingDurationMs": 18
        ]
        var event = TokenEvent(
            date: try #require(JSONValue.date(source["timestamp"])), tool: .codex,
            model: "efetivo", input: 10, output: 2, cache: 3, total: 12, sourceEventID: "r",
            metadata: try UsageMetadataCapture.capture(
                usage: ["reasoning_tokens": 1, "cache_read_tokens": 3, "total_time_ms": 25],
                record: source, model: "efetivo", dateField: "timestamp"))
        for duration in [25.0, 27.0] {
            event.metadata?.durationMilliseconds = duration
            try UsageArchive.save(UsageSnapshot(savedAt: Date(), stamps: [:], events: [event]), at: archive)
            let row = try #require(try SQLite.query(archive, sql: """
                SELECT reasoning_tokens,reasoning_effort,cache_read_tokens,requested_model,effective_model,
                  session_id,request_id,duration_milliseconds,source_timestamps_json FROM usage_events
                """).first)
            #expect(row["reasoning_tokens"] == "1" && row["reasoning_effort"] == "high")
            #expect(row["cache_read_tokens"] == "3")
            #expect(row["requested_model"] == "pedido" && row["effective_model"] == "efetivo")
            #expect(row["session_id"] == "s" && row["request_id"] == "r")
            #expect(row["duration_milliseconds"].flatMap(Double.init) == duration)
            #expect(row["source_timestamps_json"]?.contains("13:00:00") == true)
            #expect(try UsageArchive.events(at: archive) == [event])
        }
        let columns = try SQLite.query(archive, sql: "PRAGMA table_xinfo(usage_events)")
        #expect(columns.filter { $0["hidden"] == "2" }.count == 23)
        let backup = root.appendingPathComponent("backup.sqlite3")
        try UsageArchive.backup(from: archive, to: backup)
        #expect(try UsageArchive.events(at: backup) == [event])
    }
}
