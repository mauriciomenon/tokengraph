import Foundation
import SQLite3
import Testing
@testable import TokenGraphCore

struct ImportMetadataTests {
    private let timestamp = "2026-10-03T10:00:00Z"

    private func fixture(_ body: (URL) throws -> Void) throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("tokengraph-metadata-\(UUID())")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { do { try FileManager.default.removeItem(at: root) } catch { Issue.record(error) } }
        try body(root)
    }

    private func write(_ records: [[String: Any]], to file: URL) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        var data = Data()
        for record in records { data.append(try JSONSerialization.data(withJSONObject: record)); data.append(10) }
        try data.write(to: file)
    }

    private func database(_ file: URL, sql: String) throws {
        var connection: OpaquePointer?
        guard sqlite3_open(file.path, &connection) == SQLITE_OK else { throw LoaderError.message("Fixture SQLite nao abriu.") }
        defer { sqlite3_close(connection) }
        guard sqlite3_exec(connection, sql, nil, nil, nil) == SQLITE_OK else { throw LoaderError.message("SQL da fixture falhou.") }
    }

    @Test func conservaCamposDesconhecidosSemTextoOuCredenciais() throws {
        let metadata = try UsageMetadataCapture.capture(usage: [
            "input_tokens": 100, "output_tokens": 20, "reasoning_tokens": 7,
            "cache_read_input_tokens": 40, "cache_creation_input_tokens": 5,
            "cost": "0.001230", "currency": "USD", "future_counter": 19,
            "detail": ["future_flag": true, "prompt": "privado", "authorization": "segredo"]
        ], record: ["requestedModel": "pedido", "resolvedModel": "executado", "session_id": "s",
                    "thread_id": "t", "turn_id": "u", "request_id": "r", "duration_ms": 12.5], model: "executado")
        #expect(metadata.reasoningTokens == 7)
        #expect(metadata.cacheReadTokens == 40 && metadata.cacheWriteTokens == 5)
        #expect(metadata.requestedModel == "pedido" && metadata.effectiveModel == "executado")
        #expect(metadata.sessionID == "s" && metadata.threadID == "t" && metadata.turnID == "u" && metadata.requestID == "r")
        #expect(metadata.durationMilliseconds == 12.5)
        #expect(metadata.cost == "0.001230" && metadata.currency == "USD")
        let raw = try #require(metadata.rawUsageJSON)
        #expect(raw.contains("future_counter") && raw.contains("future_flag"))
        #expect(!raw.contains("privado") && !raw.contains("segredo"))
    }

    @Test func modeloSelecionadoNaoProvaExecucao() throws {
        let metadata = try UsageMetadataCapture.capture(usage: ["input": 10], model: "selecionado", origin: "selected")
        #expect(metadata.requestedModel == "selecionado")
        #expect(metadata.effectiveModel == nil)
        #expect(metadata.modelOrigin == "selected")
    }

    @Test func modeloGenericoDeclaradoNaoProvaModeloEfetivo() throws {
        let event = try #require(try TokenExtractor.checkedEvent(tool: .omp,
            object: ["timestamp": timestamp, "model": "selecionado", "usage": ["input": 10]]))
        #expect(event.metadata?.effectiveModel == nil)
        #expect(event.metadata?.modelOrigin == "declared")
        let response = try #require(try TokenExtractor.checkedEvent(tool: .omp,
            object: ["timestamp": timestamp, "role": "assistant", "model": "executado", "usage": ["input": 10]]))
        #expect(response.metadata?.effectiveModel == "executado")
    }

    @Test func claudePiECodexConsumoPositivoSemDataInterrompeImportacao() throws {
        try fixture { root in
            let file = root.appendingPathComponent("events.jsonl")
            try write([["message": ["role": "assistant", "usage": ["input_tokens": 10, "output_tokens": 2]]]], to: file)
            #expect(throws: (any Error).self) { try ClaudeLoader.load(roots: [root]) }
            try write([["type": "message", "message": ["role": "assistant", "usage": ["input": 10, "output": 2]]]], to: file)
            #expect(throws: (any Error).self) { try PiLoader.load(root: root) }
            try write([["type": "event_msg", "payload": ["type": "token_count", "info": ["last_token_usage":
                ["input_tokens": 10, "output_tokens": 2, "total_tokens": 12]]]]], to: file)
            #expect(throws: (any Error).self) { try CodexLoader.load(previous: nil, stamps: [:], force: true, roots: [root]) }
        }
    }

    @Test func limiteDeMetadataFalhaSemAceitarArquivoParcial() throws {
        try fixture { root in
            let file = root.appendingPathComponent("events.jsonl")
            try write([["timestamp": timestamp, "usage": ["input": 10, "unknown": String(repeating: "x", count: 65_536)]]], to: file)
            #expect(throws: (any Error).self) { try ExtraJSONLLoader.loadWithCoverage(.omp, roots: [root]) }
        }
    }

    @Test func booleanosFracoesENegativosNaoViraramZero() throws {
        for value: Any in [true, 1.5, -1, NSNumber(value: 1.5), "1,5"] {
            #expect(throws: (any Error).self) {
                try TokenExtractor.checkedEvent(tool: .omp, object: ["timestamp": timestamp, "usage": ["input": value, "output": 2]])
            }
        }
        #expect(JSONValue.int(Int.max) == Int.max)
        #expect(JSONValue.int("1,234") == 1234)
    }

    @Test func cacheInclusivoComTotalNaoEContadoDuasVezes() throws {
        let event = try #require(try TokenExtractor.checkedEvent(tool: .kimi,
            object: ["timestamp": timestamp, "usage": ["input": 100, "output": 20, "cacheRead": 30, "totalTokens": 120]]))
        #expect(event.input == 100 && event.total == 120 && event.cache == 30)
        #expect(throws: (any Error).self) {
            try TokenExtractor.checkedEvent(tool: .kimi,
                object: ["timestamp": timestamp, "usage": ["input": 100, "output": 20, "cacheRead": 30]])
        }
    }

    @Test func espelhosGenericosDeduplicamEDivergenciaFalha() throws {
        try fixture { root in
            let record: [String: Any] = ["id": "resposta", "timestamp": timestamp, "usage": ["input": 10, "output": 2]]
            try write([record], to: root.appendingPathComponent("a.jsonl"))
            try write([record], to: root.appendingPathComponent("b.jsonl"))
            let result = try ExtraJSONLLoader.loadWithCoverage(.omp, roots: [root])
            #expect(result.events.count == 1)
            #expect(result.events.first?.metadata?.sourcePath != nil)
            var different = record; different["usage"] = ["input": 11, "output": 2]
            try write([different], to: root.appendingPathComponent("b.jsonl"))
            #expect(throws: (any Error).self) { try ExtraJSONLLoader.loadWithCoverage(.omp, roots: [root]) }
        }
    }

    @Test func opencodexOverflowViraErroEConservaReasoning() throws {
        try fixture { root in
            let file = root.appendingPathComponent("usage.jsonl")
            var record: [String: Any] = ["requestId": "r", "timestamp": 1_791_024_000_000,
                "model": "efetivo", "provider": "provedor", "usageStatus": "reported", "totalTokens": 15,
                "usage": ["inputTokens": 10, "outputTokens": 2, "cachedInputTokens": 1, "reasoningOutputTokens": 2]]
            try write([record], to: file)
            let event = try #require(OpenCodexLoader.load(file: file).first)
            #expect(event.sourceEventID == "r" && event.provider == "provedor")
            #expect(event.metadata?.reasoningTokens == 2 && event.metadata?.cacheReadTokens == 1)
            #expect(event.metadata?.effectiveModel == "efetivo" && event.metadata?.sourcePath == file.path)
            record["usage"] = ["inputTokens": Int.max, "outputTokens": 1, "cachedInputTokens": 1]
            try write([record], to: file)
            #expect(throws: (any Error).self) { try OpenCodexLoader.load(file: file) }
        }
    }

    @Test func claudeEPiOverflowNaoEncerramImportador() throws {
        try fixture { root in
            let file = root.appendingPathComponent("events.jsonl")
            let claude: [String: Any] = ["timestamp": timestamp, "message": ["id": "m", "model": "claude",
                "usage": ["input_tokens": Int.max, "cache_read_input_tokens": 1]]]
            try write([claude], to: file)
            #expect(throws: (any Error).self) { try ClaudeLoader.load(roots: [root]) }
            let pi: [String: Any] = ["id": "p", "type": "message", "timestamp": timestamp,
                "message": ["role": "assistant", "model": "pi", "usage": ["input": Int.max, "cacheRead": 1]]]
            try write([pi], to: file)
            #expect(throws: (any Error).self) { try PiLoader.load(root: root) }
        }
    }

    @Test func bitoOverflowViraErroSemPerderModeloBruto() throws {
        try fixture { root in
            let db = root.appendingPathComponent("bito.db")
            try database(db, sql: """
                CREATE TABLE llm_request_tracking(timestamp INTEGER,input_tokens INTEGER,output_tokens INTEGER,
                    cache_creation_input_tokens INTEGER,cache_read_input_tokens INTEGER,model TEXT,success INTEGER);
                INSERT INTO llm_request_tracking VALUES(1791024000000,10,2,1,3,'modelo (high)',1);
                """)
            let event = try #require(BitoWingmanLoader.load(database: db).events.first)
            #expect(event.metadata?.effectiveModel == "modelo (high)")
            #expect(event.metadata?.cacheWriteTokens == 1 && event.metadata?.cacheReadTokens == 3)
            try database(db, sql: "UPDATE llm_request_tracking SET input_tokens=\(Int.max),cache_read_input_tokens=1;")
            #expect(throws: (any Error).self) { try BitoWingmanLoader.load(database: db) }
        }
    }

    @Test func openCodexDetalheXaiAcimaDeOutPreservaContadoresReportados() throws {
        try fixture { root in
            let file = root.appendingPathComponent("usage.jsonl")
            try write([["requestId": "r", "timestamp": 1700000000000, "usageStatus": "reported",
                        "provider": "xai", "model": "modelo", "totalTokens": 193191,
                        "usage": ["inputTokens": 192352, "outputTokens": 839,
                                  "cachedInputTokens": 189952, "reasoningOutputTokens": 2650]]], to: file)
            let event = try #require(OpenCodexLoader.load(file: file).first)
            #expect(event.input == 192352 && event.output == 839 && event.total == 193191)
            #expect(event.metadata?.reasoningTokens == 2650)
        }
    }

    @Test func dshCompletaSomenteResidualComprovadoEMarcaCoberturaIntegral() throws {
        try fixture { root in
            let session = root.appendingPathComponent("sessions/s/session.v3.jsonl")
            let usage: [String: Any] = ["inputTokens": 10, "outputTokens": 2, "cacheReadTokens": 3, "cacheWriteTokens": 0, "totalTokens": 15]
            try write([["type": "session", "id": "s", "version": 3],
                ["type": "assistant/message", "time": timestamp, "seq": 1,
                 "data": ["usage": usage, "message": ["id": "m", "source": ["model": "modelo"]]]]], to: session)
            let cache = root.appendingPathComponent("usage-stats-cache.json")
            func saveCache(_ tokens: [String: Any]) throws {
                let record: [String: Any] = ["version": 5, "sessions": ["s": ["days": ["2026-10-03": ["models": ["modelo": tokens]]]]]]
                try JSONSerialization.data(withJSONObject: record).write(to: cache)
            }
            var calendar = Calendar(identifier: .gregorian); calendar.timeZone = TimeZone(secondsFromGMT: 0)!
            try saveCache(["inputTokens": 20, "outputTokens": 4, "cacheReadTokens": 6, "cacheWriteTokens": 0, "totalTokens": 30])
            let partial = try DSHLoader.load(roots: [root], calendar: calendar).events
            #expect(partial.count == 2 && partial.reduce(0) { $0 + $1.total } == 30)
            #expect(partial.first(where: { $0.metadata?.timePrecision == "day" })?.total == 15)
            try saveCache(usage)
            let complete = try DSHLoader.load(roots: [root], calendar: calendar).events
            #expect(complete.count == 1 && complete.first?.total == 15)
            #expect(complete.first?.metadata?.supersededSourceEventIDs == ["daily:s:2026-10-03:modelo"])
            let archive = root.appendingPathComponent("history.sqlite")
            try UsageArchive.save(UsageSnapshot(savedAt: Date(timeIntervalSince1970: 1), stamps: [:],
                events: partial.filter { $0.metadata?.timePrecision == "day" }), at: archive)
            try UsageArchive.save(UsageSnapshot(savedAt: Date(timeIntervalSince1970: 2), stamps: [:], events: complete), at: archive)
            #expect(try UsageArchive.events(at: archive).reduce(0) { $0 + $1.total } == 15)
        }
    }

    @Test func dshAgregadoReapareceMaiorSemDuplicarDetalhesHistoricos() throws {
        try fixture { root in
            let cache = root.appendingPathComponent("usage-stats-cache.json")
            let transcript = root.appendingPathComponent("sessions/s/session.v3.jsonl")
            let archive = root.appendingPathComponent("history.sqlite")
            var calendar = Calendar(identifier: .gregorian); calendar.timeZone = TimeZone(secondsFromGMT: 0)!
            func aggregate(_ input: Int, _ output: Int) throws {
                let record: [String: Any] = ["version": 5, "sessions": ["s": ["days": ["2026-10-03": ["models": ["modelo":
                    ["inputTokens": input, "outputTokens": output, "totalTokens": input + output]]]]]]]
                try JSONSerialization.data(withJSONObject: record).write(to: cache)
            }
            try aggregate(18, 2)
            let initial = try DSHLoader.load(roots: [root], calendar: calendar).events
            try UsageArchive.save(UsageSnapshot(savedAt: Date(timeIntervalSince1970: 1), stamps: [:], events: initial), at: archive)
            try write([["type": "session", "id": "s", "version": 3],
                ["type": "assistant/message", "time": timestamp, "seq": 1,
                 "data": ["usage": ["inputTokens": 18, "outputTokens": 2, "totalTokens": 20],
                          "message": ["id": "m", "source": ["model": "modelo"]]]]], to: transcript)
            let detailed = try DSHLoader.load(roots: [root], calendar: calendar, historicalEvents: UsageArchive.events(at: archive)).events
            try UsageArchive.save(UsageSnapshot(savedAt: Date(timeIntervalSince1970: 2), stamps: [:], events: detailed), at: archive)
            #expect(try UsageArchive.events(at: archive).reduce(0) { $0 + $1.total } == 20)
            try FileManager.default.removeItem(at: transcript)
            try aggregate(27, 3)
            let remaining = try DSHLoader.load(roots: [root], calendar: calendar, historicalEvents: UsageArchive.events(at: archive)).events
            #expect(remaining.count == 1 && remaining[0].total == 10)
            #expect(remaining[0].metadata?.reconciledResidual == true)
            try UsageArchive.save(UsageSnapshot(savedAt: Date(timeIntervalSince1970: 3), stamps: [:], events: remaining), at: archive)
            #expect(try UsageArchive.events(at: archive).reduce(0) { $0 + $1.total } == 30)
        }
    }

    @Test(arguments: [false, true]) func zcodeBancoAusenteTranscritoMaiorSubstituiHistoricoDaSessao(exact: Bool) throws {
        try fixture { root in
            let db = root.appendingPathComponent("db.sqlite")
            let agents = root.appendingPathComponent("agents")
            let archive = root.appendingPathComponent("history.sqlite")
            try database(db, sql: """
                CREATE TABLE model_usage(id TEXT PRIMARY KEY,session_id TEXT,assistant_message_id TEXT,
                    model_id TEXT,started_at INTEGER,completed_at INTEGER,input_tokens INTEGER,output_tokens INTEGER,
                    cache_read_input_tokens INTEGER,cache_creation_input_tokens INTEGER,computed_total_tokens INTEGER);
                INSERT INTO model_usage VALUES('r','s',\(exact ? "'m'" : "NULL"),'modelo',1791024000000,1791024001000,18,2,0,0,20);
                """)
            let initial = try ZcodeLoader.load(database: db, agents: agents).events
            try UsageArchive.save(UsageSnapshot(savedAt: Date(timeIntervalSince1970: 1), stamps: [:], events: initial), at: archive)
            try FileManager.default.removeItem(at: db)
            var payload: [String: Any] = ["model": "modelo", "usage": ["inputTokens": 27, "outputTokens": 3, "totalTokens": 30]]
            if exact { payload["assistantMessageId"] = "m" }
            try write([["type": "model_complete", "id": "t", "sessionId": "s", "timestamp": timestamp, "payload": payload]],
                      to: agents.appendingPathComponent("transcript.jsonl"))
            let next = try ZcodeLoader.load(database: db, agents: agents, historicalEvents: UsageArchive.events(at: archive)).events
            #expect(next.count == 1 && next[0].total == 30)
            #expect(next[0].metadata?.supersededSourceEventIDs == ["request:r"])
            try UsageArchive.save(UsageSnapshot(savedAt: Date(timeIntervalSince1970: 2), stamps: [:], events: next), at: archive)
            #expect(try UsageArchive.events(at: archive).reduce(0) { $0 + $1.total } == 30)
        }
    }

    @Test func qwenAgregadoRepetidoNaoDuplicaEComplementaAPI() throws {
        try fixture { root in
            let api: [String: Any] = ["schemaVersion": 1, "id": "r", "sessionId": "s", "timestamp": timestamp,
                "model": "modelo", "inputTokens": 10, "outputTokens": 2, "totalTokens": 12]
            try write([api], to: root.appendingPathComponent("usage/token-usage-2026-10.jsonl"))
            let aggregate: [String: Any] = ["version": 1, "sessionId": "s", "timestamp": 1_791_024_000_000,
                "models": ["modelo": ["inputTokens": 20, "outputTokens": 4, "totalTokens": 24, "cachedTokens": 0]]]
            try write([aggregate, aggregate], to: root.appendingPathComponent("usage_record.jsonl"))
            let result = try QwenLoader.load(root: root)
            #expect(result.count == 2)
            #expect(result.reduce(0) { $0 + $1.total } == 24)
        }
    }

    @Test func eventoAntigoDecodificaSemMetadata() throws {
        let json = Data("{\"date\":0,\"tool\":\"codex\",\"model\":\"m\",\"input\":1,\"output\":2,\"cache\":0,\"total\":3}".utf8)
        #expect(try JSONDecoder().decode(TokenEvent.self, from: json).metadata == nil)
    }

    @Test(arguments: [false, true]) func codexDeltaLegadoMudaSemDuplicarHistorico(legadoSemID: Bool) throws {
        try fixture { root in
            let file = root.appendingPathComponent("session.jsonl")
            let legacy: [String: Any] = ["type": "event_msg", "timestamp": timestamp,
                "payload": ["type": "token_count", "info": ["total_token_usage": ["input_tokens": 100, "output_tokens": 0, "total_tokens": 100]]]]
            let response: [String: Any] = ["type": "token_usage_record", "timestamp": timestamp,
                "payload": ["response_id": "r", "usage": ["input_tokens": 40, "output_tokens": 0, "total_tokens": 40],
                    "thread_token_usage": ["input_tokens": 100, "output_tokens": 0, "total_tokens": 100]]]
            let archive = root.appendingPathComponent("archive.sqlite")
            try write([legacy], to: file)
            let first = try CodexLoader.events(in: file)
            let initial = first.map { value in
                var event = value
                if legadoSemID { event.sourceEventID = nil; event.metadata = nil }
                return event
            }
            try UsageArchive.save(UsageSnapshot(savedAt: Date(timeIntervalSince1970: 1), stamps: [:], events: initial), at: archive)
            try write([legacy, response], to: file)
            let second = try CodexLoader.events(in: file)
            #expect(first.first?.sourceEventID == second.first?.sourceEventID)
            #expect(second.map(\.total) == [60, 40])
            try UsageArchive.save(UsageSnapshot(savedAt: Date(timeIntervalSince1970: 2), stamps: [:], events: second), at: archive)
            #expect(try UsageArchive.events(at: archive).reduce(0) { $0 + $1.total } == 100)
            var full = response
            full["payload"] = ["response_id": "r", "usage": ["input_tokens": 100, "output_tokens": 0, "total_tokens": 100],
                "thread_token_usage": ["input_tokens": 100, "output_tokens": 0, "total_tokens": 100]]
            try write([legacy, full], to: file)
            let complete = try CodexLoader.events(in: file)
            #expect(complete.count == 1)
            try UsageArchive.save(UsageSnapshot(savedAt: Date(timeIntervalSince1970: 3), stamps: [:], events: complete), at: archive)
            #expect(try UsageArchive.events(at: archive).reduce(0) { $0 + $1.total } == 100)
        }
    }

    @Test func cancelarCursorInterrompeEsperaSemRede() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ImportCSVWaitingProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let task = Task.detached { try CursorLoader.fetchCSV(token: "fixture", sessions: [session]) }
        try await Task.sleep(for: .milliseconds(80))
        let start = ContinuousClock.now
        task.cancel()
        do { _ = try await task.value; Issue.record("Cursor continuou depois do cancelamento.") }
        catch is CancellationError { #expect(start.duration(to: .now) < .milliseconds(300)) }
        catch { Issue.record("Cancelamento virou outro erro: \(error.localizedDescription)") }
    }

    @Test func ioTextualGenericoNaoViraTokensECabecalhoCSVRepetidoFalha() throws {
        #expect(try TokenExtractor.checkedEvent(tool: .omp, object: ["input": "texto", "output": "resultado"]) == nil)
        #expect(throws: (any Error).self) {
            try TokenExtractor.checkedEvent(tool: .omp, object: ["timestamp": timestamp, "input_tokens": "texto"])
        }
        #expect(throws: (any Error).self) {
            try CursorLoader.parseCSV("Date,Model,Total Tokens,Model\n\(timestamp),m,12,m\n")
        }
    }

    @Test func requestOpenCodexDuplicadoDivergenteNaoEIgnorado() throws {
        try fixture { root in
            let file = root.appendingPathComponent("usage.jsonl")
            let record: [String: Any] = ["requestId": "r", "timestamp": 1_791_024_000_000,
                "usageStatus": "reported", "totalTokens": 12, "usage": ["inputTokens": 10, "outputTokens": 2]]
            var different = record; different["usage"] = ["inputTokens": 11, "outputTokens": 2]
            try write([record, different], to: file)
            #expect(throws: (any Error).self) { try OpenCodexLoader.load(file: file) }
        }
    }
}

private final class ImportCSVWaitingProtocol: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {}
    override func stopLoading() {}
}
