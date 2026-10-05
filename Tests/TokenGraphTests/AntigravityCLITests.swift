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
            "cache_read_tokens": 44_802,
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
            "output_tokens": 116,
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

    /// Caminho do transcript a partir do indice: o `app_data_dir` do banco e o
    /// nome da pasta (`antigravity-cli`) e o id da conversa fecha o caminho; sem
    /// `app_data_dir` vale a propria pasta do CLI.
    @Test func caminhoDoTranscriptVemDoIndice() {
        let cli = URL(fileURLWithPath: "/Users/exemplo/.gemini/antigravity-cli")
        let comIndice = AntigravityCLILoader.transcriptURL(
            conversation: "abc", appDataDir: "antigravity-cli", cliRoot: cli)
        #expect(comIndice.path.hasSuffix(
            "/.gemini/antigravity-cli/brain/abc/.system_generated/logs/transcript.jsonl"))
        let semIndice = AntigravityCLILoader.transcriptURL(
            conversation: "abc", appDataDir: "", cliRoot: cli)
        #expect(semIndice.path.hasSuffix(
            "/.gemini/antigravity-cli/brain/abc/.system_generated/logs/transcript.jsonl"))
    }
}
