import Foundation
import Testing
@testable import TokenGraphCore

struct LoaderIntegrityTests {
    private let fallback = Date(timeIntervalSince1970: 1_700_000_000)

    @Test func datasAbsurdasNaoEntramNosGraficos() throws {
        for value: Any in [1e30, Double.infinity, Double.nan, Int.max, Date(timeIntervalSince1970: 1e30)] {
            #expect(JSONValue.date(value) == nil)
        }
        #expect(DatabaseUsage.date("1e30") == nil)
        #expect(JSONValue.date(1_700_000_000) == fallback)
        #expect(JSONValue.date(1_700_000_000_000.0) == fallback)
        #expect(JSONValue.date(fallback) == fallback)
        #expect(JSONValue.date("2023-11-14T22:13:20Z") == fallback)
        #expect(throws: LoaderError.self) {
            try OpenCodeLoader.event([
                "role": "assistant", "time": ["created": 1e30],
                "tokens": ["input": 100, "output": 20]
            ])
        }
    }

    private func withFile(_ data: Data, extension suffix: String = "jsonl", _ body: (URL) throws -> Void) throws {
        let file = FileManager.default.temporaryDirectory
            .appendingPathComponent("tokengraph-integridade-\(UUID().uuidString).\(suffix)")
        try data.write(to: file)
        defer {
            do { try FileManager.default.removeItem(at: file) } catch { Issue.record(error) }
        }
        try body(file)
    }

    @Test func linhasVaziasCRLFEUltimaSemQuebra() throws {
        try withFile(Data(" \r\n  {\"input\":1} \r\n\n{\"output\":2}".utf8)) { file in
            var lines: [String] = []
            try FileWalker.forEachJSONL(in: file) { lines.append($0) }
            #expect(lines == ["{\"input\":1}", "{\"output\":2}"])
        }
        try withFile(Data()) { file in
            try FileWalker.forEachJSONL(in: file) { _ in Issue.record("Arquivo vazio emitiu linha") }
        }
    }

    /// Ferramenta encerrada no meio da gravacao (ou leitura durante a gravacao) deixa a ultima linha
    /// incompleta: ela fica de fora e o resto do arquivo entra. Linha incompleta no meio continua falhando.
    @Test func ultimaLinhaIncompletaNaoDerrubaALeitura() throws {
        let parse: (String) throws -> Void = { _ = try JSONSerialization.jsonObject(with: Data($0.utf8)) }
        try withFile(Data("{\"usage\":1}\n{\"usage\":2}\n{\"usage\":{\"input_tok".utf8)) { file in
            var lines = 0
            try FileWalker.forEachJSONL(in: file) { try parse($0); lines += 1 }
            #expect(lines == 2)
        }
        try withFile(Data("{\"usage\":{\"input_tok\n{\"usage\":2}\n".utf8)) { file in
            #expect(throws: (any Error).self) { try FileWalker.forEachJSONL(in: file, parse) }
        }
        // Erro que nao e de JSON na ultima linha continua subindo.
        try withFile(Data("{\"usage\":1}".utf8)) { file in
            #expect(throws: LoaderError.self) {
                try FileWalker.forEachJSONL(in: file) { _ in throw LoaderError.message("valor invalido") }
            }
        }
    }

    /// Leitores que tinham parse proprio (Copilot, Zcode, OpenCodex) tambem toleram so a ultima linha.
    @Test func leitoresComParseProprioToleramUltimaLinhaIncompleta() throws {
        try withFile(Data("{\"type\":\"sess".utf8)) { file in
            var warnings: [String] = []
            let copilot = try CopilotLoader.readShutdowns(file, warnings: &warnings)
            let zcode = try ZcodeLoader.entries(in: file)
            let opencodex = try OpenCodexLoader.load(file: file)
            #expect(copilot.isEmpty)
            #expect(zcode.isEmpty)
            #expect(opencodex.isEmpty)
        }
        try withFile(Data("{\"type\":\"sess\n{}\n".utf8)) { file in
            var warnings: [String] = []
            #expect(throws: (any Error).self) { try CopilotLoader.readShutdowns(file, warnings: &warnings) }
            #expect(throws: (any Error).self) { try ZcodeLoader.entries(in: file) }
            #expect(throws: (any Error).self) { try OpenCodexLoader.load(file: file) }
        }
    }

    /// Ponta a ponta no leitor do Claude: a sessao com linha final truncada nao zera as outras.
    @Test func claudeComSessaoTruncadaImportaAsDemais() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let projeto = root.appendingPathComponent("p")
        try FileManager.default.createDirectory(at: projeto, withIntermediateDirectories: true)
        let linha = """
            {"type":"assistant","timestamp":"2026-11-01T10:00:00.000Z","sessionId":"s1","message":{"id":"msg_ok",\
            "model":"claude-opus-5-5","usage":{"input_tokens":10,"output_tokens":5}}}
            """
        try Data((linha + "\n").utf8).write(to: projeto.appendingPathComponent("a.jsonl"))
        try Data("{\"type\":\"assistant\",\"message\":{\"id\":\"msg_x\",\"usage\":{\"input_tok".utf8)
            .write(to: projeto.appendingPathComponent("b.jsonl"))
        let events = try ClaudeLoader.load(roots: [root])
        #expect(events.map(\.total) == [15])
    }

    @Test func filtroPorBytesDescartaLinhaSemOTrechoAntesDeMontarATexto() throws {
        // A linha do meio tem UTF-8 invalido e nao traz o trecho: e descartada sem erro; as demais passam.
        var data = Data("{\"usage\":1}\n".utf8)
        data.append(contentsOf: [0xFF, 0xFE, 0x0A])
        data.append(Data("  {\"x\":0}\r\n{\"usage\":2}".utf8))
        try withFile(data) { file in
            var lines: [String] = []
            try FileWalker.forEachJSONL(in: file, requiring: [Data("\"usage\"".utf8)]) { lines.append($0) }
            #expect(lines == ["{\"usage\":1}", "{\"usage\":2}"])
        }
    }

    @Test func linhaEUtf8AtravessamBlocos() throws {
        let line = String(repeating: "a", count: 256 * 1024 - 1) + "\u{00e9}"
        try withFile(Data((line + "\nfim").utf8)) { file in
            var lines: [String] = []
            try FileWalker.forEachJSONL(in: file, maxBytes: line.utf8.count) { lines.append($0) }
            #expect(lines == [line, "fim"])
        }
    }

    @Test func registroValidoAcimaDeDoisMB() throws {
        let padding = String(repeating: "a", count: 3 * 1024 * 1024)
        let text = "{\"timestamp\":\"2026-09-01T12:00:00Z\",\"input_tokens\":17,\"padding\":\"\(padding)\"}\n"
        try withFile(Data(text.utf8)) { file in
            var events: [TokenEvent] = []
            try ExtraJSONLLoader.collect(file: file, tool: .omp, into: &events)
            #expect(events.count == 1)
            #expect(events.first?.input == 17)
        }
    }

    @Test func limiteExatoComESemQuebra() throws {
        for ending in ["", "\n"] {
            try withFile(Data(("1234" + ending).utf8)) { file in
                var lines: [String] = []
                try FileWalker.forEachJSONL(in: file, maxBytes: 4) { lines.append($0) }
                #expect(lines == ["1234"])
            }
        }
    }

    @Test func linhaLongaFalhaSemDescartar() throws {
        for ending in ["", "\nvalida\n"] {
            try withFile(Data(("ok\n12345" + ending).utf8)) { file in
                var lines: [String] = []
                do {
                    try FileWalker.forEachJSONL(in: file, maxBytes: 4) { lines.append($0) }
                    Issue.record("Linha longa deveria falhar")
                } catch FileWalker.JSONLError.lineTooLong(let url, let line, let limit) {
                    #expect(url == file)
                    #expect(line == 2)
                    #expect(limit == 4)
                }
                #expect(lines == ["ok"])
            }
        }
    }

    @Test func arquivoGiganteSemQuebraFalhaNoLimite() throws {
        try withFile(Data()) { file in
            let handle = try FileHandle(forWritingTo: file)
            try handle.truncate(atOffset: 1_000_000_000)
            try handle.close()
            #expect(throws: FileWalker.JSONLError.self) {
                try FileWalker.forEachJSONL(in: file) { _ in Issue.record("Linha gigante foi emitida") }
            }
        }
    }

    @Test func utf8InvalidoPropagaLinha() throws {
        try withFile(Data([0x0A, 0xFF, 0x0A])) { file in
            do {
                try FileWalker.forEachJSONL(in: file) { _ in Issue.record("UTF-8 invalido foi emitido") }
                Issue.record("UTF-8 invalido deveria falhar")
            } catch FileWalker.JSONLError.invalidUTF8(let url, let line) {
                #expect(url == file)
                #expect(line == 2)
            }
        }
    }

    @Test func aberturaLeituraELimiteInvalidosPropagam() throws {
        let missing = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        #expect(throws: (any Error).self) {
            try FileWalker.forEachJSONL(in: missing) { _ in }
        }
        #expect(throws: (any Error).self) {
            try FileWalker.forEachJSONL(in: FileManager.default.temporaryDirectory) { _ in }
        }
        for limit in [0, -1, Int.min] {
            #expect(throws: FileWalker.JSONLError.self) {
                try FileWalker.forEachJSONL(in: missing, maxBytes: limit) { _ in }
            }
        }
    }

    @Test func erroDoConsumidorPropaga() throws {
        enum Falha: Error { case esperada }
        try withFile(Data("primeira\nsegunda".utf8)) { file in
            var count = 0
            #expect(throws: Falha.self) {
                try FileWalker.forEachJSONL(in: file) { _ in
                    count += 1
                    throw Falha.esperada
                }
            }
            #expect(count == 1)
        }
    }

}

