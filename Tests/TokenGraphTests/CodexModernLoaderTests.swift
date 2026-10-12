import Foundation
import Testing
@testable import TokenGraphCore

extension CodexLoaderTests {
    @Test(arguments: ["data", "modelo"], [false, true])
    func identidadeRepetidaRejeitaDataOuModeloDivergente(campo: String, arquivosSeparados: Bool) throws {
        try withFiles { files in
            let context = #"{"type":"turn_context","payload":{"model":"primeiro"}}"# + "\n"
            let first = context + response("r1", input: 10)
            let second = campo == "data" ? context + response("r1", input: 10, minute: 1)
                : #"{"type":"turn_context","payload":{"model":"segundo"}}"# + "\n" + response("r1", input: 10)
            try (arquivosSeparados ? first : first + second)
                .write(to: files[0], atomically: true, encoding: .utf8)
            if arquivosSeparados {
                try second.write(to: files[1], atomically: true, encoding: .utf8)
                #expect(throws: (any Error).self) {
                    try CodexLoader.loadFiles(Array(files.prefix(2)), previous: nil, stamps: stamps(files))
                }
            } else {
                #expect(throws: (any Error).self) { try CodexLoader.events(in: files[0]) }
            }
        }
    }

    @Test func preservaContextoTecnicoSemMisturarTurnosOuSomarAcumulado() throws {
        try withFiles { files in
            let context = #"{"type":"turn_context","payload":{"model":"selecionado","effort":"high","#
                + #""root_turn_id":"raiz","turn_id":"turno","cwd":"segredo-local"}}"# + "\n"
            let next = #"{"type":"turn_context","payload":{"model":"seguinte"}}"# + "\n"
            try (context + response("r1", input: 10, cumulative: 1000) + next
                 + response("r2", input: 20)).write(to: files[0], atomically: true, encoding: .utf8)
            let events = try CodexLoader.events(in: files[0])
            #expect(events.map(\.total) == [12, 22])
            let raw = try #require(events.first?.metadata?.rawUsageJSON)
            let object = try #require(JSONValue.object(JSONValue.parse(Data(raw.utf8))))
            let record = try #require(JSONValue.object(object["recordMetadata"]))
            #expect(record["effort"] as? String == "high")
            #expect(record["root_turn_id"] as? String == "raiz")
            #expect(record["timestamp"] as? String == "2026-09-01T12:00:00Z")
            #expect(JSONValue.object(record["thread_token_usage"])?["total_tokens"] as? Int == 1000)
            #expect(events.first?.metadata?.turnID == "turno")
            #expect(!raw.contains("segredo-local"))
            let later = try #require(events.last?.metadata?.rawUsageJSON)
            #expect(!later.contains("high"))
            #expect(!later.contains("raiz"))
        }
    }

    private func response(_ id: String, input: Int, output: Int = 2, cached: Int = 3,
                          cumulative: Int? = nil, minute: Int = 0) -> String {
        let total = input + output
        let accumulated = cumulative.map {
            ",\"thread_token_usage\":{\"input_tokens\":\($0 - output),\"cached_input_tokens\":\(cached),"
                + "\"output_tokens\":\(output),\"total_tokens\":\($0)}"
        } ?? ""
        return """
        {"timestamp":"2026-09-01T12:0\(minute):00Z","type":"token_usage_record","payload":{"response_id":"\(id)",\
        "usage":{"input_tokens":\(input),"cached_input_tokens":\(cached),"cache_write_input_tokens":1,\
        "output_tokens":\(output),"reasoning_output_tokens":1,"total_tokens":\(total)}\(accumulated)}}

        """
    }

    @Test func formatoNovoUsaRespostaSemSomarCacheOuReasoning() throws {
        try withFiles { files in
            let context = #"{"type":"turn_context","payload":{"model":"modelo-novo"}}"# + "\n"
            try (context + response("r1", input: 10, cumulative: 1000))
                .write(to: files[0], atomically: true, encoding: .utf8)
            let events = try CodexLoader.events(in: files[0])
            #expect(events.count == 1)
            #expect(events.first?.input == 10)
            #expect(events.first?.output == 2)
            #expect(events.first?.cache == 3)
            #expect(events.first?.total == 12)
            #expect(events.first?.model == "modelo-novo")
            #expect(events.first?.metadata?.cacheWriteTokens == 1)
            #expect(events.first?.metadata?.reasoningTokens == 1)
        }
    }

    @Test func formatosMistosPreservamParcelaLegadaSemDuplicarResposta() throws {
        try withFiles { files in
            for reversed in [false, true] {
                let modern = response("r1", input: 10, output: 0, cached: 0, cumulative: 30)
                let legacy = record(total: 30)
                let mixed = reversed ? legacy + modern : modern + legacy
                try (mixed + record(total: 50)).write(to: files[0], atomically: true, encoding: .utf8)
                let events = try CodexLoader.events(in: files[0])
                #expect(events.reduce(0) { $0 + $1.total } == 50)
                #expect(events.filter { $0.total == 10 }.count == 1)
                #expect(events.filter { $0.total == 20 }.count == 2)
            }
        }
    }

    @Test func respostaRepetidaRetomadaEModeloNovo() throws {
        try withFiles { files in
            let first = response("r1", input: 10, output: 0, cached: 0, cumulative: 10)
            let context = #"{"type":"turn_context","payload":{"model":"modelo-retomado"}}"# + "\n"
            try (first + record(total: 10) + first + context
                 + response("r2", input: 5, output: 0, cached: 0, cumulative: 15, minute: 1)
                 + record(total: 15)).write(to: files[0], atomically: true, encoding: .utf8)
            let events = try CodexLoader.events(in: files[0])
            #expect(events.map(\.total) == [10, 5])
            #expect(events.allSatisfy { $0.model == "modelo-retomado" })
        }
    }

    @Test func formatoNovoRejeitaContadorNegativo() throws {
        try withFiles { files in
            try response("r1", input: 10).replacingOccurrences(of: "\"reasoning_output_tokens\":1",
                                                            with: "\"reasoning_output_tokens\":-1")
                .write(to: files[0], atomically: true, encoding: .utf8)
            #expect(throws: (any Error).self) { try CodexLoader.events(in: files[0]) }
        }
    }
}

