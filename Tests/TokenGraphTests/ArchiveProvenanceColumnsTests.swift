import Foundation
import SQLite3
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
        #expect(columns.filter { $0["hidden"] == "2" }.count == 24 + UsageArchive.sourceFieldColumns.count)
        let backup = root.appendingPathComponent("backup.sqlite3")
        try UsageArchive.backup(from: archive, to: backup)
        #expect(try UsageArchive.events(at: backup) == [event])
    }

    @Test func camposPadronizadosVemDoRegistroOriginalDeCadaFonte() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("tg-columns-\(UUID())")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let archive = root.appendingPathComponent("usage.sqlite3")
        func evento(_ id: String, usage: [String: Any], record: [String: Any]) throws -> TokenEvent {
            var event = TokenEvent(date: Date(timeIntervalSince1970: 1_790_000_000), tool: .codex, model: "m",
                                   input: 10, output: 2, total: 12, sourceEventID: id)
            event.metadata = try UsageMetadataCapture.capture(usage: usage, record: record, model: "m")
            return event
        }
        let codex = try evento("a", usage: ["input_tokens": 10],
                               record: ["model_context_window": 400_000, "response_id": "resp_1",
                                        "root_turn_id": "t0"])
        let claude = try evento("b", usage: ["input_tokens": 10],
                                record: ["stop_reason": "end_turn", "api": "anthropic-messages",
                                         "parentId": "p1", "provider": "anthropic"])
        let devin = try evento("c", usage: ["ttft_ms": 120, "tokens_per_sec": 41.5],
                               record: ["finish_reason": "stop", "message_id": "m1", "attempt_index": 2])
        try UsageArchive.save(UsageSnapshot(savedAt: Date(), stamps: [:], events: [codex, claude, devin]),
                              at: archive)
        let rows = try SQLite.query(archive, sql: """
            SELECT source_event_id id,context_window,finish_reason,response_id,message_id,parent_id,
              root_turn_id,attempt_index,api_kind,provider_reported,ttft_ms,tokens_per_second
            FROM usage_events ORDER BY source_event_id
            """)
        #expect(rows.map { $0["context_window"] } == ["400000", nil, nil])
        #expect(rows.map { $0["finish_reason"] } == [nil, "end_turn", "stop"])
        #expect(rows.map { $0["response_id"] } == ["resp_1", nil, nil])
        #expect(rows.map { $0["root_turn_id"] } == ["t0", nil, nil])
        #expect(rows.map { $0["api_kind"] } == [nil, "anthropic-messages", nil])
        #expect(rows.map { $0["provider_reported"] } == [nil, "anthropic", nil])
        #expect(rows.map { $0["parent_id"] } == [nil, "p1", nil])
        #expect(rows.map { $0["message_id"] } == [nil, nil, "m1"])
        #expect(rows.map { $0["attempt_index"] } == [nil, nil, "2"])
        #expect(rows.map { $0["ttft_ms"].flatMap(Double.init) } == [nil, nil, 120])
        #expect(rows.map { $0["tokens_per_second"].flatMap(Double.init) } == [nil, nil, 41.5])
    }

    @Test func contextoDoClienteEDoProjetoViraColuna() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("tg-columns-\(UUID())")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let archive = root.appendingPathComponent("usage.sqlite3")
        func evento(_ id: String, usage: [String: Any], record: [String: Any]) throws -> TokenEvent {
            var event = TokenEvent(date: Date(timeIntervalSince1970: 1_790_000_000), tool: .claude, model: "m",
                                   input: 10, output: 2, total: 12, sourceEventID: id)
            event.metadata = try UsageMetadataCapture.capture(usage: usage, record: record, model: "m")
            return event
        }
        let claude = try evento("a", usage: ["input_tokens": 10, "service_tier": "standard", "inference_geo": "us"],
                                record: ["cwd": "/proj", "gitBranch": "dev", "version": "3.1.0",
                                         "entrypoint": "cli", "isSidechain": false, "apiErrorStatus": 529,
                                         "message": ["content": "texto privado"]])
        let codex = try evento("b", usage: ["input_tokens": 10],
                               record: ["cwd": "/outro", "cli_version": "0.99", "originator": "codex_cli_rs",
                                        "git": ["branch": "main", "commit_hash": "abc", "repository_url": "git@x:y"]])
        try UsageArchive.save(UsageSnapshot(savedAt: Date(), stamps: [:], events: [claude, codex]), at: archive)
        let rows = try SQLite.query(archive, sql: """
            SELECT project_path,git_branch,git_commit,git_repository,client_version,client_entrypoint,
              is_sidechain,service_tier,inference_geo,api_error_status,metadata_json
            FROM usage_events ORDER BY source_event_id
            """)
        #expect(rows.map { $0["project_path"] } == ["/proj", "/outro"])
        #expect(rows.map { $0["git_branch"] } == ["dev", "main"])
        #expect(rows.map { $0["git_commit"] } == [nil, "abc"])
        #expect(rows.map { $0["git_repository"] } == [nil, "git@x:y"])
        #expect(rows.map { $0["client_version"] } == ["3.1.0", "0.99"])
        #expect(rows.map { $0["client_entrypoint"] } == ["cli", "codex_cli_rs"])
        #expect(rows.map { $0["is_sidechain"] } == ["0", nil])
        #expect(rows.map { $0["service_tier"] } == ["standard", nil])
        #expect(rows.map { $0["inference_geo"] } == ["us", nil])
        #expect(rows.map { $0["api_error_status"] } == ["529", nil])
        #expect(rows.allSatisfy { $0["metadata_json"]?.contains("texto privado") == false })
    }

    @Test func colunaComExpressaoAntigaERecriadaEOpenCodeEntraNosNomesPadrao() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("tg-columns-\(UUID())")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let archive = root.appendingPathComponent("usage.sqlite3")
        var event = TokenEvent(date: Date(timeIntervalSince1970: 1_790_000_000), tool: .opencode, model: "m",
                               input: 10, output: 2, total: 12, sourceEventID: "o1")
        event.metadata = try UsageMetadataCapture.capture(
            usage: ["input": 10], record: ["path": ["cwd": "/proj", "root": "/proj"], "mode": "build",
                                           "finish": "stop", "providerID": "anthropic", "parentID": "p0"],
            model: "m")
        try UsageArchive.save(UsageSnapshot(savedAt: Date(), stamps: [:], events: [event]), at: archive)
        // Banco de versao anterior: finish_reason com definicao velha.
        var database: OpaquePointer?
        #expect(sqlite3_open(archive.path, &database) == SQLITE_OK)
        #expect(sqlite3_exec(database, """
            ALTER TABLE usage_events DROP COLUMN finish_reason;
            ALTER TABLE usage_events ADD COLUMN finish_reason TEXT GENERATED ALWAYS AS (NULL) VIRTUAL;
            """, nil, nil, nil) == SQLITE_OK)
        sqlite3_close(database)
        try UsageArchive.save(UsageSnapshot(savedAt: Date(), stamps: [:], events: [event]), at: archive)
        let row = try #require(try SQLite.query(archive, sql: """
            SELECT project_path,agent_mode,finish_reason,provider_reported,parent_id FROM usage_events
            """).first)
        #expect(row["project_path"] == "/proj")
        #expect(row["agent_mode"] == "build")
        #expect(row["finish_reason"] == "stop")
        #expect(row["provider_reported"] == "anthropic")
        #expect(row["parent_id"] == "p0")
    }
}
