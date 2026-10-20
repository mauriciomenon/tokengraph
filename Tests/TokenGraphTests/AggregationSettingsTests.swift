import Foundation
import Testing
@testable import TokenGraphCore

extension AggregationTests {
    @Test func defaultTitlesDoNotUseTodasOrEmdash() {
        let panels = ChartPanel.defaultLayout(available: [.cursor, .claude, .codex])
        #expect(panels.contains { $0.kind == .models })
        for panel in panels {
            #expect(!panel.title.lowercased().contains("todas"))
            #expect(!panel.title.contains("—"))
            #expect(!panel.title.contains("–"))
        }
    }

    @Test func settingsKeepToolVisibilityDefaultsWhenMissing() throws {
        let json = Data("""
        {"theme":"system","collections":[],"activeCollectionID":"00000000-0000-0000-0000-000000000001",\
        "showEmptyTools":true,"hideZeroTools":true}
        """.utf8)
        let settings = try JSONDecoder().decode(AppSettings.self, from: json)
        #expect(settings.showSidebarTools)
        #expect(settings.disabledModels.isEmpty)
        #expect(settings.modelSort == .usage)
        #expect(settings.toolVisibleCount == 5)
        #expect(settings.modelVisibleCount == 6)
        #expect(settings.toolSort == .usage)
        #expect(settings.hideZeroTools)
        #expect(settings.disabledTools.isEmpty)
        #expect(settings.enabledTools.isEmpty)
        #expect(settings.collections[0].id == settings.activeCollectionID)
    }

