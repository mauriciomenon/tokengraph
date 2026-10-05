import Foundation
import Testing
@testable import TokenGraphCore

/// Agy e o CLI do Antigravity. Antes desta rodada o TokenGraph apontava para
/// `~/.agy`, que nao existe: a ferramenta aparecia instalada e com ZERO consumo.
/// O dado real esta em
/// `~/.gemini/antigravity-cli/brain/<conversa>/.system_generated/logs/transcript.jsonl`.
struct AntigravityCLITests {
    /// Uma linha real do transcript (passo 37 de uma conversa de 2026-10-04):
    /// o cache vem SEPARADO do input, como em Claude e Pi — se ele ficar fora do
    /// IN, o uso fica varias vezes menor (2.550 de input contra 44.802 de cache).
    @Test func passoDoAgySomaCacheAoInput() throws {
        let linha: [String: Any] = [
            "step_index": 37,
            "source": "MODEL",
            "type": "PLANNER_RESPONSE",
            "status": "DONE",
            "created_at": "2026-10-04T21:17:16Z",
            "input_tokens": 2_550,
            "output_tokens": 2_590,
            "cache_read_tokens": 44_802
        ]
        let evento = try #require(TokenExtractor.event(tool: .agy, object: linha))
        #expect(evento.tool == .agy)
        #expect(evento.input == 2_550 + 44_802, "cache do agy fora do IN: \(evento.input)")
        #expect(evento.cache == 44_802)
        #expect(evento.output == 2_590)
        #expect(evento.total == 2_550 + 44_802 + 2_590)
    }

    /// Passo sem cache continua valendo (o campo e opcional).
    @Test func passoDoAgySemCache() throws {
        let linha: [String: Any] = [
            "created_at": "2026-10-04T21:11:19Z",
            "input_tokens": 28_384,
            "output_tokens": 116
        ]
        let evento = try #require(TokenExtractor.event(tool: .agy, object: linha))
        #expect(evento.input == 28_384)
        #expect(evento.cache == 0)
        #expect(evento.total == 28_500)
    }

    /// Linha sem data nao vira evento (o grafico precisa de horario real).
    @Test func passoDoAgySemDataNaoConta() {
        let linha: [String: Any] = ["input_tokens": 10, "output_tokens": 5]
        #expect(TokenExtractor.event(tool: .agy, object: linha) == nil)
    }

    /// A varredura so ve o INDICE no topo da pasta do CLI: o transcript de cada
    /// conversa vive em `.system_generated` (pasta OCULTA, pulada por
    /// `skipsHiddenFiles`) e chega ao loader pelo caminho, nao pela varredura.
    @Test func agyLeOIndiceDeConversasEIgnoraOsTranscrips() {
        let raiz = URL(fileURLWithPath: "/Users/exemplo/.gemini/antigravity-cli")
        let indice = raiz.appendingPathComponent("conversation_summaries.db")
        #expect(UsageSources.accepts(indice, tool: .agy, in: raiz))
        let transcript = raiz.appendingPathComponent(
            "brain/99fe33e1/.system_generated/logs/transcript.jsonl")
        #expect(!UsageSources.accepts(transcript, tool: .agy, in: raiz))
        #expect(!UsageSources.accepts(
            raiz.appendingPathComponent("settings.json"), tool: .agy, in: raiz))
    }

    /// Caminho canonico do transcript dentro de cada conversa: o loader le
    /// `brain/<conversa>/.system_generated/logs/transcript.jsonl` direto (pasta
    /// oculta), sem depender do banco do CLI.
    @Test func caminhoDoTranscriptEMeioDeCadaConversa() {
        #expect(AntigravityCLILoader.transcriptRelativePath
            == ".system_generated/logs/transcript.jsonl")
    }

    /// O modelo vem da nota de configuracao do transcript (texto real do CLI).
    @Test func modeloVemDaNotaDeConfiguracao() {
        let nota = """
            <USER_SETTINGS_CHANGE>
            The user changed setting `Model Selection` from None to Gemini 3.8 Flash (High). \
            No need to comment on this change if the user doesn't ask about it.
            </USER_SETTINGS_CHANGE>
            """
        #expect(AntigravityCLILoader.modeloDaNota(nota) == "Gemini 3.8 Flash (High)")
        #expect(AntigravityCLILoader.modeloDaNota("texto sem nota de configuracao") == nil)
        #expect(AntigravityCLILoader.modeloDaNota(
            "<USER_SETTINGS_CHANGE>\nModel Selection: from Gemini 3.8 Flash (High) to None.\n"
                + "</USER_SETTINGS_CHANGE>") == nil)
    }

    /// Troca de modelo no meio da sessao muda so os passos SEGUINTES (regra
    /// por-registro), e a sessao sem nota fica sem modelo.
    @Test func trocaDeModeloValeDoPassoEmDiante() throws {
        let raiz = FileManager.default.temporaryDirectory
            .appendingPathComponent("tokengraph-agy-\(UUID().uuidString)")
        defer {
            do { try FileManager.default.removeItem(at: raiz) } catch {
                Issue.record("Falha ao remover fixture do Antigravity CLI")
            }
        }
        let logs = raiz
            .appendingPathComponent("brain/conversa-a/.system_generated/logs")
        try FileManager.default.createDirectory(at: logs, withIntermediateDirectories: true)
        let linhas = [
            #"{"step_index":0,"source":"USER_EXPLICIT","type":"USER_INPUT","status":"DONE","# +
            #""created_at":"2026-10-04T18:11:14Z","# +
            #""content":"<USER_SETTINGS_CHANGE>\nThe user changed setting `Model Selection` from None "# +
            #"to Gemini 3.8 Flash (High).\n</USER_SETTINGS_CHANGE>"}"#,
            #"{"step_index":1,"source":"MODEL","type":"PLANNER_RESPONSE","status":"DONE","# +
            #""created_at":"2026-10-04T18:11:19Z","input_tokens":100,"output_tokens":10,"# +
            #""cache_read_tokens":0}"#,
            #"{"step_index":2,"source":"MODEL","type":"PLANNER_RESPONSE","status":"DONE","# +
            #""created_at":"2026-10-04T18:12:19Z","input_tokens":200,"output_tokens":20,"# +
            #""cache_read_tokens":0}"#,
            #"{"step_index":3,"source":"USER_EXPLICIT","type":"USER_INPUT","status":"DONE","# +
            #""created_at":"2026-10-04T18:13:00Z","# +
            #""content":"<USER_SETTINGS_CHANGE>\nThe user changed setting `Model Selection` from Gemini "# +
            #"3.8 Flash (High) to Gemini 3.8 Pro.\n</USER_SETTINGS_CHANGE>"}"#,
            #"{"step_index":4,"source":"MODEL","type":"PLANNER_RESPONSE","status":"DONE","# +
            #""created_at":"2026-10-04T18:13:10Z","input_tokens":300,"output_tokens":30,"# +
            #""cache_read_tokens":0}"#
        ]
        try (linhas.joined(separator: "\n") + "\n")
            .write(to: logs.appendingPathComponent("transcript.jsonl"), atomically: true, encoding: .utf8)

        let loaded = try AntigravityCLILoader.load(root: raiz)
        #expect(loaded.events.count == 3)
        #expect(loaded.events.map(\.model) == [
            "Gemini 3.8 Flash (High)", "Gemini 3.8 Flash (High)", "Gemini 3.8 Pro"
        ])
        #expect(loaded.events.map(\.input) == [100, 200, 300])
    }
}
