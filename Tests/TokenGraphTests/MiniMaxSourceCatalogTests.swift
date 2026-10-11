import Foundation
import Testing
@testable import TokenGraphCore

/// A pasta do MiniMax guarda credenciais, catalogos e memoria que o app regrava o tempo todo.
/// So as sessoes carregam consumo: contar o resto como fonte fazia a ferramenta ser relida a cada recarga.
struct MiniMaxSourceCatalogTests {
    private var root: URL { FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".minimax") }

    @Test func raizPadraoSoAceitaOsArquivosDeSessao() {
        let session = root.appendingPathComponent("v2/sessions/2026/10/05/20-19-26-525-session_abc/messages.jsonl")
        let snapshot = root.appendingPathComponent("v2/sessions/2026/10/05/20-19-26-525-session_abc/snapshots/g1.jsonl")
        #expect(UsageSources.accepts(session, tool: .minimax, in: root))
        #expect(UsageSources.accepts(snapshot, tool: .minimax, in: root))
        for noise in ["cache/models-dev-catalog.json", "mcp-runtime-names.json", "auth/prod/en/auth.json",
                      "v2/workspaces/abc/prewarm/current/snapshot.json", "memory/tracking/2026-08-21.json",
                      "memory/notas.jsonl", "v2/workspaces/abc/log.jsonl"] {
            #expect(!UsageSources.accepts(root.appendingPathComponent(noise), tool: .minimax, in: root), "\(noise)")
        }
    }

    @Test func origemCustomizadaContinuaPeloCatalogoGenerico() {
        let custom = FileManager.default.temporaryDirectory.appendingPathComponent("minimax-custom")
        #expect(UsageSources.accepts(custom.appendingPathComponent("uso.jsonl"), tool: .minimax, in: custom))
    }
}