    @Test func ordenacaoPersonalizadaPersistidaCaiNoPadrao() throws {
        let json = Data(#"{"toolSort":"custom"}"#.utf8)
        let settings = try JSONDecoder().decode(AppSettings.self, from: json)
        #expect(settings.toolSort == .usage)
    }

    @Test func tiposDeGraficoTemTituloComDimensaoERotuloCurto() {
        #expect(ChartKind.allCases.count == 17)
        #expect(ChartKind.line.title == "Linha por ferramenta")
        #expect(ChartKind.bar.title == "Barras por ferramenta")
        #expect(ChartKind.stackedTools.title == "Empilhamento por ferramenta")
        #expect(ChartKind.stackedModels.title == "Empilhamento por modelo")
        #expect(ChartKind.toolsVertical.title == "Barras verticais por ferramenta")
        #expect(ChartKind.stackedTools.defaultPanelTitle == "Empilhamento por ferramenta")
        #expect(ChartKind.line.shortTitle == "Linha ferram.")
        #expect(ChartKind.bar.shortTitle == "Barras ferram.")
        #expect(ChartKind.toolsVertical.shortTitle == "Ferram. vert.")
        #expect(ChartKind.stackedTools.shortTitle == "Empilh. ferram.")
        #expect(ChartKind.stackedModels.shortTitle == "Empilh. modelo")
        // Ponto final so quando a ultima palavra e abreviacao.
        let completos: Set<ChartKind> = [
            .heatmap, .cumulative, .models, .modelLines, .stackedModels,
            .skillUsage, .skillByModel, .stackedOrigins, .cumulativeModels, .leaderModel
        ]
        #expect(ChartKind.skillByTool.shortTitle == "Skills ferram.")
        // A barra lateral monta a grade de 2 colunas: sem repetir tipo e com todos os tipos.
        let barra = ChartKind.sidebarAddOrder
        #expect(Set(barra).count == barra.count)
        #expect(Set(ChartKind.allCases).subtracting(barra).isEmpty)
        for kind in ChartKind.allCases {
            #expect(kind.shortTitle.hasSuffix(".") != completos.contains(kind))
            #expect(!kind.shortTitle.isEmpty)
            #expect(!kind.defaultPanelTitle.isEmpty)
            #expect(!kind.symbol.isEmpty)
        }
    }

    @Test func peopleFormatUsesDotSuffixNotation() {
        #expect(TokenFormat.people(0) == "0")
        #expect(TokenFormat.people(999) == "999")
        #expect(TokenFormat.people(1_000) == "1.0k")
        #expect(TokenFormat.people(180_456_000) == "180.5M")
        #expect(TokenFormat.people(1_000_000) == "1.0M")
        #expect(TokenFormat.people(85_641_306_879) == "85.6B")
        #expect(TokenFormat.people(2_000_000_000) == "2.0B")
        #expect(!TokenFormat.people(7_500_000).contains(","))
        #expect(!TokenFormat.people(7_500_000).localizedCaseInsensitiveContains("e"))
    }

    @Test func percentFormatsCoverageWithOneDecimal() {
        #expect(TokenFormat.percent(37, of: 48) == "77.1%")
        #expect(TokenFormat.percent(986, of: 1000) == "98.6%")
        #expect(TokenFormat.people(Int.min) == "-9223372036.9B")
        #expect(TokenFormat.percent(1, of: 200) == "0.5%")
        #expect(TokenFormat.percent(0, of: 100) == "0%")
        #expect(TokenFormat.percent(5, of: 0) == "0%")
    }

    @Test func zcodeParsesModelCompleteWithTrackedModel() throws {
        var model = ""
        let request: [String: Any] = [
            "type": "model_request",
            "timestamp": "2026-09-01T10:00:00Z",
            "payload": ["modelRef": ["modelId": "glm-5.2", "providerId": "zai"]]
        ]
        #expect(try ZcodeLoader.process(line: request, currentModel: &model) == nil)
        #expect(model == "glm-5.2")
        let complete: [String: Any] = [
            "type": "model_complete",
            "timestamp": "2026-09-01T10:00:05Z",
            "payload": [
                "usage": [
                    "inputTokens": 100, "outputTokens": 20, "totalTokens": 120, "cacheReadTokens": 5,
                    "cacheWriteTokens": 5
                ]
            ]
        ]
        let event = try ZcodeLoader.process(line: complete, currentModel: &model)
        #expect(event?.tool == .zcode)
        #expect(event?.model == "glm-5.2")
        #expect(event?.input == 100)
        #expect(event?.output == 20)
        #expect(event?.cache == 10)
        #expect(event?.total == 120)
    }

    @Test func settingsHavePanelDefaults() throws {
        let json = Data("""
        {"theme":"system","collections":[],"activeCollectionID":"00000000-0000-0000-0000-000000000001"}
        """.utf8)
        let settings = try JSONDecoder().decode(AppSettings.self, from: json)
        #expect(settings.defaultColorMode == .brand)
        #expect(!settings.defaultBestFit)
        #expect(settings.defaultChartKind == .line)
        #expect(settings.hideZeroTools)
    }

    @Test func settingsDefaultModelBarLimitIsTwelve() throws {
        let json = Data("""
        {"theme":"system","collections":[],"activeCollectionID":"00000000-0000-0000-0000-000000000001"}
        """.utf8)
        let settings = try JSONDecoder().decode(AppSettings.self, from: json)
        #expect(settings.modelBarLimit == 12)
    }

    @Test func toolOrderFollowsUsageAlphabeticalAndCustom() {
        let tools: [ToolID] = [.claude, .cursor, .codex]
        let usage: (ToolID) -> Int = { tool in
            switch tool {
            case .cursor: 10
            case .claude: 30
            case .codex: 10
            default: 0
            }
        }
        let byUsage = ToolOrder.sorted(tools, mode: .usage, custom: [], usage: usage)
        #expect(byUsage.first == .claude)
        let byName = ToolOrder.sorted(tools, mode: .alphabetical, custom: [], usage: usage)
        #expect(byName == [.claude, .codex, .cursor])
        let custom = ToolOrder.sorted(tools, mode: .custom, custom: ["codex", "cursor", "claude"], usage: usage)
        #expect(custom == [.codex, .cursor, .claude])
    }

    @Test func extractorReadsPromptTokensAndCreatedAt() {
        let object: [String: Any] = [
            "created_at": "2024-01-02T03:04:05Z",
            "usage": ["prompt_tokens": 10, "completion_tokens": 5],
            "model": "x"
        ]
        let event = TokenExtractor.event(tool: .hermes, object: object)
        #expect(event?.input == 10)
        #expect(event?.output == 5)
        #expect(event?.total == 15)
        #expect(event?.model == "x")
    }

    @Test func extraLoaderDoesNotCountParentAndMessageUsageTwice() {
        let date = Date(timeIntervalSince1970: 1_704_166_645)
        let object: [String: Any] = [
            "created_at": "2024-01-02T03:04:05Z",
            "usage": ["prompt_tokens": 10, "completion_tokens": 5],
            "message": [
                "usage": ["prompt_tokens": 10, "completion_tokens": 5]
            ]
        ]
        let events = ExtraJSONLLoader.eventsFromValue(object, tool: .hermes, fallback: date)
        #expect(events.count == 1)
        #expect(events.first?.total == 15)
    }

    @Test func extraLoaderDoesNotRecurseIntoChildArraysWhenParentHasUsage() {
        let date = Date(timeIntervalSince1970: 1_704_166_645)
        let object: [String: Any] = [
            "created_at": "2024-01-02T03:04:05Z",
            "usage": ["prompt_tokens": 10, "completion_tokens": 5],
            "messages": [
                ["created_at": "2024-01-02T03:04:05Z", "usage": ["prompt_tokens": 10, "completion_tokens": 5]]
            ]
        ]
        let events = ExtraJSONLLoader.eventsFromValue(object, tool: .hermes, fallback: date)
        #expect(events.count == 1)
        #expect(events.first?.total == 15)
    }

    @Test func failedLoaderEventsAreKeptFromPreviousCache() {
        // A preservacao real acontece no RefreshState (por ferramenta); aqui o que
        // se trava e a regra do cache: snapshot com falha nao e reutilizado e o
        // carimbo incompleto tambem nao.
        let merged = [TokenEvent(date: Date(), tool: .cursor, input: 8, output: 1, total: 9)]
        let stamps = ["a": FileStamp(path: "a", size: 1, mtime: 1)]
        let incomplete = UsageSnapshot(savedAt: Date(), stamps: stamps, events: merged, failedTools: ["cursor"])
        let complete = UsageSnapshot(
            savedAt: Date(), stamps: stamps, events: merged, failedTools: [], cursorSavedAt: Date())
        #expect(!UsageCache.canReuse(incomplete, stamps: stamps))
        #expect(UsageCache.canReuse(complete, stamps: stamps))
        #expect(!UsageCache.canReuse(complete, stamps: [:]))
    }

    @Test func sqliteErrorHasReadableDescription() {
        #expect(SQLiteError.open("opencode.db").errorDescription?.contains("opencode.db") == true)
        #expect(SQLiteError.busy("opencode.db").errorDescription?.contains("em uso") == true)
        #expect(SQLiteError.prepare("no such table").errorDescription?.contains("no such table") == true)
    }
}

extension AggregationTests {
    @Test func defaultLayoutTicksLogOnlyOnVerticalCharts() {
        let panels = ChartPanel.defaultLayout(available: [.codex])
        let vertical = panels.first { $0.kind == .modelsVertical }
        #expect(vertical?.logScale == true)
        let verticalTool = panels.first { $0.kind == .toolsVertical }
        #expect(verticalTool?.logScale == true)
        for panel in panels where panel.kind != .modelsVertical && panel.kind != .toolsVertical {
            #expect(panel.logScale == false)
        }
    }

