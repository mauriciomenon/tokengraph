import Foundation
import SQLite3
import Testing
@testable import TokenGraphCore

/// Nome de modelo nunca e texto de prompt nem JSON. Casos reais de 12/10/2026: o Agy gravou o inicio de um
/// pedido ("establish a solid understanding of ...") e o OpenCode gravou `{"id":...,"providerID":...}`.
struct ModelNameGuardTests {
    private let prompt = "establish a solid understanding of the relevant components, "
        + "systems, dependencies, and architecture"

    @Test func rotulosEIdentificadoresValemETextoNao() {
        for nome in ["gpt-5", "Gemini 3.8 Flash (High)", "Compactor (Luna)", "GPT-5.6 Luna Medium Thinking",
                     "nvidia/nemotron-3-ultra-550b-a55b:free", ""] {
            #expect(ModelNameCheck.isPlausible(nome), "\(nome)")
        }
        #expect(!ModelNameCheck.isPlausible(prompt))
        #expect(!ModelNameCheck.isPlausible(#"{"id":"big-pickle","providerID":"opencode"}"#))
        #expect(!ModelNameCheck.isPlausible("linha um\nlinha dois"))
        #expect(!ModelNameCheck.isPlausible(String(repeating: "a", count: 101)))
    }

    @Test func eventoComTextoComoModeloFicaSemModelo() {
        let event = TokenEvent(date: Date(), tool: .agy, model: prompt, input: 1, output: 1, total: 2)
        #expect(event.model.isEmpty)
        #expect(TokenEvent(date: Date(), tool: .agy, model: "Gemini 3.1 Pro (High)", input: 1, output: 1, total: 2)
            .model == "Gemini 3.1 Pro (High)")
    }

    @Test func opencodeLeOIdDoObjetoDeModelo() {
        #expect(ModelNameCheck.name(fromRaw: #"{"id":"big-pickle","providerID":"opencode","variant":"default"}"#)
            == "big-pickle")
        #expect(ModelNameCheck.name(fromRaw: "claude-sonnet-4") == "claude-sonnet-4")
        #expect(ModelNameCheck.name(fromRaw: "{nao e json") == "{nao e json")
    }

    private var pedidoQueCitaOMarcador: String {
        "<USER_REQUEST>\n/plan Leia o codigo que le <USER_SETTINGS_CHANGE> e `Model Selection`; a nota vai " +
            "ser usada to \(prompt). Fim.\n</USER_REQUEST>\n<ADDITIONAL_METADATA>\n</ADDITIONAL_METADATA>\n" +
            "<USER_SETTINGS_CHANGE>\nThe user changed setting `Model Selection` from None to Gemini 3.1 Pro (High). " +
            "No need to comment on this change if the user doesn't ask about it.\n</USER_SETTINGS_CHANGE>"
    }

    @Test func agyPegaANotaDoCliEnaoOPrimeiroToDoPedido() {
        #expect(AntigravityCLILoader.modeloDaNota(pedidoQueCitaOMarcador) == "Gemini 3.1 Pro (High)")
        // A leitura antiga errava exatamente aqui: e ela que reencontra a identidade das linhas ja gravadas.
        let legado = AntigravityCLILoader.modeloLegadoDaNota(pedidoQueCitaOMarcador)
        #expect(legado?.hasPrefix("establish a solid") == true)
    }

    @Test func agyIgnoraMarcadorCitadoSemANotaEModeloNone() {
        #expect(AntigravityCLILoader.modeloDaNota("fale sobre <USER_SETTINGS_CHANGE> e Model Selection to algo") == nil)
        #expect(AntigravityCLILoader.modeloDaNota("sem marcadores to Gemini") == nil)
        let none = "<USER_SETTINGS_CHANGE>\nThe user changed setting `Model Selection` from X to None. ok\n"
            + "</USER_SETTINGS_CHANGE>"
        #expect(AntigravityCLILoader.modeloDaNota(none) == nil)
        let simples = "<USER_SETTINGS_CHANGE>\nThe user changed setting `Model Selection` from None to "
            + "Gemini 3.8 Flash (High). No need to comment.\n</USER_SETTINGS_CHANGE>"
        #expect(AntigravityCLILoader.modeloDaNota(simples) == "Gemini 3.8 Flash (High)")
    }

    @Test func cacheSemVersaoDoLeitorDoAgyFazSoOAgyReler() {
        var snapshot = UsageSnapshot(savedAt: Date(), stamps: [:], events: [])
        #expect(UsageCache.canReuseTool(.agy, snapshot: snapshot, stamps: [:], now: Date()))
        snapshot.agyReaderVersion = nil  // cache gravado antes da correcao
        #expect(!UsageCache.canReuseTool(.agy, snapshot: snapshot, stamps: [:], now: Date()))
        #expect(UsageCache.canReuseTool(.codex, snapshot: snapshot, stamps: [:], now: Date()))
        #expect(!UsageCache.canReuse(snapshot, stamps: [:]))
    }

    private func agyEvent(model: String, second: Int) -> TokenEvent {
        var event = TokenEvent(
            date: Date(timeIntervalSince1970: 1_700_000_000 + Double(second)), tool: .agy, model: "x",
            input: 1_000 + second, output: 1, total: 1_001 + second)
        event.model = model  // linha ja gravada: o filtro do init nao existia
        var metadata = UsageMetadata()
        metadata.sourcePath = "/brain/conversa/transcript.jsonl"
        event.metadata = metadata
        return event
    }

    @Test func eventoCorrigidoLevaAIdentidadeDaVersaoErradaParaAposentala() throws {
        var corrigido = agyEvent(model: "Gemini 3.1 Pro (High)", second: 1)
        try AntigravityCLILoader.aposentarLinhaComModeloErrado(&corrigido, legado: prompt)
        let errado = agyEvent(model: prompt, second: 1)
        #expect(corrigido.metadata?.supersededLegacyFingerprints == [try UsageIdentity.fingerprint(errado)])
        // Sem erro de leitura (mesmo modelo, ou nada lido) nao ha o que aposentar.
        var igual = agyEvent(model: "Gemini 3.1 Pro (High)", second: 2)
        try AntigravityCLILoader.aposentarLinhaComModeloErrado(&igual, legado: "Gemini 3.1 Pro (High)")
        #expect(igual.metadata?.supersededLegacyFingerprints == nil)
        var semLegado = agyEvent(model: "Gemini 3.1 Pro (High)", second: 3)
        try AntigravityCLILoader.aposentarLinhaComModeloErrado(&semLegado, legado: "")
        #expect(semLegado.metadata?.supersededLegacyFingerprints == nil)
    }

    @Test func corrigirOModeloNoBancoNaoContaEmDobro() throws {
        let fixture = ArchiveMigrationTests()
        try fixture.fixture { _, archive, _ in
            let antigos = (1...3).map { agyEvent(model: prompt, second: $0) }
            try UsageArchive.save(fixture.snapshot(antigos, saved: 10), at: archive)
            var novos = (1...3).map { agyEvent(model: "Gemini 3.1 Pro (High)", second: $0) }
            for indice in novos.indices {
                try AntigravityCLILoader.aposentarLinhaComModeloErrado(&novos[indice], legado: prompt)
            }
            try UsageArchive.save(fixture.snapshot(novos, saved: 20), at: archive)
            let (ativos, comLixo, corretos) = try UsageArchive.withDatabase(archive, writing: false) { database, _ in
                let ativas = "SELECT COUNT(*) FROM usage_events WHERE tool='agy' AND superseded_by IS NULL"
                func contar(_ sql: String) -> Int {
                    var statement: OpaquePointer?
                    sqlite3_prepare_v2(database, sql, -1, &statement, nil)
                    defer { sqlite3_finalize(statement) }
                    sqlite3_step(statement)
                    return Int(sqlite3_column_int64(statement, 0))
                }
                return (
                    contar(ativas),
                    contar(ativas + " AND model LIKE 'establish%'"),
                    contar(ativas + " AND model='Gemini 3.1 Pro (High)'"))
            }
            #expect(ativos == 3)
            #expect(comLixo == 0)
            #expect(corretos == 3)
        }
    }
}
