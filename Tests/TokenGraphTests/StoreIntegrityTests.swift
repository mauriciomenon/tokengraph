import Foundation
import Testing
@testable import TokenGraphCore

struct StoreIntegrityTests {
    @Test @MainActor func instalacaoRealNaoSeConfundeComHistoricoENaoApagaConsumo() async {
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        store.events = [TokenEvent(date: store.range.lowerBound, tool: .claude, input: 100, output: 0, total: 100)]
        let detections = [
            ToolDetection(tool: .agy, dataPaths: [], programPaths: ["/fixture/bin/agy"]),
            ToolDetection(tool: .claude, dataPaths: ["/fixture/.claude"], programPaths: [])
        ]
        await store.refreshToolDetection { detections }
        #expect(store.toolGroups(range: store.range).installed == [.agy])
        #expect(store.toolGroups(range: store.range).other.contains(.claude))
        #expect(store.isToolInstalled(.agy))
        #expect(!store.isToolInstalled(.claude))
        #expect(store.isToolEnabled(.claude))
        #expect(!store.isToolEnabled(.agy))
        #expect(store.periodTotals.total == 100)
        store.setToolEnabled(.agy, enabled: true)
        #expect(store.isToolEnabled(.agy))
        await store.refreshToolDetection { [] }
        #expect(store.toolGroups(range: store.range).installed.isEmpty)
        #expect(!store.isToolEnabled(.agy))
        #expect(store.isToolEnabled(.claude))
        #expect(store.periodTotals.total == 100)
    }