    @Test @MainActor func addedVerticalPanelStartsWithLogTicked() {
        let store = UsageStore(settings: AppSettings())
        store.addPanel(kind: .modelsVertical)
        let addedID = store.lastAddedPanelID
        #expect(store.panels.first { $0.id == addedID }?.logScale == true)
        store.addPanel(kind: .line)
        let lineID = store.lastAddedPanelID
        #expect(store.panels.first { $0.id == lineID }?.logScale == false)
    }

    @Test @MainActor func verticalLogMigrationTicksExistingPanelsOnce() {
        var settings = AppSettings()
        settings.panelLayout = PanelLayout(
            panels: [
                ChartPanel(title: "Linha", kind: .line, tools: [.codex], colorMode: .brand),
                ChartPanel(title: "Vertical", kind: .modelsVertical, tools: [.codex], colorMode: .brand)
            ],
            closedPanels: [],
            knownAvailableTools: [.codex]
        )
        let store = UsageStore(settings: settings)
        #expect(store.panels.first { $0.kind == .modelsVertical }?.logScale == true)
        #expect(store.panels.first { $0.kind == .line }?.logScale == false)
        #expect(store.settings.migratedVerticalLog == true)
        #expect(store.settings.panelLayout?.panels.first { $0.kind == .modelsVertical }?.logScale == true)

        // Depois da migracao, o toggle do usuario e respeitado em releituras.
        var unticked = store.settings
        var layout = unticked.panelLayout ?? PanelLayout(panels: [], closedPanels: [], knownAvailableTools: [])
        layout.panels = layout.panels.map { panel in
            var panel = panel
            if panel.kind == .modelsVertical { panel.logScale = false }
            return panel
        }
        unticked.panelLayout = layout
        let reloaded = UsageStore(settings: unticked)
        #expect(reloaded.panels.first { $0.kind == .modelsVertical }?.logScale == false)
    }
}

extension AggregationTests {
    @Test func exportadorEmLoteNasceComSeisLinhasEPersiste() throws {
        let settings = try JSONDecoder().decode(AppSettings.self, from: Data("{}".utf8))
        #expect(settings.exportRows.count == 6)
        #expect(settings.exportRows.allSatisfy { $0.enabled })
        #expect(settings.exportRows.allSatisfy { !$0.grouped })
        var custom = settings
        custom.exportRows[0].grouped = true
        custom.exportRows[0].group = "mensal"
        let data = try JSONEncoder().encode(custom)
        let restored = try JSONDecoder().decode(AppSettings.self, from: data)
        #expect(restored.exportRows[0].group == "mensal")
        #expect(restored.exportRows[0].grouped)
    }