extension CodexLoaderTests {
    @Test func espelhoModernoDeduplicaERecuperaDonoRemovido() throws {
        try withFiles { files in
            let mirrored = response("mesma-resposta", input: 10, output: 0, cached: 0, cumulative: 10)
            try mirrored.write(to: files[0], atomically: true, encoding: .utf8)
            try mirrored.write(to: files[1], atomically: true, encoding: .utf8)
            let fileStamps = try stamps(files)
            let first = try CodexLoader.loadFiles(files, previous: nil, stamps: fileStamps)
            #expect(first.events.map(\.total) == [10])
            #expect(first.modernFiles == Set(files.prefix(2).map(\.path)))
            #expect(first.fileRanges[files[1].path] == 1..<1)
            let snapshot = UsageSnapshot(savedAt: Date(), stamps: fileStamps, events: first.events,
                                         fileRanges: first.fileRanges, codexModernFiles: first.modernFiles)
            try FileManager.default.removeItem(at: files[0])
            let remaining = Array(files.dropFirst())
            var parsed: [String] = []
            let updated = try CodexLoader.loadFiles(remaining, previous: snapshot, stamps: stamps(remaining)) { file in
                parsed.append(file.lastPathComponent)
                return try CodexLoader.events(in: file)
            }
            #expect(parsed == ["b.jsonl"])
            #expect(updated.events.map(\.total) == [10])
            #expect(updated.fileRanges[files[1].path] == 0..<1)
            #expect(updated.modernFiles == Set([files[1].path]))
        }
    }

    @Test func modernosSemNotificacaoIntermediariaDeduzemTodoCoberto() throws {
        try withFiles { files in
            try (response("r1", input: 10, output: 0, cached: 0, cumulative: 10)
                 + response("r2", input: 20, output: 0, cached: 0, cumulative: 30)
                 + record(total: 50)).write(to: files[0], atomically: true, encoding: .utf8)
            let events = try CodexLoader.events(in: files[0])
            #expect(events.map(\.total) == [10, 20, 20])
        }
    }

    @Test func formatoNovoIncompletoNaoViraAusenciaDeUso() throws {
        try withFiles { files in
            try response("r1", input: 10).replacingOccurrences(of: "\"response_id\":\"r1\",", with: "")
                .write(to: files[0], atomically: true, encoding: .utf8)
            #expect(throws: (any Error).self) { try CodexLoader.events(in: files[0]) }
        }
    }
}

extension CodexLoaderTests {
    @Test func raizCustomizadaArquivoEPastaNaoDuplicamMesmoRollout() throws {
        try withFiles { files in
            try response("custom", input: 10, output: 0, cached: 0)
                .write(to: files[0], atomically: true, encoding: .utf8)
            let result = try CodexLoader.load(previous: nil, stamps: stamps(files), force: true,
                                              roots: [files[0], files[0].deletingLastPathComponent()])
            #expect(result.events.map(\.total).sorted() == [10, 20])
            #expect(result.modernFiles == Set([files[0].path]))
        }
    }