    @Test func zeradosPadraoEMigracaoPreservamEscolhaExplicita() throws {
        let decoder = JSONDecoder()
        #expect(AppSettings().hideZeroTools)
        #expect(try decoder.decode(AppSettings.self, from: Data("{}".utf8)).hideZeroTools)
        let oldSettings = Data("{\"hideZeroTools\":false,\"showNotInstalled\":true}".utf8)
        let restored = try decoder.decode(AppSettings.self, from: oldSettings)
        #expect(!restored.hideZeroTools)
        let encodedSettings = try JSONEncoder().encode(restored)
        let settingsObject = try #require(JSONSerialization.jsonObject(with: encodedSettings) as? [String: Any])
        #expect(settingsObject["showNotInstalled"] == nil)
        var panel = ChartPanel(title: "Linha", kind: .line, tools: [.codex], colorMode: .brand)
        #expect(panel.hideZeroTools)
        for explicit in [false, true] {
            panel.hideZeroTools = explicit
            let encoded = try JSONEncoder().encode(panel)
            #expect(try decoder.decode(ChartPanel.self, from: encoded).hideZeroTools == explicit)
            var legacy = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
            legacy.removeValue(forKey: "hideZeroTools")
            #expect(
                try decoder.decode(ChartPanel.self, from: JSONSerialization.data(withJSONObject: legacy)).hideZeroTools)
        }
    }

    @Test @MainActor func padroesAplicamAoIniciarEAdicionarSemAlterarPaineisExistentes() throws {
        let settings = AppSettings(
            defaultColorMode: .fire, defaultBestFit: true, defaultChartKind: .models, hideZeroTools: false)
        let store = UsageStore(settings: settings, installedTools: [.codex])
        // Abrir todos semeia na ordem de organizacao (principais primeiro,
        // linha no fim), nao na ordem de declaracao do enum.
        #expect(store.panels.map(\.kind) == ChartKind.defaultOrganizationOrder)
        #expect(store.panels.allSatisfy { $0.colorMode == .fire && $0.bestFit && !$0.hideZeroTools })
        store.setToolsOnAllPanels([])
        let existing = store.panels
        store.settings.defaultColorMode = .ice
        store.settings.defaultBestFit = false
        store.settings.hideZeroTools = true
        #expect(store.panels == existing)
        store.addPanel()
        let added = try #require(store.panels.last)
        #expect(added.kind == .models)
        #expect(added.tools.isEmpty)
        #expect(added.colorMode == .ice && !added.bestFit && added.hideZeroTools)
        #expect(Array(store.panels.dropLast()) == existing)
        store.undo()
        #expect(store.panels == existing)
        store.addPanel(kind: .bar)
        #expect(store.panels.last?.kind == .bar)
    }

    @Test @MainActor func gruposOrdenamInventarioDoPeriodoSemConfundirAvisoComInstalacao() {
        let store = UsageStore(settings: AppSettings(), installedTools: [.codex, .claude, .cursor])
        let now = store.range.upperBound
        let old = store.range.lowerBound.addingTimeInterval(-86400)
        store.events = [
            TokenEvent(date: now, tool: .claude, input: 20, output: 0, total: 20),
            TokenEvent(date: now, tool: .codex, input: 10, output: 0, total: 10),
            TokenEvent(date: old, tool: .codex, input: 100, output: 0, total: 100)
        ]
        let unavailable = ToolStatus(
            tool: .aider, available: false, eventCount: 0, warning: "Sem dados", detail: "Fonte ausente")
        store.statuses = [unavailable, ToolStatus(tool: .cursor, available: true, eventCount: 0)]
        #expect(store.warningStatuses == [unavailable])
        #expect(store.warningStatuses.first?.warning == "Sem dados")
        #expect(store.warningStatuses.first?.detail == "Fonte ausente")
        #expect(store.toolGroups(range: store.range).installed == [.claude, .codex, .cursor])
        #expect(store.toolGroups(range: old...now).installed == [.codex, .claude, .cursor])
        store.settings.disabledTools = ["claude"]
        #expect(store.toolGroups(range: store.range).installed == [.claude, .codex, .cursor])
        store.settings.toolSort = .custom
        store.settings.customToolOrder = ["cursor", "codex", "claude", "aider"]
        let groups = store.toolGroups(range: store.range)
        #expect(groups.installed == [.cursor, .codex, .claude])
        #expect(groups.other.first == .aider)
        #expect(Set(groups.installed).isDisjoint(with: groups.other))
        #expect(Set(groups.installed + groups.other) == Set(ToolID.allCases))
        store.settings.toolSort = .alphabetical
        #expect(store.toolGroups(range: store.range).installed == [.claude, .codex, .cursor])
        store.events = []
        store.statuses = []
        #expect(store.toolGroups(range: store.range).installed == [.claude, .codex, .cursor])
    }

    @Test @MainActor func fecharReabrirRemoverPreservaConfiguracaoEUndo() throws {
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        var panel = try #require(store.panels.first)
        panel.title = "Painel personalizado"
        panel.logScale = true
        panel.isCollapsed = true
        store.panels = [panel]
        store.closePanel(panel.id)
        #expect(store.panels.isEmpty)
        #expect(store.closedPanels == [panel])
        store.reopenPanel(panel.id)
        #expect(store.panels == [panel])
        #expect(store.closedPanels.isEmpty)
        store.undo()
        #expect(store.closedPanels == [panel])
        store.removePanel(panel.id)
        #expect(store.closedPanels.isEmpty)
        store.undo()
        #expect(store.closedPanels == [panel])
        store.undo()
        #expect(store.panels == [panel])
        #expect(store.closedPanels.isEmpty)
        store.removePanel(panel.id)
        #expect(store.panels.isEmpty)
        #expect(store.closedPanels.isEmpty)
        store.undo()
        #expect(store.panels == [panel])
    }

    @Test @MainActor func reabrirPreservaFiltrosAtuaisEUndo() {
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        store.panels[0].tools = [.codex]
        let original = store.panels[0]
        store.closePanel(original.id)
        for tools: Set<ToolID> in [[.claude], []] {
            store.setToolsOnAllPanels(tools)
            let existing = store.panels
            store.reopenPanel(original.id)
            var expected = original
            expected.tools = tools
            #expect(store.panels == existing + [expected])
            #expect(store.sharedTools == tools)
            store.undo()
            #expect(store.panels == existing)
            #expect(store.closedPanels == [original])
        }
    }

    @Test @MainActor func reabrirSemPaineisMantemFerramentasSalvas() {
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        store.panels[0].tools = [.codex]
        let original = store.panels[0]
        store.panels = [original]
        store.closePanel(original.id)
        store.reopenPanel(original.id)
        #expect(store.panels == [original])
        #expect(store.sharedTools == [.codex])
        store.undo()
        #expect(store.panels.isEmpty)
        #expect(store.closedPanels == [original])
    }

    @Test @MainActor func reabrirAtualizaPeriodoRelativoVencidoEUndo() throws {
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        let today = Date()
        let oldEnd = today.addingTimeInterval(-3 * 86400)
        var panel = store.panels[0]
        panel.tools = [.codex]
        panel.usesCustomScale = true
        panel.scalePreset = .last7d
        panel.scaleTo = oldEnd
        panel.scaleFrom = Aggregation.range(preset: .last7d, from: oldEnd, to: oldEnd, now: oldEnd).lowerBound
        store.panels = [panel]
        store.events = [TokenEvent(date: today, tool: .codex, input: 12, output: 3, total: 15)]
        #expect(store.totals(range: store.resolvedRange(panel: panel), tools: [.codex]).total == 0)
        store.closePanel(panel.id)
        let beforeReopen = Date()
        store.reopenPanel(panel.id)
        let reopened = try #require(store.panels.first)
        #expect(reopened.scaleTo >= beforeReopen)
        #expect(reopened.scaleTo <= Date())
        #expect(reopened.scaleFrom == Aggregation.range(
            preset: .last7d, from: reopened.scaleTo, to: reopened.scaleTo, now: reopened.scaleTo
        ).lowerBound)
        #expect(store.totals(range: store.resolvedRange(panel: reopened), tools: [.codex]).total == 15)
        var expected = panel
        expected.scaleFrom = reopened.scaleFrom
        expected.scaleTo = reopened.scaleTo
        #expect(reopened == expected)
        store.undo()
        #expect(store.panels.isEmpty)
        #expect(store.closedPanels == [panel])
    }

    @Test @MainActor func reabrirPreservaDatasCustomEDatasSemEscalaPropria() {
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        let oldEnd = Date().addingTimeInterval(-3 * 86400)
        var panel = store.panels[0]
        panel.scaleFrom = oldEnd.addingTimeInterval(-86400)
        panel.scaleTo = oldEnd
        for usesCustomScale in [true, false] {
            panel.usesCustomScale = usesCustomScale
            panel.scalePreset = usesCustomScale ? .custom : .last7d
            store.panels = [panel]
            store.closedPanels = []
            store.closePanel(panel.id)
            store.reopenPanel(panel.id)
            #expect(store.panels == [panel])
            store.undo()
            #expect(store.panels.isEmpty)
            #expect(store.closedPanels == [panel])
        }
    }

    @Test @MainActor func recolherTodosEIndividualComUndo() throws {
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        let id = try #require(store.panels.first?.id)
        store.setPanelsCollapsed(true)
        #expect(store.panels.allSatisfy { $0.isCollapsed })
        store.setPanelCollapsed(id, collapsed: false)
        #expect(store.panels.first?.isCollapsed == false)
        store.undo()
        #expect(store.panels.allSatisfy { $0.isCollapsed })
        store.undo()
        #expect(store.panels.allSatisfy { !$0.isCollapsed })
    }

    @Test func modelosCodableRetrocompativeis() throws {
        var panel = ChartPanel.defaultLayout(available: [.codex])[0]
        panel.isCollapsed = true
        let encoder = JSONEncoder()
        let decoder = JSONDecoder()
        let encoded = try encoder.encode(panel)
        #expect(try decoder.decode(ChartPanel.self, from: encoded) == panel)
        var legacy = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        legacy.removeValue(forKey: "isCollapsed")
        #expect(
            try decoder.decode(ChartPanel.self, from: JSONSerialization.data(withJSONObject: legacy)).isCollapsed
                == false)
        let status = ToolStatus(tool: .cursor, available: true, eventCount: 3, detail: "Linhas sem tokens")
        #expect(try decoder.decode(ToolStatus.self, from: encoder.encode(status)) == status)
        var oldStatus = try #require(JSONSerialization.jsonObject(with: encoder.encode(status)) as? [String: Any])
        oldStatus.removeValue(forKey: "detail")
        let restored = try decoder.decode(ToolStatus.self, from: JSONSerialization.data(withJSONObject: oldStatus))
        #expect(restored.detail == nil)
        #expect(restored.warning == nil)
    }
}

