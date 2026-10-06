import Foundation
import Testing
@testable import TokenGraphCore

struct DSHLoaderTests {
    private let comprimido = "KLUv/QRYrQYAEo4qIWBpmwOlGBsJTRN1DELT3NgjviFI2Ph9zJP9RYEiyCXgAYUYY0JprLnVPydCDtkrAFh"
        + "6gi8STZxIYFHooBMl6DgnQojytjOcAjpNY36U44zR74s13GucXqwuBwfj3+ZfVl6+3JPnuGWu6LYzj/KjrFC"
        + "X0waIpBIBKiHFIR0D6EAklKx8hkEnoozwdfqK7p4xwKZw2a4W4kG9N5zWw+liTjfHdr9WfpMA/QQPADjJz0k"
        + "UJ2Fzkn9UOdjYiLwL8dOI0oN3tFgH3IStSJSqSM+LSjaZa7UBFg=="

    @Test func sessaoZstdComCacheERaciocinioSemInflar() throws {
        try fixture { raiz in
            try gravar(raiz, "sessions/projeto/sessao/session.v3.jsonl.zstd", Data(base64Encoded: comprimido)!)
            let eventos = try DSHLoader.load(roots: [raiz]).events
            #expect(eventos.count == 1)
            let evento = try #require(eventos.first)
            #expect(evento.input == 150)
            #expect(evento.output == 20)
            #expect(evento.cache == 50)
            #expect(evento.total == 170)
            #expect(evento.model == "deepseek-flash")
            #expect(evento.provider == "deepseek")
            #expect(evento.date == JSONValue.date("2026-09-23T02:58:26Z"))
        }
    }

    @Test func espelhoEVersoesNaoRepetemMensagem() throws {
        try fixture { raiz in
            let cli = raiz.appendingPathComponent("cli")
            let desktop = raiz.appendingPathComponent("desktop")
            let dados = Data(base64Encoded: comprimido)!
            try gravar(cli, "sessions/projeto/sessao/session.v3.jsonl.zstd", dados)
            try gravar(cli, "sessions/projeto/sessao/session.v4.jsonl.zstd", dados)
            try gravar(desktop, "sessions/projeto/sessao/session.v3.jsonl.zstd", dados)
            #expect(try DSHLoader.load(roots: [cli, desktop]).events.count == 1)
        }
    }

    @Test func cabecalhoVersaoZeroConviveComConsumoVersaoTres() throws {
        try fixture { raiz in
            let legado = "KLUv/QRYeQEAeyJ0eXBlIjoic2Vzc2lvbiIsImlkIjoic2Vzc2FvLWEiLCJ2ZXJzaW9uIjowfQoevW2h"
            try gravar(raiz, "sessions/p/s/session.jsonl.zstd", Data(base64Encoded: legado)!)
            try gravar(raiz, "sessions/p/s/session.v3.jsonl.zstd", Data(base64Encoded: comprimido)!)
            let eventos = try DSHLoader.load(roots: [raiz]).events
            #expect(eventos.count == 1)
            #expect(eventos.first?.total == 170)
        }
    }

    @Test func versaoNegativaOuFuturaSegueInvalida() throws {
        try fixture { raiz in
            for versao in [-1, 5] {
                let cabecalho: [String: Any] = ["type": "session", "id": "sessao-a", "version": versao]
                try gravar(raiz, "sessions/p/s/session.jsonl", JSONSerialization.data(withJSONObject: cabecalho))
                #expect(throws: (any Error).self) { try DSHLoader.load(roots: [raiz]) }
            }
        }
    }

    @Test func streamNaoContaParaleloACanonical() throws {
        try fixture { raiz in
            let uso: [String: Any] = ["inputTokens": 10, "outputTokens": 2, "totalTokens": 12]
            let dados: [String: Any] = [
                "usage": uso, "message": ["id": "m1", "source": ["model": "modelo"]],
                "stream": [["chunk": ["type": "usage", "usage": uso]]]
            ]
            try transcript(raiz, dados: dados)
            let eventos = try DSHLoader.load(roots: [raiz]).events
            #expect(eventos.count == 1)
            #expect(eventos.first?.total == 12)
        }
    }

    @Test func cacheDiarioSomenteParaSessaoSemEventos() throws {
        try fixture { raiz in
            try gravar(raiz, "sessions/projeto/sessao/session.v3.jsonl.zstd", Data(base64Encoded: comprimido)!)
            try cache(raiz, sessoes: ["sessao-a": 1000, "sessao-b": 30])
            var calendario = Calendar(identifier: .gregorian)
            calendario.timeZone = TimeZone(identifier: "America/Asuncion")!
            let eventos = try DSHLoader.load(roots: [raiz], calendar: calendario).events
            #expect(eventos.count == 2)
            #expect(eventos.reduce(0) { $0 + $1.total } == 205)
            let diario = try #require(eventos.first { $0.metadata?.timePrecision == "day" })
            #expect(diario.metadata?.requestedModel == "deepseek-official/deepseek-flash")
            #expect(diario.metadata?.effectiveModel == nil && diario.metadata?.modelOrigin == "selected")
        }
    }

