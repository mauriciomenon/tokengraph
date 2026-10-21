import Foundation
import Testing
@testable import TokenGraphCore

struct DeepSeekModelTests {
    private func event(_ model: String, date: String = "2026-09-16T12:00:00Z",
                       provider: String? = "deepseek", qualified: String? = nil,
                       effective: String? = nil, precision: String = "event") throws -> TokenEvent {
        var metadata = UsageMetadata()
        metadata.timePrecision = precision
        metadata.effectiveModel = effective
        return TokenEvent(date: try #require(JSONValue.date(date)), tool: .omp, model: model,
                          input: 10, output: 0, total: 10, provider: provider,
                          qualifiedModel: qualified, metadata: metadata)
    }

    @Test func aliasTemporalSeparaVersoesSemMudarConsumo() throws {
        let events = [
            try event("deepseek-v4-flash", date: "2026-09-09T12:00:00Z"),
            try event("deepseek-v4-flash"),
            try event("deepseek-flash"),
            try event("deepseek-v4-pro", provider: "opencode-go"),
            try event("deepseek-v4-flash", provider: "nvidia",
                      qualified: "nvidia/deepseek-ai/deepseek-v4-flash-0731")
        ]
        let start = try #require(JSONValue.date("2026-09-01T00:00:00Z"))
        let end = try #require(JSONValue.date("2026-10-01T00:00:00Z"))
        let range = start...end
        let rows = Aggregation.allModelBars(events: events, range: range, tools: [.omp])
        #expect(Set(rows.map(\.name)) == ["deepseek-v4.0-flash", "deepseek-v4.1-flash", "deepseek-v4.0-pro"])
        #expect(rows.first { $0.name == "deepseek-v4.0-flash" }?.tokens == 20)
        #expect(rows.first { $0.name == "deepseek-v4.1-flash" }?.tokens == 20)
        #expect(rows.reduce(0) { $0 + $1.tokens } == 50)
    }

    @Test func versaoComHifenDaRotaDevinJuntaComAVersaoComPonto() throws {
        let events = [
            try event("deepseek-v4-1-flash", date: "2026-10-10T12:00:00Z", provider: "devin",
                      qualified: "devin/deepseek-v4-1-flash"),
            try event("deepseek-v4.1-flash", date: "2026-10-10T13:00:00Z", provider: "opencode-go")
        ]
        let start = try #require(JSONValue.date("2026-10-01T00:00:00Z"))
        let end = try #require(JSONValue.date("2026-10-31T00:00:00Z"))
        let rows = Aggregation.allModelBars(events: events, range: start...end, tools: [.omp])
        #expect(rows.map(\.name) == ["deepseek-v4.1-flash"])
        #expect(rows.first?.tokens == 20)
        #expect(DeepSeekModelResolution.versioned("deepseek-v4-1-pro") == "deepseek-v4.1-pro")
        #expect(DeepSeekModelResolution.versioned("deepseek-v4-flash-0731") == "deepseek-v4.0-flash")
    }

    @Test func fronteirasEProNaoHerdamRedirectCancelado() throws {
        let cases: [(TokenEvent, String)] = [
            (try event("deepseek-v4-flash", date: "2026-09-09T23:59:59Z"), "deepseek-v4.0-flash"),
            (try event("deepseek-v4-flash", date: "2026-09-10T00:00:00Z"), "deepseek-v4.1-flash"),
            (try event("deepseek-v4-flash", date: "2026-09-10T23:59:59Z"), "deepseek-v4.1-flash"),
            (try event("deepseek-v4-flash", date: "2027-01-01T00:00:00Z"), "deepseek-v4.1-flash"),
            (try event("deepseek-v4-pro"), "deepseek-v4.0-pro"),
            (try event("deepseek-v4.0-flash"), "deepseek-v4.0-flash"),
            (try event("deepseek-v4-flash", provider: "opencode-go"), "deepseek-v4.0-flash"),
            (try event("deepseek-flash", provider: nil), "deepseek-v4.1-flash"),
            (try event("deepseek-flash", date: "2026-09-09T23:59:59Z", provider: nil), "deepseek-v4.0-flash"),
            (try event("deepseek-v4-flash", precision: "session"), "deepseek-v4.1-flash"),
            (try event("deepseek-v4.1-flash", provider: "nvidia",
                       qualified: "nvidia/deepseek-ai/deepseek-v4-flash-0731"), "deepseek-v4.1-flash"),
            (try event("deepseek-flash", effective: "deepseek-v4.1-flash"), "deepseek-v4.1-flash")
        ]
        for (event, expected) in cases { #expect(Aggregation.normalizedModel(event) == expected) }
        #expect(DeepSeekModelResolution.flashV41Cutoff == JSONValue.date("2026-09-10T00:00:00Z")?
            .timeIntervalSince1970)
    }