extension LoaderIntegrityTests {
    @Test func todosItensApos4000SaoColetados() {
        let items = (1...4_123).map { ["input_tokens": $0] }
        for value: Any in [items, ["messages": items]] {
            let events = ExtraJSONLLoader.eventosParaTeste(value, tool: .omp, fallback: fallback)
            #expect(events.count == 4_123)
            #expect(events.first?.input == 1)
            #expect(events.last?.input == 4_123)
        }
    }

    @Test func arraysEContainersAninhadosPreservamOrdem() {
        let value: [Any] = [
            [["messages": [["input_tokens": 11]]]],
            ["history": ["turns": [["message": ["input_tokens": 22]]]]],
            ["entries": [["items": [["output_tokens": 33]]]]]
        ]
        let events = ExtraJSONLLoader.eventosParaTeste(value, tool: .omp, fallback: fallback)
        #expect(events.map(\.total) == [11, 22, 33])
    }

    @Test func mensagemComUsoNaoDuplicaEvento() {
        let value: [String: Any] = ["message": ["usage": ["input_tokens": 12]]]
        let events = ExtraJSONLLoader.eventosParaTeste(value, tool: .omp, fallback: fallback)
        #expect(events.count == 1)
        #expect(events.first?.input == 12)
    }

    @Test func arquivosSemDataNaoTransformamMtimeEmConsumo() throws {
        for suffix in ["json", "jsonl"] {
            let item = "{\"input_tokens\":7}"
            let text = suffix == "json" ? "[\(item),\(item)]" : "\(item)\n\(item)"
            try withFile(Data(text.utf8), extension: suffix) { file in
                try FileManager.default.setAttributes([.modificationDate: fallback], ofItemAtPath: file.path)
                var events: [TokenEvent] = []
                var undated = 0
                #expect(throws: (any Error).self) {
                    try ExtraJSONLLoader.collect(file: file, tool: .omp, into: &events, onUndated: { undated += 1 })
                }
                #expect(events.isEmpty)
                #expect(undated == 1)
            }
        }
    }

    @Test func jsonInvalidoPropaga() throws {
        for suffix in ["json", "jsonl"] {
            try withFile(Data("{invalido}\n".utf8), extension: suffix) { file in
                var events: [TokenEvent] = []
                do {
                    try ExtraJSONLLoader.collect(file: file, tool: .omp, into: &events)
                    Issue.record("JSON invalido deveria falhar")
                } catch let error as ExtraJSONLLoader.FileError {
                    #expect(error.file == file)
                    #expect(error.localizedDescription.contains(file.path))
                    #expect(!error.localizedDescription.contains("{invalido}"))
                    #expect((error.underlying as NSError).code == 3840)
                }
                #expect(events.isEmpty)
            }
        }
    }

    @Test func filtroExcluiConfiguracoesEPreservaFontes() {
        let root = URL(fileURLWithPath: "/sintetico")
        for path in ["argv.json", "config.json", "settings.json", "mcp-config.json",
                     "installed-plugins/exemplo/event.json", "marketplace-cache/exemplo/events.jsonl",
                     "pkg/schemas/events.json", "mcp-oauth-config/id.json",
                     "zai/config/skills/dev-browser/tsconfig.json", "zai/config/plugins/event.json",
                     "zai/config/todos/id.json", "zai/tweakcc/config.json"] {
            #expect(!ExtraJSONLLoader.isUsageFile(root.appendingPathComponent(path), in: root))
        }
        for path in ["session-state/id/events.jsonl", "zai/config/projects/projeto/id.jsonl",
                     "zai/config/history.jsonl", "sessions/id.json", "usage.json", "events.jsonl"] {
            #expect(ExtraJSONLLoader.isUsageFile(root.appendingPathComponent(path), in: root))
        }
    }

    @Test func erroDeLeituraIncluiArquivo() {
        let missing = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        var events: [TokenEvent] = []
        do {
            try ExtraJSONLLoader.collect(file: missing, tool: .omp, into: &events)
            Issue.record("Arquivo ausente deveria falhar")
        } catch {
            #expect(error.localizedDescription.contains(missing.path))
        }
    }

    @Test func conversaoNumericaRespeitaLimites() {
        for value: Any in [Double.nan, Double.infinity, -Double.infinity, Double.greatestFiniteMagnitude,
                           Double(Int.max), Double(Int.min).nextDown, NSNumber(value: UInt64.max)] {
            #expect(JSONValue.int(value) == nil)
        }
        #expect(JSONValue.int(Int.max) == Int.max)
        #expect(JSONValue.int(Int.min) == Int.min)
        #expect(JSONValue.int(NSNumber(value: Int.max)) == Int.max)
        #expect(JSONValue.int(Double(Int.min)) == Int.min)
        #expect(JSONValue.int(12.9) == nil)
        #expect(JSONValue.int(-12.9) == nil)
        #expect(JSONValue.int("1,234") == 1234)
        #expect(JSONValue.int("9223372036854775808") == nil)
        #expect(JSONValue.int(NSNull()) == nil)
    }

    @Test func datasNaoFinitasSaoRejeitadas() {
        for value: Any in [Double.nan, Double.infinity, -Double.infinity,
                           NSNumber(value: Double.nan), NSNumber(value: Double.infinity),
                           NSNumber(value: -Double.infinity)] {
            #expect(JSONValue.date(value) == nil)
        }
        #expect(JSONValue.date(1_700_000_000.0) == fallback)
        #expect(JSONValue.date(NSNumber(value: 1_700_000_000_000.0)) == fallback)
    }

    @Test func cacheExclusivoIntegraInputSemDuplicarTotal() throws {
        for keys in [("input", "output", "cacheRead", "cacheWrite"),
                     ("input_tokens", "output_tokens", "cache_read_input_tokens", "cache_creation_input_tokens")] {
            for explicitTotal in [false, true] {
                var usage = [keys.0: 100, keys.1: 20, keys.2: 300, keys.3: 40]
                if explicitTotal { usage["totalTokens"] = 460 }
                let event = try #require(TokenExtractor.event(
                    tool: .omp, object: ["usage": usage, "timestamp": fallback]
                ))
                #expect(event.input == 440)
                #expect(event.output == 20)
                #expect(event.cache == 340)
                #expect(event.total == 460)
                #expect(event.date == fallback)
            }
        }
    }

    @Test func cacheExclusivoParcialEAliasesNaoDuplicam() throws {
        for key in ["cacheRead", "cacheWrite", "cache_read_input_tokens", "cache_creation_input_tokens"] {
            let event = try #require(TokenExtractor.event(tool: .omp,
                object: ["usage": ["input": 10, "output": 2, key: 30]], fallbackDate: fallback))
            #expect(event.input == 40)
            #expect(event.cache == 30)
            #expect(event.total == 42)
        }
        let usage = ["input": 10, "output": 2, "cacheRead": 30, "cache_read_input_tokens": 30,
                     "cacheWrite": 4, "cache_creation_input_tokens": 4]
        let event = try #require(TokenExtractor.event(tool: .omp, object: ["usage": usage], fallbackDate: fallback))
        #expect(event.input == 44)
        #expect(event.cache == 34)
        #expect(event.total == 46)
    }

    @Test func cacheInclusivoNaoAumentaInputOuTotal() throws {
        let usages: [[String: Any]] = [
            ["input": 100, "output": 20, "cached": 30],
            ["input_tokens": 100, "output_tokens": 20, "cached_tokens": 30],
            ["prompt_tokens": 100, "completion_tokens": 20, "prompt_tokens_details": ["cached_tokens": 30]],
            ["input_tokens": 100, "output_tokens": 20, "input_tokens_details": ["cached_tokens": 30]],
            ["promptTokenCount": 100, "candidatesTokenCount": 20, "cachedContentTokenCount": 30]
        ]
        for usage in usages {
            for explicitTotal in [false, true] {
                var values = usage
                if explicitTotal { values["total_tokens"] = 120 }
                let event = try #require(TokenExtractor.event(tool: .omp,
                    object: ["usage": values], fallbackDate: fallback))
                #expect(event.input == 100)
                #expect(event.output == 20)
                #expect(event.cache == 30)
                #expect(event.total == 120)
            }
        }
    }

    @Test func cacheNaoInventaDataNemSubstituiTotalExplicito() throws {
        let usage = ["input": 10, "output": 2, "cacheRead": 30, "totalTokens": 50]
        #expect(TokenExtractor.event(tool: .omp, object: ["usage": usage]) == nil)
        let event = try #require(TokenExtractor.event(tool: .omp, object: ["usage": usage], fallbackDate: fallback))
        #expect(event.total == 50)
        #expect(event.input == 40)
    }

    @Test func cacheExclusivoNaoEstoura() {
        for usage in [["input": 1, "cacheRead": Int.max],
                      ["input": 0, "cacheRead": Int.max, "cacheWrite": 1]] {
            #expect(TokenExtractor.event(tool: .omp, object: ["usage": usage], fallbackDate: fallback) == nil)
        }
    }

    @Test func somaInferidaNaoEstoura() {
        let object: [String: Any] = ["input_tokens": Int.max, "output_tokens": 1]
        #expect(TokenExtractor.event(tool: .omp, object: object, fallbackDate: fallback) == nil)
    }
}