    @Test func replicasDoCacheNaoSomamTotaisELastSample() throws {
        try fixture { raiz in
            let cli = raiz.appendingPathComponent("cli")
            let desktop = raiz.appendingPathComponent("desktop")
            try cache(cli, sessoes: ["sessao-b": 30])
            try cache(desktop, sessoes: ["sessao-b": 30])
            let eventos = try DSHLoader.load(roots: [cli, desktop]).events
            #expect(eventos.count == 1)
            #expect(eventos.first?.total == 35)
            let data = try #require(eventos.first?.date)
            #expect(Calendar.current.component(.day, from: data) == 22)
        }
    }

    @Test func jsonInvalidoFalhaComArquivo() throws {
        try fixture { raiz in
            let dados = Data("{\"type\":\"session\",\"id\":\"s\"}\n{erro}\n".utf8)
            try gravar(raiz, "sessions/p/s/session.v3.jsonl", dados)
            #expect(throws: (any Error).self) { try DSHLoader.load(roots: [raiz]) }
        }
    }

    @Test func zstdTruncadoNaoViraSucesso() throws {
        try fixture { raiz in
            let dados = Data(base64Encoded: comprimido)!
            try gravar(raiz, "sessions/p/s/session.v3.jsonl.zstd", Data(dados.dropLast(8)))
            #expect(throws: (any Error).self) { try DSHLoader.load(roots: [raiz]) }
        }
    }

    @Test func consumoSemDataOuIdentidadeFalhaClaro() throws {
        try fixture { raiz in
            let dados: [String: Any] = ["usage": ["inputTokens": 10, "outputTokens": 2, "totalTokens": 12]]
            try transcript(raiz, dados: dados, data: nil)
            #expect(throws: (any Error).self) { try DSHLoader.load(roots: [raiz]) }
        }
    }

    @Test func contadorNegativoFalhaClaro() throws {
        try fixture { raiz in
            try transcript(raiz, dados: ["usage": ["inputTokens": -1, "outputTokens": 2, "totalTokens": 1]])
            #expect(throws: (any Error).self) { try DSHLoader.load(roots: [raiz]) }
        }
    }

    @Test func ledgerLegadoSemSessoesContinuaLegivel() throws {
        try fixture { raiz in
            let ledger: [String: Any] = ["messages": [[
                "timestamp": "2026-09-20T12:00:00Z", "model": "legado",
                "usage": ["input_tokens": 7, "output_tokens": 2, "total_tokens": 9]
            ]]]
            try gravar(raiz, "dsh-usage/usage-ledger.json", JSONSerialization.data(withJSONObject: ledger))
            #expect(try DSHLoader.load(roots: [raiz]).events.first?.total == 9)
        }
    }

    @Test func exportGenericoCustomizadoPermaneceLegivel() throws {
        try fixture { raiz in
            let export: [String: Any] = ["timestamp": "2026-09-20T12:00:00Z", "model": "exportado",
                                       "usage": ["input_tokens": 7, "output_tokens": 2, "total_tokens": 9]]
            try gravar(raiz, "export.json", JSONSerialization.data(withJSONObject: export))
            #expect(try DSHLoader.load(roots: [raiz]).events.first?.total == 9)
        }
    }

    @Test func raizesArquivoEDiretorioSaoEquivalentes() throws {
        try fixture { raiz in
            try gravar(raiz, "sessions/p/s/session.v3.jsonl.zstd", Data(base64Encoded: comprimido)!)
            try cache(raiz, sessoes: ["sessao-b": 30])
            let arquivo = raiz.appendingPathComponent("storages/usage-stats-cache.json")
            let sessoes = raiz.appendingPathComponent("sessions")
            #expect(try DSHLoader.load(roots: [arquivo, sessoes]).events.count == 2)
        }
    }

