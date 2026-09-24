import Foundation
import Testing
@testable import TokenGraphCore

struct PeriodPresetTests {
    @Test func currentPeriodsStartAtLocalMidnight() throws {
        let calendar = Calendar.current
        let now = try #require(calendar.date(
            from: DateComponents(year: 2026, month: 9, day: 24, hour: 15, minute: 30)
        ))
        let today = Aggregation.range(preset: .today, from: now, to: now, now: now, calendar: calendar)
        #expect(today.lowerBound == calendar.startOfDay(for: now))
        #expect(today.upperBound == now)

        let month = Aggregation.range(preset: .currentMonth, from: now, to: now, now: now, calendar: calendar)
        let monthStart = try #require(calendar.date(from: DateComponents(year: 2026, month: 9, day: 1)))
        #expect(month.lowerBound == monthStart)

        let year = Aggregation.range(preset: .currentYear, from: now, to: now, now: now, calendar: calendar)
        let yearStart = try #require(calendar.date(from: DateComponents(year: 2026, month: 1, day: 1)))
        #expect(year.lowerBound == yearStart)
    }

    @Test func todayRangeKeepsMidnightWhenDayAdvances() throws {
        let calendar = Calendar.current
        let morning = try #require(calendar.date(
            from: DateComponents(year: 2026, month: 9, day: 24, hour: 8)
        ))
        let evening = try #require(calendar.date(
            from: DateComponents(year: 2026, month: 9, day: 24, hour: 20)
        ))
        let early = Aggregation.range(preset: .today, from: morning, to: morning, now: morning, calendar: calendar)
        let late = Aggregation.range(preset: .today, from: evening, to: evening, now: evening, calendar: calendar)
        #expect(early.lowerBound == late.lowerBound)
        #expect(early.lowerBound == calendar.startOfDay(for: morning))
    }

    @Test func legacyPresetRawValuesMigrate() throws {
        let decoder = JSONDecoder()
        let mappings: [(String, PeriodPreset)] = [
            ("day", .last24h), ("week", .last7d), ("month", .last30d), ("year", .last365d),
            ("last7d", .last7d), ("custom", .custom)
        ]
        for (raw, expected) in mappings {
            let preset = try decoder.decode(PeriodPreset.self, from: Data(#""\#(raw)""#.utf8))
            #expect(preset == expected)
        }
        let unknown = try decoder.decode(PeriodPreset.self, from: Data(#""whatever""#.utf8))
        #expect(unknown == .last7d)
        let encoded = try JSONEncoder().encode(PeriodPreset.today)
        #expect(String(bytes: encoded, encoding: .utf8) == #""today""#)
    }

    @Test @MainActor func pinnedModelsToggleAndLegacyPanelDecode() throws {
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        let panel = try #require(store.panels.first { $0.kind == .models })
        let moment = store.range.upperBound.addingTimeInterval(-60)
        store.events = [
            TokenEvent(date: moment, tool: .codex, model: "gpt-5", input: 999, output: 1, total: 1000),
            TokenEvent(date: moment, tool: .codex, model: "raro", input: 4, output: 1, total: 5)
        ]
        let range = store.range
        let tools = store.plottedTools(in: panel, range: range)
        #expect(!store.modelBars(range: range, tools: tools, limit: 12).contains { $0.name == "raro" })
        store.togglePinnedModel("raro", in: panel.id)
        let pinned = store.panels.first { $0.id == panel.id }?.pinnedModels ?? []
        #expect(pinned == ["raro"])
        #expect(store.modelBars(range: range, tools: tools, limit: 12, pinned: pinned)
            .contains { $0.name == "raro" })
        store.togglePinnedModel("raro", in: panel.id)
        #expect(store.panels.first { $0.id == panel.id }?.pinnedModels.isEmpty == true)

        let legacy = """
        {"id":"\(UUID().uuidString)","title":"Antigo","kind":"models","tools":["codex"],
        "colorMode":"brand","scalePreset":"day"}
        """
        let decoded = try JSONDecoder().decode(ChartPanel.self, from: Data(legacy.utf8))
        #expect(decoded.pinnedModels.isEmpty)
        #expect(decoded.scalePreset == .last24h)
    }
}

extension PeriodPresetTests {
    @Test @MainActor func periodosCorrentesReancoramNaViradaDoDia() throws {
        let calendar = Calendar.current
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        store.applyPreset(.today)
        let hoje = try #require(calendar.date(
            from: DateComponents(year: 2026, month: 9, day: 24, hour: 23, minute: 50)
        ))
        store.customFrom = calendar.startOfDay(for: hoje)
        store.customTo = hoje
        let amanha = hoje.addingTimeInterval(11 * 3600)
        store.slideCurrentPeriodIfNeeded(now: amanha, calendar: calendar)
        #expect(store.customFrom == calendar.startOfDay(for: amanha))
        #expect(store.customTo == amanha)

        // Sem virada de dia o range travado permanece, tambem para janelas moveis.
        let depois = hoje.addingTimeInterval(300)
        store.applyPreset(.today)
        store.customFrom = calendar.startOfDay(for: hoje)
        store.customTo = hoje
        store.slideCurrentPeriodIfNeeded(now: depois, calendar: calendar)
        #expect(store.customFrom == calendar.startOfDay(for: hoje))
        store.applyPreset(.last7d)
        store.customFrom = hoje.addingTimeInterval(-7 * 86400)
        store.customTo = hoje
        store.slideCurrentPeriodIfNeeded(now: amanha, calendar: calendar)
        #expect(store.customFrom == hoje.addingTimeInterval(-7 * 86400))
    }

    @Test func last24hUsaJanelaFixaDeSegundos() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let range = Aggregation.range(preset: .last24h, from: now, to: now, now: now)
        #expect(range.upperBound.timeIntervalSince(range.lowerBound) == 86400)
    }
}

extension PeriodPresetTests {
    @Test func ordemDoMenuAgrupaCorrentesAntesDoPersonalizado() {
        // O seletor da sidebar e a escala propria dos paineis seguem allCases:
        // moveis primeiro, correntes agrupadas no fim, antes de Personalizado.
        #expect(PeriodPreset.allCases.map(\.rawValue) == [
            "today", "last24h", "last7d", "fifteenDays", "last30d",
            "threeMonths", "sixMonths", "last365d", "currentMonth", "currentYear", "custom"
        ])
    }
}
