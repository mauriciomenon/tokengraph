import Foundation
import Testing
@testable import TokenGraphCore

struct CodexLoaderTests {
    private func withFiles(_ body: ([URL]) throws -> Void) throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer {
            do { try FileManager.default.removeItem(at: folder) } catch { Issue.record(error) }
        }
        let files = ["a.jsonl", "b.jsonl", "empty.jsonl"].map { folder.appendingPathComponent($0) }
        try record(total: 10).write(to: files[0], atomically: true, encoding: .utf8)
        try record(total: 20).write(to: files[1], atomically: true, encoding: .utf8)
        try "".write(to: files[2], atomically: true, encoding: .utf8)
        try body(files)
    }

    private func record(total: Int) -> String {
        """
        {"timestamp":"2026-09-01T12:00:00Z","type":"event_msg","payload":{"type":"token_count",\
        "info":{"total_token_usage":{"input_tokens":\(total),"output_tokens":0,"total_tokens":\(total)}}}}

        """
    }

    private func stamps(_ files: [URL]) throws -> [String: FileStamp] {
        try Dictionary(uniqueKeysWithValues: files.map { ($0.path, try #require(UsageCache.stamp(for: $0))) })
    }

    @Test func cachePorArquivoReleSomenteSessaoAlterada() throws {
        try withFiles { files in
            let initialStamps = try stamps(files)
            let first = try CodexLoader.loadFiles(files, previous: nil, stamps: initialStamps)
            let previous = UsageSnapshot(savedAt: Date(), stamps: initialStamps, events: first.events,
                                         fileRanges: first.fileRanges)
            var parsed: [String] = []
            let cached = try CodexLoader.loadFiles(files, previous: previous, stamps: initialStamps) { file in
                parsed.append(file.lastPathComponent)
                return try CodexLoader.events(in: file)
            }
            #expect(parsed.isEmpty)
            #expect(cached.events == first.events)
            #expect(cached.fileRanges[files[2].path] == 2..<2)

            try (record(total: 20) + record(total: 35)).write(to: files[1], atomically: true, encoding: .utf8)
            let updatedStamps = try stamps(files)
            let updated = try CodexLoader.loadFiles(files, previous: previous, stamps: updatedStamps) { file in
                parsed.append(file.lastPathComponent)
                return try CodexLoader.events(in: file)
            }
            let complete = try CodexLoader.loadFiles(files, previous: nil, stamps: updatedStamps)
            #expect(parsed == ["b.jsonl"])
            #expect(updated.events == complete.events)
            #expect(updated.events.map(\.total) == [10, 20, 15])
            #expect(updated.fileRanges[files[2].path] == 3..<3)
        }
    }

    @Test func indiceAbsolutoRemocaoENovoArquivo() throws {
        try withFiles { files in
            let initialStamps = try stamps(files)
            let first = try CodexLoader.loadFiles(files, previous: nil, stamps: initialStamps)
            let other = TokenEvent(date: Date(), tool: .claude, input: 3, output: 0, total: 3)
            let offsetRanges = first.fileRanges.mapValues { ($0.lowerBound + 1)..<($0.upperBound + 1) }
            let previous = UsageSnapshot(savedAt: Date(), stamps: initialStamps, events: [other] + first.events,
                                         fileRanges: offsetRanges)
            try FileManager.default.removeItem(at: files[0])
            let newFile = files[0].deletingLastPathComponent().appendingPathComponent("new.jsonl")
            try record(total: 30).write(to: newFile, atomically: true, encoding: .utf8)
            let remaining = Array(files.dropFirst()) + [newFile]
            var parsed: [String] = []
            let updated = try CodexLoader.loadFiles(remaining, previous: previous, stamps: stamps(remaining)) { file in
                parsed.append(file.lastPathComponent)
                return try CodexLoader.events(in: file)
            }
            #expect(parsed == ["new.jsonl"])
            #expect(updated.events.map(\.total) == [20, 30])
            #expect(updated.events.allSatisfy { $0.tool == .codex })
            #expect(updated.fileRanges[files[0].path] == nil)
            #expect(updated.fileRanges[files[1].path] == 0..<1)
        }
    }

    @Test func cacheSemIndiceReconstruiUmaVez() throws {
        try withFiles { files in
            let fileStamps = try stamps(files)
            let previous = UsageSnapshot(savedAt: Date(), stamps: fileStamps, events: [])
            var parsed = 0
            let loaded = try CodexLoader.loadFiles(files, previous: previous, stamps: fileStamps) { file in
                parsed += 1
                return try CodexLoader.events(in: file)
            }
            #expect(parsed == 3)
            #expect(loaded.events.map(\.total) == [10, 20])
            #expect(loaded.fileRanges.count == 3)
        }
    }

    @Test func sessaoAlteradaDuranteLeituraNaoPublicaCacheInconsistente() throws {
        try withFiles { files in
            let file = files[0]
            let initialStamps = try stamps([file])
            #expect(throws: (any Error).self) {
                try CodexLoader.loadFiles([file], previous: nil, stamps: initialStamps) { url in
                    let loaded = try CodexLoader.events(in: url)
                    try (record(total: 10) + record(total: 15)).write(to: url, atomically: true, encoding: .utf8)
                    return loaded
                }
            }
        }
    }

    @Test func jsonTruncadoENumerosInvalidosNaoSomemSilenciosamente() throws {
        try withFiles { files in
            try (record(total: 10) + "{\"payload\":").write(to: files[0], atomically: true, encoding: .utf8)
            #expect(throws: (any Error).self) { try CodexLoader.events(in: files[0]) }
            try record(total: -1).write(to: files[0], atomically: true, encoding: .utf8)
            #expect(throws: (any Error).self) { try CodexLoader.events(in: files[0]) }
        }
    }

    @Test func ultimoUsoZeroNaoRecontaJanelaDeContexto() throws {
        try withFiles { files in
            let reset = """
            {"timestamp":"2026-09-01T12:01:00Z","type":"event_msg","payload":{"type":"token_count",\
            "info":{"total_token_usage":{"input_tokens":0,"output_tokens":0,"total_tokens":121600},\
            "last_token_usage":{"input_tokens":0,"output_tokens":0,"total_tokens":0}}}}

            """
            try (record(total: 716701825) + reset).write(to: files[0], atomically: true, encoding: .utf8)
            let events = try CodexLoader.events(in: files[0])
            #expect(events.map(\.total) == [716701825])
        }
    }

    @Test func totalZeradoComUltimoUsoPositivoPreservaContagemDaFonte() throws {
        try withFiles { files in
            let records = """
            {"timestamp":"2026-09-01T12:01:00Z","type":"event_msg","payload":{"type":"token_count",\
            "info":{"total_token_usage":{"input_tokens":0,"output_tokens":0,"total_tokens":0},\
            "last_token_usage":{"input_tokens":0,"output_tokens":0,"total_tokens":31211}}}}
            {"timestamp":"2026-09-01T12:02:00Z","type":"event_msg","payload":{"type":"token_count",\
            "info":{"total_token_usage":{"input_tokens":72000,"output_tokens":316,"total_tokens":72316},\
            "last_token_usage":{"input_tokens":72000,"output_tokens":316,"total_tokens":72316}}}}

            """
            try records.write(to: files[0], atomically: true, encoding: .utf8)
            let events = try CodexLoader.events(in: files[0])
            #expect(events.map(\.total) == [31211, 41105])
            #expect(events.reduce(0) { $0 + $1.total } == 72316)
        }
    }

    @Test func respostaGiganteIgnoradaSemPerderContadoresSeguintes() throws {
        try withFiles { files in
            let padding = String(repeating: " ", count: 256 * 1024 - 40) + "\n"
            let response = "{\"timestamp\":\"2026-09-01T12:00:00Z\",\"type\":\"response_item\",\"payload\":{\"text\":\""
                + String(repeating: "x", count: 17 * 1024 * 1024) + "\"}}\n"
            try (padding + response + record(total: 40)).write(to: files[0], atomically: true, encoding: .utf8)
            let events = try CodexLoader.events(in: files[0])
            #expect(events.map(\.total) == [40])
            let compacted = response.replacingOccurrences(of: "\"response_item\"", with: "\"compacted\"")
            try (compacted + record(total: 50)).write(to: files[0], atomically: true, encoding: .utf8)
            #expect(try CodexLoader.events(in: files[0]).map(\.total) == [50])
        }
    }

    @Test func modeloPersisteAposRegistroGiganteDescartado() throws {
        try withFiles { files in
            let context =
                #"{"timestamp":"2026-09-01T12:00:00Z","type":"turn_context","payload":{"model":"modelo-fixture"}}"#
                + "\n"
            let body = String(repeating: "x", count: 17 * 1024 * 1024)
            for type in ["response_item", "compacted"] {
                let skipped =
                    "{\"timestamp\":\"2026-09-01T12:00:01Z\",\"type\":\"\(type)\",\"payload\":{\"text\":\"\(body)\"}}\n"
                try (context + record(total: 10) + skipped + record(total: 25))
                    .write(to: files[0], atomically: true, encoding: .utf8)
                let events = try CodexLoader.events(in: files[0])
                #expect(events.map(\.model) == ["modelo-fixture", "modelo-fixture"])
                #expect(events.map(\.total) == [10, 15])
            }
        }
    }

    @Test func rollbackUsaUltimoUsoPositivoEAtualizaBase() throws {
        try withFiles { files in
            let reset =
                #"""
                {"timestamp":"2026-09-01T12:01:00Z","type":"event_msg",\#
                "payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":40,\#
                "output_tokens":5,"total_tokens":45},"last_token_usage":{"input_tokens":7,\#
                "output_tokens":2,"total_tokens":9}}}}
                """#
                + "\n"
            let next =
                #"""
                {"timestamp":"2026-09-01T12:02:00Z","type":"event_msg",\#
                "payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":50,\#
                "output_tokens":8,"total_tokens":58}}}}
                """#
                + "\n"
            try (record(total: 100) + reset + next).write(to: files[0], atomically: true, encoding: .utf8)
            let events = try CodexLoader.events(in: files[0])
            #expect(events.map(\.total) == [100, 9, 13])
            #expect(events.map(\.input) == [100, 7, 10])
            #expect(events.map(\.output) == [0, 2, 3])
        }
    }

    @Test func quedaApenasDeCachePreservaRollbackDoBaseline() throws {
        try withFiles { files in
            // Fixa o comportamento existente: queda de cache usa LAST mesmo com TOTAL crescente.
            let records = """
            {"timestamp":"2026-09-01T12:00:00Z","type":"event_msg","payload":{"type":"token_count",\
            "info":{"total_token_usage":{"input_tokens":100,"cached_input_tokens":80,"output_tokens":10,\
            "total_tokens":110}}}}
            {"timestamp":"2026-09-01T12:01:00Z","type":"event_msg","payload":{"type":"token_count",\
            "info":{"total_token_usage":{"input_tokens":120,"cached_input_tokens":20,"output_tokens":15,\
            "total_tokens":135},"last_token_usage":{"input_tokens":7,"cached_input_tokens":3,\
            "output_tokens":2,"total_tokens":9}}}}
            {"timestamp":"2026-09-01T12:02:00Z","type":"event_msg","payload":{"type":"token_count",\
            "info":{"total_token_usage":{"input_tokens":130,"cached_input_tokens":25,"output_tokens":18,\
            "total_tokens":148}}}}

            """
            try records.write(to: files[0], atomically: true, encoding: .utf8)
            let events = try CodexLoader.events(in: files[0])
            #expect(events.map(\.total) == [110, 9, 13])
            #expect(events.map(\.input) == [100, 7, 10])
            #expect(events.map(\.output) == [10, 2, 3])
            #expect(events.map(\.cache) == [80, 3, 5])
        }
    }

    @Test func filtroExigeTipoDoEnvelopeEProtegeRegistrosDeConsumo() throws {
        let response = Data(#"{"timestamp":"2026-09-01","type":"response_item","payload":{"text":"conteudo"}}"#.utf8)
        let nested = Data(#"{"timestamp":"2026-09-01","type":"event_msg","payload":{"type":"response_item"}}"#.utf8)
        #expect(CodexLoader.isNonUsageRecord(response))
        #expect(!CodexLoader.isNonUsageRecord(nested))
        try withFiles { files in
            let oversized = record(total: 30).trimmingCharacters(in: .whitespacesAndNewlines)
                + String(repeating: " ", count: 17 * 1024 * 1024)
            try oversized.write(to: files[0], atomically: true, encoding: .utf8)
            #expect(throws: (any Error).self) { try CodexLoader.events(in: files[0]) }
        }
    }
}


extension CodexLoaderTests {
    private func record(total: Int, comTurnContext model: String?) -> String {
        let contexto = model.map {
            """
            {"timestamp":"2026-09-01T11:59:59Z","type":"turn_context","payload":{"turn_id":"t1","model":"\($0)"}}\n
            """
        } ?? ""
        return contexto
            + """
            {"timestamp":"2026-09-01T12:00:00Z","type":"event_msg","payload":{"type":"token_count",\
            "info":{"total_token_usage":{"input_tokens":\(total),"output_tokens":0,"total_tokens":\(total)}}}}\n
            """
    }

    private func pasta() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    @Test func modeloDoTurnContextChegaNosEventos() throws {
        // O modelo do Codex mora no turn_context, lido pelo loader mesmo sem
        // ser token_count.
        let folder = try pasta()
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("rollout.jsonl")
        try record(total: 100, comTurnContext: "gpt-5.6-sol")
            .write(to: file, atomically: true, encoding: .utf8)
        let events = try CodexLoader.events(in: file)
        #expect(events.count == 1)
        #expect(events.first?.model == "gpt-5.6-sol")
    }

    @Test func respostasAntesDoPrimeiroTurnContextHerdaOmodeloDaSessao() throws {
        // Sessao real: os primeiros token_count vem antes do primeiro
        // turn_context; sem o preenchimento eles saiam sem modelo e ficavam
        // fora do painel de modelos (36,5 bi de tokens no cache do usuario).
        let folder = try pasta()
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("rollout.jsonl")
        try (record(total: 100, comTurnContext: nil) + record(total: 250, comTurnContext: "gpt-6-astra"))
            .write(to: file, atomically: true, encoding: .utf8)
        let events = try CodexLoader.events(in: file)
        #expect(events.count == 2)
        #expect(events.allSatisfy { $0.model == "gpt-6-astra" })
    }
}