    @Test func decoderRespeitaLimitePorLinha() throws {
        try fixture { raiz in
            let caminho = "sessions/p/s/session.v3.jsonl.zstd"
            try gravar(raiz, caminho, Data(base64Encoded: comprimido)!)
            #expect(throws: (any Error).self) {
                try ZstdJSONL.forEachLine(in: raiz.appendingPathComponent(caminho), maxBytes: 32) { _ in }
            }
        }
    }

    @Test func cacheDeOutroDiaDaMesmaSessaoPermanece() throws {
        try fixture { raiz in
            try gravar(raiz, "sessions/p/s/session.v3.jsonl.zstd", Data(base64Encoded: comprimido)!)
            try cache(raiz, sessoes: ["sessao-a": 30], dia: "2026-09-21")
            var calendario = Calendar(identifier: .gregorian)
            calendario.timeZone = TimeZone(identifier: "America/Asuncion")!
            let eventos = try DSHLoader.load(roots: [raiz], calendar: calendario).events
            #expect(eventos.count == 2)
            #expect(eventos.reduce(0) { $0 + $1.total } == 205)
        }
    }

    @Test func diaDoCacheEDataLocalEmDiferentesFusos() throws {
        try fixture { raiz in
            try cache(raiz, sessoes: ["sessao-b": 30])
            for zona in ["UTC", "America/Asuncion", "Asia/Tokyo"] {
                var calendario = Calendar(identifier: .gregorian)
                calendario.timeZone = TimeZone(identifier: zona)!
                let eventos = try DSHLoader.load(roots: [raiz], calendar: calendario).events
                let data = try #require(eventos.first?.date)
                #expect(calendario.component(.day, from: data) == 22)
                #expect(calendario.component(.month, from: data) == 9)
                #expect(calendario.component(.hour, from: data) == 0)
            }
        }
    }

    @Test func diaInexistenteDoCacheFalha() throws {
        try fixture { raiz in
            try cache(raiz, sessoes: ["sessao-b": 30], dia: "2026-02-30")
            #expect(throws: (any Error).self) { try DSHLoader.load(roots: [raiz]) }
        }
    }

    @Test func booleanoOuFracaoNaoViraramTokens() throws {
        try fixture { raiz in
            for entrada in [true, 10.5] as [Any] {
                try transcript(raiz, dados: ["usage": ["inputTokens": entrada, "outputTokens": 2, "totalTokens": 12]])
                #expect(throws: (any Error).self) { try DSHLoader.load(roots: [raiz]) }
            }
        }
    }

    @Test func deadlineDoDecoderNaoViraSucesso() throws {
        try fixture { raiz in
            let caminho = "sessions/p/s/session.v3.jsonl.zstd"
            try gravar(raiz, caminho, Data(base64Encoded: comprimido)!)
            #expect(throws: (any Error).self) {
                try ZstdJSONL.forEachLine(in: raiz.appendingPathComponent(caminho), timeout: .zero) { _ in }
            }
        }
    }

    @Test func framesZstdConcatenadosSaoLidosComDedup() throws {
        try fixture { raiz in
            var dados = Data(base64Encoded: comprimido)!
            dados.append(dados)
            try gravar(raiz, "sessions/p/s/session.v3.jsonl.zstd", dados)
            #expect(try DSHLoader.load(roots: [raiz]).events.count == 1)
        }
    }

    private func fixture(_ corpo: (URL) throws -> Void) throws {
        let raiz = FileManager.default.temporaryDirectory.appendingPathComponent("tokengraph-dsh-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: raiz, withIntermediateDirectories: true)
        defer {
            do {
                try FileManager.default.removeItem(at: raiz)
            } catch {
                Issue.record("Falha ao remover fixture DSH: \(error.localizedDescription)")
            }
        }
        try corpo(raiz)
    }

    private func gravar(_ raiz: URL, _ caminho: String, _ dados: Data) throws {
        let arquivo = raiz.appendingPathComponent(caminho)
        try FileManager.default.createDirectory(
            at: arquivo.deletingLastPathComponent(), withIntermediateDirectories: true)
        try dados.write(to: arquivo)
    }

    private func transcript(_ raiz: URL, dados: [String: Any], data: String? = "2026-09-23T02:58:26Z") throws {
        var evento: [String: Any] = ["type": "assistant/message", "seq": 1, "data": dados]
        if let data { evento["time"] = data }
        let objetos: [[String: Any]] = [["type": "session", "id": "sessao-a", "version": 3], evento]
        var dados = Data()
        for objeto in objetos {
            dados.append(try JSONSerialization.data(withJSONObject: objeto))
            dados.append(10)
        }
        try gravar(raiz, "sessions/projeto/sessao/session.v3.jsonl", dados)
    }

    private func cache(_ raiz: URL, sessoes: [String: Int], dia: String = "2026-09-22") throws {
        let registros = sessoes.mapValues { entrada -> [String: Any] in
            let uso = ["inputTokens": entrada, "outputTokens": 5, "cacheReadTokens": 0, "cacheWriteTokens": 0]
            return ["days": [dia: ["models": ["deepseek-official/deepseek-flash": uso], "totals": uso]],
                    "lastSample": ["buckets": uso]]
        }
        let objeto: [String: Any] = ["version": 5, "sessions": registros]
        try gravar(raiz, "storages/usage-stats-cache.json", JSONSerialization.data(withJSONObject: objeto))
    }
}
