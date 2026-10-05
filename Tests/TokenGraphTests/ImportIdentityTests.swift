import Foundation
import SQLite3
import Testing
@testable import TokenGraphCore

extension ImportMetadataTests {
    @Test(arguments: [false, true]) func codexDeltaLegadoMudaSemDuplicarHistorico(legadoSemID: Bool) throws {
        try fixture { root in
            let file = root.appendingPathComponent("session.jsonl")
            let legacy: [String: Any] = [
                "type": "event_msg", "timestamp": timestamp,
                "payload": [
                    "type": "token_count",
                    "info": ["total_token_usage": ["input_tokens": 100, "output_tokens": 0, "total_tokens": 100]]
                ]
            ]
            let response: [String: Any] = [
                "type": "token_usage_record", "timestamp": timestamp,
                "payload": [
                    "response_id": "r", "usage": ["input_tokens": 40, "output_tokens": 0, "total_tokens": 40],
                    "thread_token_usage": ["input_tokens": 100, "output_tokens": 0, "total_tokens": 100]
                ]
            ]
            let archive = root.appendingPathComponent("archive.sqlite")
            try write([legacy], to: file)
            let first = try CodexLoader.events(in: file)
            let initial = first.map { value in
                var event = value
                if legadoSemID { event.sourceEventID = nil; event.metadata = nil }
                return event
            }
            try UsageArchive.save(
                UsageSnapshot(savedAt: Date(timeIntervalSince1970: 1), stamps: [:], events: initial), at: archive)
            try write([legacy, response], to: file)
            let second = try CodexLoader.events(in: file)
            #expect(first.first?.sourceEventID == second.first?.sourceEventID)
            #expect(second.map(\.total) == [60, 40])
            try UsageArchive.save(
                UsageSnapshot(savedAt: Date(timeIntervalSince1970: 2), stamps: [:], events: second), at: archive)
            #expect(try UsageArchive.events(at: archive).reduce(0) { $0 + $1.total } == 100)
            var full = response
            full["payload"] = [
                "response_id": "r", "usage": ["input_tokens": 100, "output_tokens": 0, "total_tokens": 100],
                "thread_token_usage": ["input_tokens": 100, "output_tokens": 0, "total_tokens": 100]
            ]
            try write([legacy, full], to: file)
            let complete = try CodexLoader.events(in: file)
            #expect(complete.count == 1)
            try UsageArchive.save(
                UsageSnapshot(savedAt: Date(timeIntervalSince1970: 3), stamps: [:], events: complete), at: archive)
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
        do {
            _ = try await task.value; Issue.record("Cursor continuou depois do cancelamento.")
        } catch is CancellationError { #expect(start.duration(to: .now) < .milliseconds(300)) } catch {
            Issue.record("Cancelamento virou outro erro: \(error.localizedDescription)")
        }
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
            let record: [String: Any] = [
                "requestId": "r", "timestamp": 1_791_024_000_000,
                "usageStatus": "reported", "totalTokens": 12, "usage": ["inputTokens": 10, "outputTokens": 2]
            ]
            var different = record; different["usage"] = ["inputTokens": 11, "outputTokens": 2]
            try write([record, different], to: file)
            #expect(throws: (any Error).self) { try OpenCodexLoader.load(file: file) }
        }
    }
}

private final class ImportCSVWaitingProtocol: URLProtocol, @unchecked Sendable {
    override static func canInit(with request: URLRequest) -> Bool { true }
    override static func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {}
    override func stopLoading() {}
}