    @Test func skillsPorModeloResolvemAliasPelaData() throws {
        let antes = SkillEvent(skill: "s", model: "deepseek-flash",
                               date: try #require(JSONValue.date("2026-09-09T12:00:00Z")), tool: "omp")
        let depois = SkillEvent(skill: "s", model: "deepseek-flash",
                                date: try #require(JSONValue.date("2026-09-20T12:00:00Z")), tool: "omp")
        let stats = SkillUsageLoader.statsByModel([antes, depois, depois])
        #expect(stats.map(\.name) == ["deepseek-v4.1-flash", "deepseek-v4.0-flash"])
        #expect(stats.map(\.calls) == [2, 1])
    }

    @Test @MainActor func selecaoEspecificaNaoOcultaOutraVersaoEUndoRestaura() throws {
        let store = UsageStore(settings: AppSettings(), installedTools: [.omp])
        let events = [try event("deepseek-v4-flash", date: "2026-09-09T12:00:00Z"),
                      try event("deepseek-v4-flash")]
        store.events = events
        let range = events[0].date...events[1].date
        store.setModelEnabled("deepseek-v4.1-flash", enabled: false)
        #expect(store.modelEvents == [events[0]])
        #expect(store.totals(range: range, tools: [.omp]).total == 20)
        #expect(store.inventoryByModel(range: range)["deepseek-v4.1-flash"]?.total == 10)
        #expect(store.allModelStats(range: range, tools: [.omp]).map(\.name) == ["deepseek-v4.0-flash"])
        store.undo()
        #expect(store.modelEvents == events)
        store.settings.disabledModels = ["deepseek-v4-flash"]
        #expect(store.modelEvents.isEmpty)
        store.setModelEnabled("deepseek-v4.1-flash", enabled: true)
        #expect(store.modelEvents == [events[1]])
        #expect(!store.isModelEnabled("deepseek-v4.0-flash"))
        store.undo()
        #expect(store.settings.disabledModels == ["deepseek-v4-flash"])
    }

    @Test @MainActor func fixacaoAntigaDivideVersoesESoltarUmaPreservaOutra() throws {
        let store = UsageStore(settings: AppSettings(), installedTools: [.omp])
        store.events = [try event("deepseek-v4-flash", date: "2026-09-09T12:00:00Z"),
                        try event("deepseek-v4-flash")]
        var panel = ChartPanel(title: "Modelos", kind: .modelLines, tools: [.omp], colorMode: .brand)
        panel.pinnedModels = ["deepseek-v4-flash"]
        store.panels = [panel]
        #expect(store.displayPinnedModels(in: panel) == ["deepseek-v4.0-flash", "deepseek-v4.1-flash"])
        let range = store.events[0].date...store.events[1].date
        #expect(Aggregation.modelBars(events: store.events, range: range, tools: [.omp], limit: 0,
                                      pinned: panel.pinnedModels).count == 2)
        store.togglePinnedModel("deepseek-v4.1-flash", in: panel.id)
        #expect(store.panels[0].pinnedModels == ["deepseek-v4.0-flash"])
        store.undo()
        #expect(store.panels[0].pinnedModels == panel.pinnedModels)
    }

    @Test func evidenciaTecnicaMantemCamposFuturosSemTextoOuCredenciais() throws {
        let record: [String: Any] = ["model": "deepseek-flash", "model_version": "4.1",
            "provider": "deepseek", "api": "anthropic-messages", "system_fingerprint": "build-1",
            "response_id": "r", "prompt": "privado", "api_key": "privado"]
        let metadata = try UsageMetadataCapture.capture(usage: ["future_counter": 7], record: record,
                                                      model: "deepseek-flash")
        let raw = try #require(metadata.sourceUsageJSON)
        #expect(raw.contains("future_counter") && raw.contains("model_version") && raw.contains("build-1"))
        #expect(!raw.contains("privado") && !raw.contains("api_key"))
        let event = try event("deepseek-v4-flash")
        let before = try UsageIdentity.fingerprint(event)
        var annotated = event
        annotated.metadata?.modelResolution = DeepSeekModelResolution.resolve(event)
        #expect(try UsageIdentity.fingerprint(annotated) == before)
        #expect(Aggregation.normalizedModel("deepseek-v4-flash") == "deepseek-v4-flash")
    }

    /// Cache por nome cru: DeepSeek intercalado com nomes comuns, no mesmo cache,
    /// resolve igual a conta direta (o mesmo nome cru muda de versao pela data).
    @Test func cacheDeNomeIgualAResolucaoDiretaComDeepSeekIntercalado() throws {
        let events = [
            try event("deepseek-v4-flash", date: "2026-09-09T12:00:00Z"),
            try event("GPT-5", provider: "openai"),
            try event("deepseek-v4-flash"),
            try event("DeepSeek-V4-Flash", provider: "nvidia",
                      qualified: "nvidia/deepseek-ai/deepseek-v4-flash-0731"),
            try event("GPT-5", provider: "openai"),
            try event("deepseek-v4-flash", date: "2026-09-09T13:00:00Z")
        ]
        var cache: [String: String] = [:]
        for _ in 0..<2 {
            for evento in events {
                #expect(Aggregation.cachedNormalizedModel(evento, cache: &cache) == Aggregation.normalizedModel(evento))
            }
        }
        #expect(Aggregation.cachedNormalizedModel(events[0], cache: &cache)
            != Aggregation.cachedNormalizedModel(events[2], cache: &cache))
    }

    @Test func passeDeModeloCom265MilEventosERapido() {
        let fim = Date(timeIntervalSince1970: 1_792_600_000)
        let eventos = (0..<265_000).map { indice in
            TokenEvent(
                date: fim.addingTimeInterval(-Double(indice) * 59), tool: .codex,
                model: indice % 40 == 0 ? "deepseek-v4-flash" : "modelo-\(indice % 150)",
                input: 8, output: 2, cache: 0, total: 10)
        }
        let range = fim.addingTimeInterval(-265_000 * 59)...fim
        let tempo = ContinuousClock().measure {
            _ = Aggregation.allModelBars(events: eventos, range: range, tools: [.codex])
        }
        // Medido: 0,24 s com a busca de "deepseek" por evento; o cache por nome cru tira essa busca.
        #expect(tempo < .milliseconds(150))
    }
}
