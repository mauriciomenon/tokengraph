import Foundation
import Testing
@testable import TokenGraphCore

/// Sessao filha (fork ou subagente) abre com uma copia do historico do pai, todos
/// os registros no instante da criacao. A copia nao e consumo da filha: contar o
/// acumulado do pai como uso novo gerou 71 B de tokens falsos no banco real.
struct CodexReplayedHistoryTests {
    private let pai = "01a05551-fc4e-7ce0-b0d5-23ac2202505b"
    private let filho = "01a05556-47c3-7d11-9c33-b34215bf1a51"

    private func contagem(_ stamp: String, total: Int, last: Int) -> String {
        """
        {"timestamp":"\(stamp)","type":"event_msg","payload":{"type":"token_count","info":\
        {"total_token_usage":{"input_tokens":\(total),"output_tokens":0,"total_tokens":\(total)},\
        "last_token_usage":{"input_tokens":\(last),"output_tokens":0,"total_tokens":\(last)}}}}
        """
    }

    private func meta(_ stamp: String, id: String, extra: String) -> String {
        #"{"timestamp":"\#(stamp)","type":"session_meta","payload":{"id":"\#(id)"\#(extra)}}"#
    }

    private func carregar(_ linhas: [String]) throws -> CodexLoader.LoadResult {
        let pasta = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: pasta, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: pasta) }
        try (linhas.joined(separator: "\n") + "\n")
            .write(to: pasta.appendingPathComponent("rollout-x-\(filho).jsonl"), atomically: true, encoding: .utf8)
        return try CodexLoader.load(previous: nil, stamps: [:], force: true, roots: [pasta])
    }

    /// Historico copiado em 3 registros (acumulado do pai ja em 1 B) e duas
    /// chamadas reais da filha, 30 s depois.
    private func filha(marcador: String) -> [String] {
        let inicio = "2026-08-31T01:01:52.100Z"
        return [
            meta(inicio, id: filho, extra: marcador),
            contagem(inicio, total: 1_000_000_000, last: 500),
            contagem(inicio, total: 1_000_000_700, last: 700),
            contagem(inicio, total: 1_000_001_500, last: 800),
            contagem("2026-08-31T01:02:22Z", total: 1_000_002_100, last: 600),
            contagem("2026-08-31T01:02:40Z", total: 1_000_003_000, last: 900),
        ]
    }

    @Test(arguments: [
        #","forked_from_id":"p""#,
        #","parent_thread_id":"p""#,
        #","source":{"subagent":{"thread_spawn":{"parent_thread_id":"p"}}}"#,
    ])
    func copiaDoHistoricoDoPaiNaoContaComoConsumoDaFilha(marcador: String) throws {
        let resultado = try carregar(filha(marcador: marcador))
        // So as duas chamadas reais; a primeira conta o que a filha gastou, nao o acumulado.
        #expect(resultado.events.map(\.total) == [600, 900])
        #expect(resultado.replayedIDs.count == 3)
        #expect(resultado.replayedIDs.allSatisfy { $0.hasPrefix("codex-legacy:\(filho):") })
    }

    @Test func sessaoSemPaiContinuaContandoTudo() throws {
        let resultado = try carregar(filha(marcador: ""))
        #expect(resultado.events.map(\.total) == [1_000_000_000, 700, 800, 600, 900])
        #expect(resultado.replayedIDs.isEmpty)
    }

    /// A janela e de 1 s a partir da criacao: dentro dela e copia, a partir dela e consumo real.
    @Test func limiteDaJanelaDeCopiaEUmSegundoAposACriacao() throws {
        let inicio = "2026-08-31T01:01:52.000Z"
        func resultado(depois: String) throws -> [Int] {
            try carregar([
                meta(inicio, id: filho, extra: #","forked_from_id":"p""#),
                contagem(inicio, total: 5_000, last: 100),
                contagem(depois, total: 5_400, last: 400),
            ]).events.map(\.total)
        }
        #expect(try resultado(depois: "2026-08-31T01:01:52.900Z") == [])
        #expect(try resultado(depois: "2026-08-31T01:01:53.000Z") == [400])
    }

    @Test func forkedFromIdNuloNaoTornaASessaoFilha() throws {
        let inicio = "2026-08-31T01:01:52.100Z"
        let resultado = try carregar([
            meta(inicio, id: filho, extra: #","forked_from_id":null"#),
            contagem(inicio, total: 5_000, last: 100),
        ])
        #expect(resultado.events.map(\.total) == [5_000])
        #expect(resultado.replayedIDs.isEmpty)
    }

    @Test func chamadaRealLogoAposCriacaoDaFilhaContinuaContando() throws {
        let inicio = "2026-08-31T01:01:52.100Z"
        let linhas = [
            meta(inicio, id: filho, extra: #","forked_from_id":"p""#),
            contagem(inicio, total: 5_000, last: 100),
            contagem("2026-08-31T01:01:55.500Z", total: 5_400, last: 400),
        ]
        let resultado = try carregar(linhas)
        #expect(resultado.events.map(\.total) == [400])
    }

    /// Linhas gravadas pelas leituras antigas com a copia do pai saem da contagem,
    /// sem apagar o registro, e as chamadas reais continuam.
    @Test func gravacaoAposentaLinhasAntigasDaCopia() throws {
        let fixture = ArchiveMigrationTests()
        try fixture.fixture { _, archive, _ in
            func evento(_ id: String, total: Int, minuto: Double) -> TokenEvent {
                TokenEvent(
                    date: Date(timeIntervalSince1970: 1_700_000_000 + minuto * 60), tool: .codex, model: "modelo",
                    input: total, output: 0, total: total, sourceEventID: id)
            }
            let falso = "codex-legacy:\(filho):1788138112.1:0"
            let real = "codex-legacy:\(filho):1788138142:0"
            let antigo = [evento(falso, total: 1_000_000_000, minuto: 0), evento(real, total: 600, minuto: 1)]
            try UsageArchive.save(fixture.snapshot(antigo, saved: 10), at: archive)

            var novo = fixture.snapshot([evento(real, total: 600, minuto: 1)], saved: 20)
            novo.replayedCodexIDs = [falso]
            try UsageArchive.save(novo, at: archive)

            let visiveis = try UsageArchive.events(at: archive)
            #expect(visiveis.map(\.total) == [600])
            let linhas = try SQLite.query(
                archive, sql: "SELECT total_tokens,superseded_by FROM usage_events ORDER BY total_tokens")
            #expect(linhas.count == 2)
            #expect(linhas[0]["total_tokens"] == "600" && linhas[0]["superseded_by"] == nil)
            #expect(linhas[1]["superseded_by"] == UsageArchiveWriter.replayMarker)
        }
    }

    /// Gravacao que o banco nao toma como a mais recente nao aposenta nada, mas as identidades ficam no
    /// banco: a proxima gravacao as aposenta mesmo sem o leitor informar de novo (app fechado no meio).
    @Test func identidadesPendentesSobrevivemAUmaGravacaoNaoRecenteEAoFechamentoDoApp() throws {
        let fixture = ArchiveMigrationTests()
        try fixture.fixture { _, archive, _ in
            func evento(_ id: String, total: Int) -> TokenEvent {
                TokenEvent(
                    date: Date(timeIntervalSince1970: 1_700_000_000), tool: .codex, model: "modelo",
                    input: total, output: 0, total: total, sourceEventID: id)
            }
            let copia = evento("codex-legacy:\(filho):1788138112.1:0", total: 1_000)
            let real = evento("codex-legacy:\(filho):1788138142:0", total: 600)
            try UsageArchive.save(fixture.snapshot([copia, real], saved: 100), at: archive)
            // savedAt anterior ao do banco: gravacao historica, nao aposenta.
            var antiga = fixture.snapshot([real], saved: 50)
            antiga.replayedCodexIDs = [try #require(copia.sourceEventID)]
            try UsageArchive.save(antiga, at: archive)
            #expect(Set(try UsageArchive.events(at: archive).map(\.total)) == [600, 1_000])
            // Gravacao mais recente, sem ids em memoria (outro processo, app reaberto): aposenta o pendente.
            try UsageArchive.save(fixture.snapshot([real], saved: 200), at: archive)
            #expect(try UsageArchive.events(at: archive).map(\.total) == [600])
        }
    }

    /// A marca `codex-replay` nao e definitiva: se o leitor volta a trazer o registro como consumo
    /// real, ele volta a contar; o que o leitor continua descartando segue fora.
    @Test func linhaMarcadaComoCopiaVoltaAContarQuandoOLeitorATrazDeNovo() throws {
        let fixture = ArchiveMigrationTests()
        try fixture.fixture { _, archive, _ in
            func evento(_ id: String, total: Int) -> TokenEvent {
                TokenEvent(
                    date: Date(timeIntervalSince1970: 1_700_000_000), tool: .codex, model: "modelo",
                    input: total, output: 0, total: total, sourceEventID: id)
            }
            let copia = evento("codex-legacy:\(filho):1788138112.1:0", total: 1_000)
            let real = evento("codex-legacy:\(filho):1788138142:0", total: 600)
            try UsageArchive.save(fixture.snapshot([copia, real], saved: 10), at: archive)
            var descarta = fixture.snapshot([real], saved: 20)
            descarta.replayedCodexIDs = [try #require(copia.sourceEventID)]
            try UsageArchive.save(descarta, at: archive)
            #expect(try UsageArchive.events(at: archive).map(\.total) == [600])

            // Regra do leitor mudou: a mesma identidade volta como consumo real.
            try UsageArchive.save(fixture.snapshot([copia, real], saved: 30), at: archive)
            #expect(Set(try UsageArchive.events(at: archive).map(\.total)) == [600, 1_000])
        }
    }
}