    @Test func respostaZeroNaoImpedeMesmoIDComUsoFinal() throws {
        try withFiles { files in
            try (response("r1", input: 0, output: 0, cached: 0)
                 + response("r1", input: 10, output: 0, cached: 0))
                .write(to: files[0], atomically: true, encoding: .utf8)
            #expect(try CodexLoader.events(in: files[0]).map(\.total) == [10])
        }
    }
}

extension CodexLoaderTests {
    @Test func respostaRepetidaComContadoresDiferentesExplicitaFalha() throws {
        try withFiles { files in
            try (response("r1", input: 10, output: 0, cached: 0)
                 + response("r1", input: 20, output: 0, cached: 0))
                .write(to: files[0], atomically: true, encoding: .utf8)
            #expect(throws: (any Error).self) { try CodexLoader.events(in: files[0]) }
        }
    }
}

extension CodexLoaderTests {
    @Test func modernosEstaveisReusamCacheInclusiveEspelhoSemEventos() throws {
        try withFiles { files in
            let mirrored = response("r1", input: 10, output: 0, cached: 0)
            try mirrored.write(to: files[0], atomically: true, encoding: .utf8)
            try mirrored.write(to: files[1], atomically: true, encoding: .utf8)
            let fileStamps = try stamps(files)
            let first = try CodexLoader.loadFiles(files, previous: nil, stamps: fileStamps)
            let snapshot = UsageSnapshot(savedAt: Date(), stamps: fileStamps, events: first.events,
                                         fileRanges: first.fileRanges, codexModernFiles: first.modernFiles)
            var parsed: [String] = []
            let cached = try CodexLoader.loadFiles(files, previous: snapshot, stamps: fileStamps) { file in
                parsed.append(file.lastPathComponent)
                return try CodexLoader.events(in: file)
            }
            #expect(parsed.isEmpty)
            #expect(cached.events == first.events)
            #expect(cached.fileRanges == first.fileRanges)
            #expect(cached.modernFiles == first.modernFiles)
            #expect(snapshot.hasValidFileRanges)
        }
    }

    @Test func modernoQueSoCresceNaoForcaReleituraDosIrmaos() throws {
        try withFiles { files in
            let mirrored = response("r1", input: 10, output: 0, cached: 0)
            try mirrored.write(to: files[0], atomically: true, encoding: .utf8)
            try mirrored.write(to: files[1], atomically: true, encoding: .utf8)
            try record(total: 7).write(to: files[2], atomically: true, encoding: .utf8)
            let fileStamps = try stamps(files)
            let first = try CodexLoader.loadFiles(files, previous: nil, stamps: fileStamps)
            let snapshot = UsageSnapshot(savedAt: Date(), stamps: fileStamps, events: first.events,
                                         fileRanges: first.fileRanges, codexModernFiles: first.modernFiles)
            try (mirrored + response("r2", input: 5, output: 0, cached: 0))
                .write(to: files[0], atomically: true, encoding: .utf8)
            var parsed: [String] = []
            let updated = try CodexLoader.loadFiles(files, previous: snapshot, stamps: stamps(files)) { file in
                parsed.append(file.lastPathComponent)
                return try CodexLoader.events(in: file)
            }
            #expect(parsed == ["a.jsonl"])
            // Igual a uma leitura completa, sem reaproveitar nada.
            let full = try CodexLoader.loadFiles(files, previous: nil, stamps: stamps(files))
            #expect(updated.events == full.events)
            #expect(updated.fileRanges == full.fileRanges)
            #expect(updated.modernFiles == full.modernFiles)
        }
    }

    @Test func modernoQueDeixaDeTerUmIdDevolveOEventoAoIrmao() throws {
        try withFiles { files in
            let mirrored = response("r1", input: 10, output: 0, cached: 0)
            try mirrored.write(to: files[0], atomically: true, encoding: .utf8)
            try mirrored.write(to: files[1], atomically: true, encoding: .utf8)
            let fileStamps = try stamps(Array(files.prefix(2)))
            let first = try CodexLoader.loadFiles(Array(files.prefix(2)), previous: nil, stamps: fileStamps)
            let snapshot = UsageSnapshot(savedAt: Date(), stamps: fileStamps, events: first.events,
                                         fileRanges: first.fileRanges, codexModernFiles: first.modernFiles)
            #expect(first.events.map(\.total) == [10])
            try response("r2", input: 5, output: 0, cached: 0).write(to: files[0], atomically: true, encoding: .utf8)
            let next = Array(files.prefix(2))
            let updated = try CodexLoader.loadFiles(next, previous: snapshot, stamps: stamps(next))
            let full = try CodexLoader.loadFiles(next, previous: nil, stamps: stamps(next))
            #expect(updated.events.map(\.total) == [5, 10])
            #expect(updated.events == full.events)
            #expect(updated.fileRanges == full.fileRanges)
        }
    }