extension StoreIntegrityTests {
    @Test @MainActor func legacyBootstrapKeepsStatusesWhenStampsFail() async throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let old = UsageSnapshot(
            version: 4, savedAt: now, stamps: [:],
            events: [TokenEvent(date: now, tool: .codex, model: "test", input: 12, output: 7, cache: 3, total: 19)],
            statuses: nil)
        let encoded = try JSONEncoder().encode(old)
        let legacy = try JSONDecoder().decode(UsageSnapshot.self, from: encoded)
        var refreshIO = UsageRefreshIO()
        refreshIO.loadCache = {
            dispatchPrecondition(condition: .notOnQueue(.main))
            return legacy
        }
        refreshIO.size = { 0 }
        refreshIO.stamps = { _ in
            dispatchPrecondition(condition: .notOnQueue(.main))
            throw CocoaError(.fileReadNoPermission)
        }
        refreshIO.save = { _ in Issue.record("Falha de stamps nao deve gravar cache legado") }
        refreshIO.load = { tool, _, _, _, _ in
            Issue.record("Falha de stamps nao deve carregar fontes")
            return UsageLoadResult(events: [], status: ToolStatus(tool: tool, available: false, eventCount: 0),
                                   fileRanges: [:])
        }
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        store.refreshIO = refreshIO
        await store.bootstrap()
        #expect(store.events == old.events)
        #expect(store.statuses.count == ToolID.allCases.count)
        #expect(store.diskSnapshot?.statuses != nil)
        #expect(store.diskSnapshot?.version == old.version)
        let status = try #require(store.statuses.first { $0.tool == .codex })
        #expect(status.available)
        #expect(status.eventCount == 1)
        #expect(status.input == 12)
        #expect(status.output == 7)
        #expect(status.total == 19)
        #expect(store.loadedFromCache)
        #expect(store.lastDiskRead == old.savedAt)
        #expect(!store.isRefreshingDisk)
        #expect(store.lastError?.contains("verificar fontes") == true)
    }

    @Test @MainActor func stampFailureWithoutCachePreparesEmptyStatuses() async throws {
        var refreshIO = UsageRefreshIO()
        refreshIO.loadCache = { nil }
        refreshIO.size = { 0 }
        refreshIO.stamps = { _ in
            dispatchPrecondition(condition: .notOnQueue(.main))
            throw CocoaError(.fileReadNoPermission)
        }
        refreshIO.save = { _ in Issue.record("Falha de stamps nao deve gravar cache") }
        refreshIO.load = { tool, _, _, _, _ in
            Issue.record("Falha de stamps nao deve carregar fontes")
            return UsageLoadResult(events: [], status: ToolStatus(tool: tool, available: false, eventCount: 0),
                                   fileRanges: [:])
        }
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        store.refreshIO = refreshIO
        await store.bootstrap()
        let prepared = try #require(store.diskSnapshot?.statuses)
        #expect(prepared.count == ToolID.allCases.count)
        #expect(prepared.allSatisfy { $0.eventCount == 0 && $0.input == 0 && $0.output == 0 && $0.total == 0 })
        #expect(store.statuses.count == prepared.count)
        #expect(store.events.isEmpty)
        #expect(store.loadedFromCache)
        #expect(!store.isRefreshingDisk)
        #expect(store.lastError?.contains("verificar fontes") == true)
    }
}

