import Foundation
import Testing
@testable import TokenGraphCore

struct SelectionOwnPeriodTests {
    private let end = Date(timeIntervalSince1970: 1_800_000_000)

    @Test @MainActor func gatewayExigeSelecaoExplicitaSemPerderInventario() throws {
        let store = makeStore()
        store.events.append(TokenEvent(date: end, tool: .opencodex, model: "gateway", input: 10, output: 0, total: 10))
        store.seedPanelsIfNeeded()
        let panel = try #require(store.panels.first)
        #expect(!store.isToolEnabled(.opencodex))
        #expect(!store.plottedTools(in: panel, range: store.range).contains(.opencodex))
        #expect(store.periodTotals.total == 10)
        #expect(store.inventoryByModel(range: store.range)["gateway"] == nil)
        #expect(store.periodInventoryByTool[.opencodex]?.total == 10)
        #expect(store.events.count == 3)

        store.setToolEnabled(.opencodex, enabled: true)
        #expect(store.isToolEnabled(.opencodex))
        #expect(store.periodTotals.total == 20)
        #expect(store.inventoryByModel(range: store.range)["gateway"]?.total == 10)
        store.undo()
        #expect(!store.isToolEnabled(.opencodex))
        #expect(store.periodTotals.total == 10)
        store.redo()
        #expect(store.isToolEnabled(.opencodex))
        #expect(store.periodTotals.total == 20)
        store.setToolEnabled(.opencodex, enabled: false)
        #expect(!store.isToolEnabled(.opencodex))
        #expect(store.periodTotals.total == 10)
    }

    @Test @MainActor func gatewayExplicitoRestauradoRespeitaDesligamento() {
        var settings = AppSettings()
        settings.periodPreset = .custom
        settings.customPeriodFrom = end.addingTimeInterval(-86400)
        settings.customPeriodTo = end
        settings.enabledTools = [ToolID.opencodex.rawValue]
        let store = UsageStore(settings: settings, installedTools: [.opencodex])
        store.events = [TokenEvent(date: end, tool: .opencodex, input: 10, output: 0, total: 10)]
        #expect(store.isToolEnabled(.opencodex))
        #expect(store.periodTotals.total == 10)
        store.settings.disabledTools = [ToolID.opencodex.rawValue]
        #expect(!store.isToolEnabled(.opencodex))
        #expect(store.periodTotals.total == 0)
    }

    @MainActor private func makeStore() -> UsageStore {
        var settings = AppSettings()
        settings.periodPreset = .custom
        settings.customPeriodFrom = end.addingTimeInterval(-7 * 86400)
        settings.customPeriodTo = end
        let store = UsageStore(settings: settings, installedTools: [.codex, .claude])
        store.events = [
            TokenEvent(date: end, tool: .codex, input: 10, output: 0, total: 10),
            TokenEvent(date: end.addingTimeInterval(-15 * 86400), tool: .claude, input: 20, output: 0, total: 20)
        ]
        store.seedPanelsIfNeeded()
        return store
    }

    @Test @MainActor func periodoProprioIncluiFerramentaNovaSemAlterarGlobal() throws {
        let store = makeStore()
        let global = store.range
        let panel = try #require(store.panels.first)
        store.editPanel(panel.id, keyPath: \.usesCustomScale, value: true, now: end)
        store.editPanel(panel.id, keyPath: \.scalePreset, value: .last30d, now: end)
        let own = try #require(store.panels.first)
        let range = store.resolvedRange(panel: own)
        #expect(store.sharedTools == [.codex, .claude])
        #expect(store.plottedTools(in: own, range: range) == [.codex, .claude])
        #expect(store.totals(range: range, tools: store.plottedTools(in: own, range: range)).total == 30)
        #expect(store.range == global)
        #expect(store.settings.panelLayout?.panels.first?.tools == store.sharedTools)
        store.undo()
        #expect(store.sharedTools == [.codex])
        store.editPanel(panel.id, keyPath: \.scalePreset, value: .last30d, now: end)
        #expect(store.sharedTools == [.codex, .claude])
        store.editPanel(panel.id, keyPath: \.scalePreset, value: .last24h, now: end)
        #expect(store.sharedTools == [.codex, .claude])
        let shorter = try #require(store.panels.first)
        #expect(store.plottedTools(in: shorter, range: store.resolvedRange(panel: shorter)) == [.codex])
    }