    @Test func nomeDeSaidaDoLoteSegueRegrasECurto() {
        let date = Date(timeIntervalSince1970: 1_790_512_640)
        let single = ExportNaming.batchName(kind: .stackedModels, group: "", at: date)
        #expect(single.hasPrefix("TokenGraph-stackedModels-2026-09-27T"))
        #expect(single.hasSuffix(".png"))
        #expect(!single.contains(" "))
        let grouped = ExportNaming.batchName(kind: .stackedModels, group: "Mensal Modelos!", at: date)
        #expect(grouped.hasPrefix("TokenGraph-Mensal_Modeles".replacingOccurrences(of: "Modeles", with: "Modelos_")))
        #expect(!grouped.contains(" "))
        #expect(!grouped.contains("!"))
    }
}

struct LeaderPerBucketTests {
    @Test func intervaloPadraoSegueOPeriodo() {
        func padrao(dias: Double) -> SampleInterval {
            let fim = Date(timeIntervalSince1970: 1_800_000_000)
            return SampleInterval.leaderDefault(for: fim.addingTimeInterval(-dias * 86_400)...fim)
        }
        #expect(padrao(dias: 1) == .hours4)
        #expect(padrao(dias: 7) == .days1)
        #expect(padrao(dias: 30) == .weeks1)
        #expect(padrao(dias: 90) == .weeks2)
        #expect(padrao(dias: 365) == .weeks4)
        // 4 h fora da escada tambem engrossa quando a barra ficaria fina demais.
        #expect(SampleInterval.legivelParaBarras(
            escolhido: .hours4, janela: 365 * 86_400, ferramentas: 1, largura: 400) != .hours4)
        #expect(SampleInterval.legivelParaBarras(
            escolhido: .hours4, janela: 86_400, ferramentas: 1, largura: 400) == .hours4)
    }

    @Test func escolheOModeloMaisUsadoPorBlocoComDesempateEstavel() {
        let dia1 = Date(timeIntervalSince1970: 0)
        let dia2 = Date(timeIntervalSince1970: 3600)
        let points = [
            ModelPoint(date: dia2, model: "b", tokens: 5), ModelPoint(date: dia1, model: "a", tokens: 3),
            ModelPoint(date: dia1, model: "b", tokens: 9), ModelPoint(date: dia2, model: "a", tokens: 5)
        ]
        let leaders = Aggregation.leaderPerBucket(points)
        #expect(leaders.map(\.model) == ["b", "a"])
        #expect(leaders.map(\.tokens) == [9, 5])
        #expect(leaders.map(\.date) == [dia1, dia2])
    }
}