extension StoreIntegrityTests {
    @Test @MainActor func desfazerERefazerComNovaAcaoInvalidaRefazer() throws {
        let store = UsageStore(settings: AppSettings())
        let initial = store.panels.count
        let id = try #require(store.panels.first?.id)
        #expect(!store.canRedo)
        store.closePanel(id)
        #expect(store.panels.count == initial - 1)
        store.undo()
        #expect(store.panels.count == initial)
        #expect(store.canRedo)
        store.redo()
        #expect(store.panels.count == initial - 1)
        #expect(!store.canRedo)
        store.undo()
        #expect(store.panels.count == initial)
        store.addPanel(kind: .bar)
        #expect(!store.canRedo)
        #expect(store.panels.count == initial + 1)
    }

    @Test @MainActor func moverPainelParaCimaTrocaComAnteriorENaoFazNadaNoPrimeiro() {
        let store = UsageStore(settings: AppSettings())
        let original = store.panels.map(\.id)
        #expect(original.count >= 2)
        guard original.count >= 2 else { return }
        store.movePanelUp(original[1])
        #expect(store.panels.map(\.id) == [original[1], original[0]] + Array(original.dropFirst(2)))
        store.movePanelUp(original[1])
        #expect(store.panels.first?.id == original[1])
        // No primeiro painel a seta nao faz nada.
        let antesDoPrimeiro = store.panels.map(\.id)
        store.movePanelUp(original[1])
        #expect(store.panels.map(\.id) == antesDoPrimeiro)
        #expect(store.canUndo)
    }
}
