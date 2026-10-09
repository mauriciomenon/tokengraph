import Foundation
import Testing
@testable import TokenGraphCore

/// Seletor de modelos da sidebar (0.54): todos nascem ligados; desligar
/// oculta o modelo (e suas variantes) nos graficos de modelo e nos insights
/// do heatmap, sem apaga-lo da lista; o undo traz de volta.
struct SeletorModelosTests {
    @Test @MainActor func selecaoDeModelosUsaTotalMesmoComModeloDesligado() {
        let store = UsageStore(settings: AppSettings(), installedTools: [.codex, .claude])
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let end = start.addingTimeInterval(3600)
        store.applyPreset(.custom)
        store.setCustomPeriodFrom(start)
        store.setCustomPeriodTo(end)
        store.events = [
            TokenEvent(date: start, tool: .codex, model: "major", input: 989, output: 0, total: 989),
            TokenEvent(date: end, tool: .codex, model: "edge", input: 10, output: 0, total: 10),
            TokenEvent(date: end, tool: .codex, model: "minor", input: 1, output: 0, total: 1),
            TokenEvent(date: end, tool: .claude, model: "other-tool", input: 1_000_000, output: 0,
                       total: 1_000_000),
            TokenEvent(date: start.addingTimeInterval(-1), tool: .codex, model: "outside", input: 1_000_000,
                       output: 0, total: 1_000_000)
        ]
        let range = store.range
        #expect(store.modelBars(range: range, tools: [.codex], limit: 12).map(\.name) == ["major", "edge", "minor"])
        store.setModelEnabled("major", enabled: false)
        #expect(store.totals(range: range, tools: [.codex]).total == 1000)
        #expect(store.modelBars(range: range, tools: [.codex], limit: 12).map(\.name) == ["edge", "minor"])
        #expect(Set(store.modelBuckets(range: range, tools: [.codex], limit: 12).map(\.model)) == ["edge", "minor"])
        let densos = store.denseModelBuckets(range: range, tools: [.codex], limit: 12)
        #expect(Set(densos.map(\.model)) == ["edge", "minor"])
        #expect(store.allModelStats(range: range, tools: [.codex]).map(\.name) == ["edge", "minor"])
        #expect(store.modelBars(range: range, tools: [.codex], limit: 12, pinned: ["major", "minor"])
            .map(\.name) == ["edge", "minor"])
        #expect(store.modelBars(range: range, tools: [.codex], limit: 0, pinned: ["minor"]).map(\.name) == ["minor"])
        store.undo()
        #expect(store.modelBars(range: range, tools: [.codex], limit: 12).map(\.name) == ["major", "edge", "minor"])
        #expect(store.modelBars(range: end...end, tools: [.codex], limit: 12).map(\.name) == ["edge", "minor"])
        store.setToolEnabled(.claude, enabled: false)
        let ambas = store.modelBars(range: range, tools: [.codex, .claude], limit: 12)
        #expect(ambas.map(\.name) == ["major", "edge", "minor"])
    }

    @MainActor
    private func makeGeminiStore(disabled: [String] = []) -> UsageStore {
        var settings = AppSettings()
        settings.disabledModels = disabled
        let store = UsageStore(settings: settings, installedTools: [.antigravity])
        let now = store.range.upperBound
        store.events = [
            TokenEvent(
                date: now, tool: .antigravity, model: "Gemini 3.8 Flash (High)",
                input: 90, output: 10, total: 100),
            TokenEvent(date: now, tool: .antigravity, model: "Gemini 3.8 Flash (Low)", input: 45, output: 5, total: 50),
            TokenEvent(date: now, tool: .antigravity, model: "Gemini 3.8 Pro", input: 18, output: 2, total: 20),
            TokenEvent(date: now, tool: .antigravity, model: "Gemini 3.9 Flash", input: 9, output: 1, total: 10)
        ]
        return store
    }

    /// Soma do que o painel de modelos mostra (desligados ficam de fora).
    @MainActor
    private func visibleModelTotal(_ store: UsageStore) -> Int {
        store.modelBars(range: store.range, tools: [.antigravity], limit: 12).reduce(0) { $0 + $1.tokens }
    }

    @Test @MainActor func aliasPersistidoDeEsforcoDesligaModeloBaseNasSuperficies() {
        let store = makeGeminiStore(disabled: ["gemini 3.8 flash (high)"])
        #expect(!store.persistsUserData)
        #expect(!store.isModelEnabled("gemini 3.8 flash"))
        #expect(!store.isModelEnabled("Gemini 3.8 Flash (Low)"))
        #expect(store.isModelEnabled("gemini 3.8 pro"))
        #expect(store.isModelEnabled("gemini 3.9 flash"))
        let bars = store.modelBars(range: store.range, tools: [.antigravity], limit: 12)
        #expect(Set(bars.map(\.name)) == ["gemini 3.8 pro", "gemini 3.9 flash"])
        #expect(visibleModelTotal(store) == 30)
        #expect(
            !store.insights(range: store.range, tools: [.antigravity])
                .topModels.map(\.name).contains("gemini 3.8 flash"))
        #expect(store.sidebarModels(range: store.range).map(\.name).contains("gemini 3.8 flash"))
        #expect(store.inventoryByModel(range: store.range)["gemini 3.8 flash"]?.total == 150)
    }

    @Test @MainActor func religarModeloRemoveTodosAliasesEUndoRestauraPreferencias() {
        let aliases = ["gemini 3.8 flash (high)", "Gemini 3.8 Flash (Low)", "gemini 3.8 pro"]
        let store = makeGeminiStore(disabled: aliases)
        store.setModelEnabled("gemini 3.8 flash", enabled: true)
        #expect(store.settings.disabledModels == ["gemini 3.8 pro"])
        #expect(store.isModelEnabled("Gemini 3.8 Flash (High)"))
        #expect(visibleModelTotal(store) == 160)
        store.undo()
        #expect(store.settings.disabledModels == aliases)
        #expect(!store.isModelEnabled("gemini 3.8 flash"))
        #expect(visibleModelTotal(store) == 10)
        store.redo()
        #expect(store.settings.disabledModels == ["gemini 3.8 pro"])
        #expect(visibleModelTotal(store) == 160)
    }

    @Test @MainActor func desligarAliasSalvaNomeBaseSemDuplicarPreferencia() {
        let store = makeGeminiStore()
        store.setModelEnabled("Gemini 3.8 Flash (High)", enabled: false)
        #expect(store.settings.disabledModels == ["gemini 3.8 flash"])
        store.setModelEnabled("Gemini 3.8 Flash (Low)", enabled: false)
        #expect(store.settings.disabledModels == ["gemini 3.8 flash"])
        #expect(visibleModelTotal(store) == 30)
        store.undo()
        #expect(store.settings.disabledModels.isEmpty)
        #expect(visibleModelTotal(store) == 180)
    }

    @MainActor
    private func makeStore() -> UsageStore {
        let store = UsageStore(settings: AppSettings(), installedTools: [.codex, .claude])
        let now = store.range.upperBound
        store.events = [
            TokenEvent(date: now, tool: .codex, model: "swe-2-high", input: 100, output: 10, total: 110),
            TokenEvent(date: now, tool: .codex, model: "swe-2", input: 50, output: 5, total: 55),
            TokenEvent(date: now, tool: .claude, model: "glm-5.3-flash", input: 30, output: 3, total: 33)
        ]
        return store
    }

    @Test @MainActor func modelosNascemLigadosEPresentesNosGraficos() {
        let store = makeStore()
        #expect(store.isModelEnabled("swe-2 (kimi k3)"))
        #expect(store.isModelEnabled("glm-5.3-flash"))
        let bars = store.modelBars(range: store.range, tools: Set(ToolID.allCases), limit: 12)
        #expect(bars.map(\.name) == ["swe-2 (kimi k3)", "glm-5.3-flash"])
        #expect(bars.first?.tokens == 165)
    }

    @Test @MainActor func desligarModeloTiraDosGraficosInsightsEUndoRestaura() {
        let store = makeStore()
        store.setModelEnabled("swe-2 (kimi k3)", enabled: false)
        #expect(!store.isModelEnabled("swe-2 (kimi k3)"))
        let bars = store.modelBars(range: store.range, tools: Set(ToolID.allCases), limit: 12)
        #expect(bars.map(\.name) == ["glm-5.3-flash"])
        #expect(bars.first?.tokens == 33)
        let insights = store.insights(range: store.range, tools: Set(ToolID.allCases))
        #expect(insights.topModels.map(\.name) == ["glm-5.3-flash"])
        // A lista continua trazendo o desligado, para poder voltar.
        #expect(store.sidebarModels(range: store.range).map(\.name).contains("swe-2 (kimi k3)"))
        store.undo()
        #expect(store.isModelEnabled("swe-2 (kimi k3)"))
        #expect(store.modelBars(range: store.range, tools: Set(ToolID.allCases), limit: 12).first?.tokens == 165)
    }

    @Test @MainActor func inventarioPorModeloSomaVariantesERespeitaFerramentasDesligadas() throws {
        let store = makeStore()
        let swe = try #require(store.inventoryByModel(range: store.range)["swe-2 (kimi k3)"])
        #expect(swe.total == 165)
        #expect(swe.eventCount == 2)
        #expect(swe.input == 150)
        #expect(swe.output == 15)
        store.settings.disabledTools = ["claude"]
        #expect(store.inventoryByModel(range: store.range)["glm-5.3-flash"] == nil)
        #expect(store.inventoryByModel(range: store.range)["swe-2 (kimi k3)"]?.total == 165)
    }

    @Test @MainActor func coresCanonicasCobremOsModelosEDesempatamVizinhos() {
        let store = makeStore()
        let hexes = store.canonicalModelHexes()
        // Modelos do periodo entram no mapa canonico...
        #expect(hexes["swe-2 (kimi k3)"] != nil)
        #expect(hexes["glm-5.3-flash"] != nil)
        // ...com cores proprias (a base colidia para os dois)...
        #expect(hexes["swe-2 (kimi k3)"] != hexes["glm-5.3-flash"])
        // ...e e deterministico entre chamadas.
        #expect(hexes == store.canonicalModelHexes())
        // Um modelo sem consumo no periodo nao entra no mapa.
        #expect(hexes["kimi-k3"] == nil)
    }

    @Test @MainActor func ordemDosModelosPorUsoEAlfabetica() {
        let store = makeStore()
        #expect(store.sidebarModels(range: store.range).map(\.name) == ["swe-2 (kimi k3)", "glm-5.3-flash"])
        store.settings.modelSort = .alphabetical
        #expect(store.sidebarModels(range: store.range).map(\.name) == ["glm-5.3-flash", "swe-2 (kimi k3)"])
    }
}