    @Test @MainActor func vazioExplicitoNaoReligaFerramentasConhecidas() throws {
        let store = makeStore()
        let panel = try #require(store.panels.first)
        store.editPanel(panel.id, keyPath: \.usesCustomScale, value: true, now: end)
        store.editPanel(panel.id, keyPath: \.scalePreset, value: .last30d, now: end)
        store.setToolsOnAllPanels([])
        store.editPanel(panel.id, keyPath: \.usesCustomScale, value: false, now: end)
        store.editPanel(panel.id, keyPath: \.usesCustomScale, value: true, now: end)
        store.seedPanelsIfNeeded()
        #expect(store.sharedTools.isEmpty)
        #expect(store.knownAvailableTools == [.codex, .claude])
        store.undo()
        #expect(store.sharedTools.isEmpty)
        store.redo()
        #expect(store.sharedTools.isEmpty)
    }

    @Test @MainActor func proprioCustomizadoRespeitaDesligadaEAtualizaNovasDatas() throws {
        let store = makeStore()
        let panel = try #require(store.panels.first)
        store.setToolEnabled(.claude, enabled: false)
        store.editPanel(panel.id, keyPath: \.usesCustomScale, value: true, now: end)
        store.editPanel(panel.id, keyPath: \.scalePreset, value: .custom, now: end)
        store.editPanel(panel.id, keyPath: \.scaleFrom, value: end.addingTimeInterval(-30 * 86400), now: end)
        #expect(store.sharedTools == [.codex])
        store.setToolEnabled(.claude, enabled: true)
        #expect(store.sharedTools == [.codex, .claude])
        store.undo()
        #expect(store.sharedTools == [.codex])
        #expect(!store.isToolEnabled(.claude, range: end.addingTimeInterval(-30 * 86400)...end))

        let fresh = makeStore()
        let freshPanel = try #require(fresh.panels.first)
        fresh.editPanel(freshPanel.id, keyPath: \.usesCustomScale, value: true, now: end)
        fresh.editPanel(freshPanel.id, keyPath: \.scalePreset, value: .custom, now: end)
        fresh.editPanel(freshPanel.id, keyPath: \.scaleFrom, value: end.addingTimeInterval(-30 * 86400), now: end)
        #expect(fresh.sharedTools == [.codex, .claude])
    }

    @Test @MainActor func layoutAntigoRestauradoConsideraPeriodoProprioNaRecarga() throws {
        let original = makeStore()
        let panel = try #require(original.panels.first)
        original.editPanel(panel.id, keyPath: \.usesCustomScale, value: true, now: end)
        original.editPanel(panel.id, keyPath: \.scalePreset, value: .last30d, now: end)
        var settings = original.settings
        settings.panelLayout?.knownAvailableTools = [.codex]
        for index in settings.panelLayout?.panels.indices ?? 0..<0 {
            settings.panelLayout?.panels[index].tools = [.codex]
        }
        let restored = UsageStore(settings: settings, installedTools: [.codex, .claude])
        restored.events = original.events
        restored.seedPanelsIfNeeded()
        #expect(restored.sharedTools == [.codex, .claude])
        #expect(restored.panels.first?.id == panel.id)
        #expect(restored.settings.panelLayout?.panels.first?.tools == restored.sharedTools)
    }