    @Test func modernoAlteradoReleIrmaosMasPreservaLegado() throws {
        try withFiles { files in
            let mirrored = response("r1", input: 10, output: 0, cached: 0)
            try mirrored.write(to: files[0], atomically: true, encoding: .utf8)
            try mirrored.write(to: files[1], atomically: true, encoding: .utf8)
            try record(total: 7).write(to: files[2], atomically: true, encoding: .utf8)
            let fileStamps = try stamps(files)
            let first = try CodexLoader.loadFiles(files, previous: nil, stamps: fileStamps)
            let snapshot = UsageSnapshot(savedAt: Date(), stamps: fileStamps, events: first.events,
                                         fileRanges: first.fileRanges, codexModernFiles: first.modernFiles)
            try (mirrored + response("r2", input: 5, output: 0, cached: 0))
                .write(to: files[0], atomically: true, encoding: .utf8)
            var parsed: [String] = []
            let updated = try CodexLoader.loadFiles(files, previous: snapshot, stamps: stamps(files)) { file in
                parsed.append(file.lastPathComponent)
                return try CodexLoader.events(in: file)
            }
            #expect(parsed == ["a.jsonl"])
            #expect(updated.events.map(\.total) == [10, 5, 7])
            #expect(updated.modernFiles == first.modernFiles)
        }
    }

    @Test func espelhoNovoAntesDoDonoDeduplicaContraCacheERecuperaAposRemocao() throws {
        try withFiles { files in
            let originalFiles = Array(files.dropFirst())
            let mirrored = response("r1", input: 10, output: 0, cached: 0)
            try mirrored.write(to: files[1], atomically: true, encoding: .utf8)
            let initialStamps = try stamps(originalFiles)
            let first = try CodexLoader.loadFiles(originalFiles, previous: nil, stamps: initialStamps)
            let snapshot = UsageSnapshot(savedAt: Date(), stamps: initialStamps, events: first.events,
                                         fileRanges: first.fileRanges, codexModernFiles: first.modernFiles)
            try mirrored.write(to: files[0], atomically: true, encoding: .utf8)
            let nextStamps = try stamps(files)
            var parsed: [String] = []
            let next = try CodexLoader.loadFiles(files, previous: snapshot, stamps: nextStamps) { file in
                parsed.append(file.lastPathComponent)
                return try CodexLoader.events(in: file)
            }
            #expect(parsed == ["a.jsonl"])
            #expect(next.events.map(\.total) == [10])
            #expect(next.fileRanges[files[0].path] == 0..<1)
            #expect(next.fileRanges[files[1].path] == 1..<1)
            #expect(next.modernFiles == Set(files.prefix(2).map(\.path)))
            let nextSnapshot = UsageSnapshot(savedAt: Date(), stamps: nextStamps, events: next.events,
                                             fileRanges: next.fileRanges, codexModernFiles: next.modernFiles)
            try FileManager.default.removeItem(at: files[0])
            let restored = try CodexLoader.loadFiles(originalFiles, previous: nextSnapshot,
                                                     stamps: stamps(originalFiles))
            #expect(restored.events.map(\.total) == [10])
            #expect(restored.fileRanges[files[1].path] == 0..<1)
        }
    }

    @Test func espelhoNovoDivergenteFalhaContraRespostaCacheada() throws {
        try withFiles { files in
            try response("r1", input: 10, output: 0, cached: 0)
                .write(to: files[0], atomically: true, encoding: .utf8)
            let originalFiles = [files[0]]
            let initialStamps = try stamps(originalFiles)
            let first = try CodexLoader.loadFiles(originalFiles, previous: nil, stamps: initialStamps)
            let snapshot = UsageSnapshot(savedAt: Date(), stamps: initialStamps, events: first.events,
                                         fileRanges: first.fileRanges, codexModernFiles: first.modernFiles)
            try response("r1", input: 11, output: 0, cached: 0)
                .write(to: files[1], atomically: true, encoding: .utf8)
            #expect(throws: (any Error).self) {
                try CodexLoader.loadFiles(Array(files.prefix(2)), previous: snapshot,
                                          stamps: stamps(Array(files.prefix(2))))
            }
        }
    }
}
