import Foundation
import SQLite3
import Testing
@testable import TokenGraphCore

struct ImportMetadataTests {
    let timestamp = "2026-10-03T10:00:00Z"

    func fixture(_ body: (URL) throws -> Void) throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("tokengraph-metadata-\(UUID())")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { do { try FileManager.default.removeItem(at: root) } catch { Issue.record(error) } }
        try body(root)
    }

    func write(_ records: [[String: Any]], to file: URL) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        var data = Data()
        for record in records { data.append(try JSONSerialization.data(withJSONObject: record)); data.append(10) }
        try data.write(to: file)
    }

    func database(_ file: URL, sql: String) throws {
        var connection: OpaquePointer?
        guard sqlite3_open(file.path, &connection) == SQLITE_OK else {
            throw LoaderError.message("Fixture SQLite nao abriu.")
        }
        defer { sqlite3_close(connection) }
        guard sqlite3_exec(connection, sql, nil, nil, nil) == SQLITE_OK else {
            throw LoaderError.message("SQL da fixture falhou.")
        }
    }

    @Test func conservaCamposDesconhecidosSemTextoOuCredenciais() throws {
        let metadata = try UsageMetadataCapture.capture(
            usage: [
                "input_tokens": 100, "output_tokens": 20, "reasoning_tokens": 7,
                "cache_read_input_tokens": 40, "cache_creation_input_tokens": 5,
                "cost": "0.001230", "currency": "USD", "future_counter": 19,
                "detail": ["future_flag": true, "prompt": "privado", "authorization": "segredo"]
            ],
            record: [
                "requestedModel": "pedido", "resolvedModel": "executado", "session_id": "s",
                "thread_id": "t", "turn_id": "u", "request_id": "r", "duration_ms": 12.5
            ], model: "executado")
        #expect(metadata.reasoningTokens == 7)
        #expect(metadata.cacheReadTokens == 40 && metadata.cacheWriteTokens == 5)
        #expect(metadata.requestedModel == "pedido" && metadata.effectiveModel == "executado")
        #expect(
            metadata.sessionID == "s" && metadata.threadID == "t" && metadata.turnID == "u" && metadata.requestID == "r"
        )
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
        let event = try #require(
            try TokenExtractor.checkedEvent(
                tool: .omp,
                object: ["timestamp": timestamp, "model": "selecionado", "usage": ["input": 10]]))
        #expect(event.metadata?.effectiveModel == nil)
        #expect(event.metadata?.modelOrigin == "declared")
        let response = try #require(
            try TokenExtractor.checkedEvent(
                tool: .omp,
                object: ["timestamp": timestamp, "role": "assistant", "model": "executado", "usage": ["input": 10]]))
        #expect(response.metadata?.effectiveModel == "executado")
    }

    @Test func claudePiECodexConsumoPositivoSemDataInterrompeImportacao() throws {
        try fixture { root in
            let file = root.appendingPathComponent("events.jsonl")
            try write([["message": ["role": "assistant", "usage": ["input_tokens": 10, "output_tokens": 2]]]], to: file)
            #expect(throws: (any Error).self) { try ClaudeLoader.load(roots: [root]) }
            try write(
                [["type": "message", "message": ["role": "assistant", "usage": ["input": 10, "output": 2]]]], to: file)
            #expect(throws: (any Error).self) { try PiLoader.load(root: root) }
            try write(
                [
                    [
                        "type": "event_msg",
                        "payload": [
                            "type": "token_count",
                            "info": [
                                "last_token_usage":
                                    ["input_tokens": 10, "output_tokens": 2, "total_tokens": 12]
                            ]
                        ]
                    ]
                ], to: file)
            #expect(throws: (any Error).self) {
                try CodexLoader.load(previous: nil, stamps: [:], force: true, roots: [root])
            }
        }
    }

    @Test func limiteDeMetadataFalhaSemAceitarArquivoParcial() throws {
        try fixture { root in
            let file = root.appendingPathComponent("events.jsonl")
            try write(
                [["timestamp": timestamp, "usage": ["input": 10, "unknown": String(repeating: "x", count: 65_536)]]],
                to: file)
            #expect(throws: (any Error).self) { try ExtraJSONLLoader.loadWithCoverage(.omp, roots: [root]) }
        }
    }

    @Test func booleanosFracoesENegativosNaoViraramZero() throws {
        for value: Any in [true, 1.5, -1, NSNumber(value: 1.5), "1,5"] {
            #expect(throws: (any Error).self) {
                try TokenExtractor.checkedEvent(
                    tool: .omp, object: ["timestamp": timestamp, "usage": ["input": value, "output": 2]])
            }
        }
        #expect(JSONValue.int(Int.max) == Int.max)
        #expect(JSONValue.int("1,234") == 1234)
    }

    @Test func cacheInclusivoComTotalNaoEContadoDuasVezes() throws {
        let event = try #require(
            try TokenExtractor.checkedEvent(
                tool: .kimi,
                object: [
                    "timestamp": timestamp, "usage": ["input": 100, "output": 20, "cacheRead": 30, "totalTokens": 120]
                ]))
        #expect(event.input == 100 && event.total == 120 && event.cache == 30)
        #expect(throws: (any Error).self) {
            try TokenExtractor.checkedEvent(
                tool: .kimi,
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
            var record: [String: Any] = [
                "requestId": "r", "timestamp": 1_791_024_000_000,
                "model": "efetivo", "provider": "provedor", "usageStatus": "reported", "totalTokens": 15,
                "usage": ["inputTokens": 10, "outputTokens": 2, "cachedInputTokens": 1, "reasoningOutputTokens": 2]
            ]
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
            let claude: [String: Any] = [
                "timestamp": timestamp,
                "message": [
                    "id": "m", "model": "claude",
                    "usage": ["input_tokens": Int.max, "cache_read_input_tokens": 1]
                ]
            ]
            try write([claude], to: file)
            #expect(throws: (any Error).self) { try ClaudeLoader.load(roots: [root]) }
            let piSource: [String: Any] = [
                "id": "p", "type": "message", "timestamp": timestamp,
                "message": ["role": "assistant", "model": "piSource", "usage": ["input": Int.max, "cacheRead": 1]]
            ]
            try write([piSource], to: file)
            #expect(throws: (any Error).self) { try PiLoader.load(root: root) }
        }
    }

    @Test func bitoOverflowViraErroSemPerderModeloBruto() throws {
        try fixture { root in
            let databaseFile = root.appendingPathComponent("bito.db")
            try database(
                databaseFile,
                sql: """
                    CREATE TABLE llm_request_tracking(timestamp INTEGER,input_tokens INTEGER,output_tokens INTEGER,
                        cache_creation_input_tokens INTEGER,cache_read_input_tokens INTEGER,model TEXT,success INTEGER);
                    INSERT INTO llm_request_tracking VALUES(1791024000000,10,2,1,3,'modelo (high)',1);
                    """)
            let event = try #require(BitoWingmanLoader.load(database: databaseFile).events.first)
            #expect(event.metadata?.effectiveModel == "modelo (high)")
            #expect(event.metadata?.cacheWriteTokens == 1 && event.metadata?.cacheReadTokens == 3)
            try database(
                databaseFile, sql: "UPDATE llm_request_tracking SET input_tokens=\(Int.max),cache_read_input_tokens=1;")
            #expect(throws: (any Error).self) { try BitoWingmanLoader.load(database: databaseFile) }
        }
    }

    @Test func openCodexDetalheXaiAcimaDeOutPreservaContadoresReportados() throws {
        try fixture { root in
            let file = root.appendingPathComponent("usage.jsonl")
            try write(
                [
                    [
                        "requestId": "r", "timestamp": 1700000000000, "usageStatus": "reported",
                        "provider": "xai", "model": "modelo", "totalTokens": 193191,
                        "usage": [
                            "inputTokens": 192352, "outputTokens": 839,
                            "cachedInputTokens": 189952, "reasoningOutputTokens": 2650
                        ]
                    ]
                ], to: file)
            let event = try #require(OpenCodexLoader.load(file: file).first)
            #expect(event.input == 192352 && event.output == 839 && event.total == 193191)
            #expect(event.metadata?.reasoningTokens == 2650)
        }
    }

}
