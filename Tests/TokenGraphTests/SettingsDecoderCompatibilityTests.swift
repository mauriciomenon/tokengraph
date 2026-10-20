import Foundation
import Testing
@testable import TokenGraphCore

struct SettingsDecoderCompatibilityTests {
    @Test func conservaPreferenciasEOrdemExplicitamenteVazia() throws {
        var settings = AppSettings(
            theme: .githubDark, showSidebarTools: false, toolSort: .alphabetical,
            modelBarLimit: 8, heatmapHoverTop: 5, defaultColorMode: .fire,
            defaultBestFit: true, defaultChartKind: .stackedModels,
            disabledTools: ["cursor"], enabledTools: ["codex"], disabledModels: ["gpt-test"],
            modelSort: .alphabetical, toolVisibleCount: 7, modelVisibleCount: 9,
            skillVisibleCount: 24, autoRefreshMinutes: 15, hideZeroTools: false,
            periodPreset: .custom, customPeriodFrom: Date(timeIntervalSince1970: 100),
            customPeriodTo: Date(timeIntervalSince1970: 200), migratedVerticalLog: true,
            migratedNoPinkColors: true, customPanelOrder: ["heatmap", "line"])
        settings.customToolOrder = []
        let restored = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(settings))
        #expect(restored == settings)
    }

    @Test func conservaLimitesEMigracaoDeModelosDoDecoderAnterior() throws {
        let data = Data("""
        {"customToolOrder":[],"modelBarLimit":999,"heatmapHoverTop":-1,"toolVisibleCount":-1,\
        "modelVisibleCount":999,"skillVisibleCount":999,"autoRefreshMinutes":9,\
        "disabledModels":["swe-2"],"exportRows":[],"toolSort":"custom"}
        """.utf8)
        let settings = try JSONDecoder().decode(AppSettings.self, from: data)
        #expect(settings.customToolOrder.isEmpty)
        #expect(settings.modelBarLimit == 12)
        #expect(settings.heatmapHoverTop == 0)
        #expect(settings.toolVisibleCount == 0)
        #expect(settings.modelVisibleCount == 50)
        #expect(settings.skillVisibleCount == 50)
        #expect(settings.autoRefreshMinutes == nil)
        #expect(settings.disabledModels == ["swe-2 (kimi k3)"])
        #expect(settings.exportRows.count == 6)
        #expect(settings.exportRows.allSatisfy { $0.enabled && !$0.grouped })
        #expect(settings.toolSort == .usage)
    }
}

@MainActor
struct AutoRefreshDefaultTests {
    @Test func padraoE1hEZeroDesliga() throws {
        let store = UsageStore(settings: AppSettings())
        #expect(store.effectiveAutoRefreshMinutes == 60)
        store.settings.autoRefreshMinutes = 0
        #expect(store.effectiveAutoRefreshMinutes == nil)
        let restored = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(store.settings))
        #expect(restored.autoRefreshMinutes == 0)
    }
}