    @Test @MainActor func voltarDeSkillsSincronizaPeriodoProprioPreservado() throws {
        let store = makeStore()
        // Nao existem dois paineis do mesmo tipo: so este fica, para poder assumir o tipo de skills.
        for outro in store.panels.dropFirst() { store.removePanel(outro.id) }
        let panel = try #require(store.panels.first)
        store.editPanel(panel.id, keyPath: \.kind, value: .skillByTool, now: end)
        store.editPanel(panel.id, keyPath: \.usesCustomScale, value: true, now: end)
        store.editPanel(panel.id, keyPath: \.scalePreset, value: .last30d, now: end)
        #expect(store.sharedTools == [.codex])
        store.editPanel(panel.id, keyPath: \.kind, value: .bar, now: end)
        #expect(store.sharedTools == [.codex, .claude])
        let updated = try #require(store.panels.first)
        #expect(store.totals(range: store.resolvedRange(panel: updated), tools: store.sharedTools).total == 30)
    }

    @Test(arguments: ["preset", "from", "to", "day"], [false, true])
    @MainActor func selecaoExplicitaSobrevivePeriodoGlobal(fluxo: String, vazio: Bool) throws {
        let store = makeStore()
        let panel = try #require(store.panels.first)
        store.editPanel(panel.id, keyPath: \.usesCustomScale, value: true, now: end)
        store.editPanel(panel.id, keyPath: \.scalePreset, value: .last30d, now: end)
        let selected: Set<ToolID> = vazio ? [] : [.codex]
        store.setToolsOnAllPanels(selected)
        if fluxo == "day" {
            store.preset = .today
            store.customFrom = end.addingTimeInterval(-86400)
            store.customTo = end
        }
        let beforeRange = store.range
        switch fluxo {
        case "preset": store.applyPreset(.last30d)
        case "from": store.setCustomPeriodFrom(end.addingTimeInterval(-8 * 86400))
        case "to": store.setCustomPeriodTo(end.addingTimeInterval(1))
        default: store.slideCurrentPeriodIfNeeded(now: end)
        }
        let afterRange = store.range
        #expect(store.sharedTools == selected)
        #expect(store.panels.allSatisfy { $0.tools == selected })
        #expect(store.knownAvailableTools == [.codex, .claude])
        if fluxo != "day" {
            store.undo()
            #expect(store.range == beforeRange)
            #expect(store.sharedTools == selected)
            store.redo()
            if fluxo == "preset" {
                // Preset movel refeito volta ancorado em agora, nao no instante gravado.
                #expect(store.preset == .last30d)
                #expect(abs(store.range.upperBound.timeIntervalSinceNow) < 60)
            } else {
                #expect(store.range == afterRange)
            }
            #expect(store.sharedTools == selected)
        }
        store.events.append(
            TokenEvent(date: store.range.upperBound, tool: .hermes, input: 5, output: 0, total: 5))
        store.seedPanelsIfNeeded()
        #expect(store.sharedTools == selected.union([.hermes]))
        #expect(store.panels.allSatisfy { $0.tools == selected.union([.hermes]) })
    }

    /// "De" no futuro (depois do "Até") nao inverte a faixa: o "Até" vai junto
    /// e o periodo fica vazio, em vez de mostrar o passado.
    @Test @MainActor func periodoPersonalizadoNuncaInverte() throws {
        let store = makeStore()
        let futuro = end.addingTimeInterval(2 * 3600)
        store.setCustomPeriodFrom(futuro)
        #expect(store.customFrom == futuro)
        #expect(store.customTo == futuro)
        let passado = end.addingTimeInterval(-30 * 86400)
        store.setCustomPeriodTo(passado)
        #expect(store.customFrom == passado)
        #expect(store.customTo == passado)

        store.seedPanelsIfNeeded()
        let panel = try #require(store.panels.first)
        store.editPanel(panel.id, keyPath: \.scaleTo, value: end, now: end)
        store.editPanel(panel.id, keyPath: \.scaleFrom, value: futuro, now: end)
        let editado = try #require(store.panels.first { $0.id == panel.id })
        #expect(editado.scaleFrom == futuro)
        #expect(editado.scaleTo == futuro)
    }
}
