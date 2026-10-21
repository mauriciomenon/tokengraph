import Foundation
import Testing
@testable import TokenGraphCore

extension AggregationTests {
    @Test func insightsCountStreaksAndTopModel() {
        let day = Date(timeIntervalSince1970: 1_800_000_000)
        let calendar = Calendar(identifier: .gregorian)
        let start = calendar.startOfDay(for: day)
        let dayZero = start
        let dayOne = calendar.date(byAdding: .day, value: 1, to: start) ?? start
        let dayTwo = calendar.date(byAdding: .day, value: 2, to: start) ?? start
        let dayFive = calendar.date(byAdding: .day, value: 5, to: start) ?? start
        let events = [
            TokenEvent(date: dayZero, tool: .codex, model: "gpt-5.6-sol-20260101", input: 10, output: 1, total: 11),
            TokenEvent(date: dayOne, tool: .codex, model: "gpt-5.6-sol", input: 20, output: 2, total: 22),
            TokenEvent(date: dayTwo, tool: .codex, model: "other", input: 1, output: 1, total: 2),
            TokenEvent(date: dayFive, tool: .codex, model: "gpt-5.6-sol", input: 5, output: 1, total: 6),
            TokenEvent(date: dayOne, tool: .codex, model: "claude-sonnet", input: 8, output: 1, total: 9),
            TokenEvent(date: dayTwo, tool: .codex, model: "gemini-pro", input: 7, output: 1, total: 8),
            TokenEvent(date: dayZero, tool: .codex, model: "qwen", input: 4, output: 1, total: 5)
        ]
        let range = dayZero...dayFive
        let info = Aggregation.insights(events: events, range: range, tools: [.codex], now: dayFive, calendar: calendar)
        #expect(info.mostUsed?.name == "gpt-5.6-sol")
        #expect(info.topModels.count == 4)
        #expect(info.recentWindowDays == 5) // d0...d5 = 5 dias de duração
        #expect(info.longestStreak == 3)
        #expect(info.currentStreak == 1)
        let farFuture = dayFive.addingTimeInterval(86400 * 400)
        let historical = Aggregation.insights(
            events: events, range: range, tools: [.codex], now: farFuture, calendar: calendar)
        #expect(historical.recentUsed?.name == "gpt-5.6-sol")
        #expect(historical.recentWindowDays == 5)
    }

    @Test func modelBarsGroupByNameAndSortByTokens() {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let events = [
            TokenEvent(date: start, tool: .cursor, model: "gpt-5", input: 10, output: 1, total: 11),
            TokenEvent(date: start, tool: .claude, model: "gpt-5", input: 20, output: 2, total: 22),
            TokenEvent(date: start, tool: .cursor, model: "sonnet", input: 5, output: 1, total: 6),
            TokenEvent(date: start, tool: .cursor, model: "  ", input: 1, output: 1, total: 2)
        ]
        let rows = Aggregation.modelBars(
            events: events, range: start...start.addingTimeInterval(60), tools: [.cursor, .claude])
        #expect(rows.first?.name == "gpt-5")
        #expect(rows.first?.tokens == 33)
        #expect(!rows.contains { $0.name == "sem modelo" })
        #expect(rows.count == 2)
    }

    @Test func modelBarsNormalizeProvidersAndDropNulls() {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let events = [
            TokenEvent(date: start, tool: .omp, model: "zai-org/GLM-5.2", input: 10, output: 1, total: 11),
            TokenEvent(date: start, tool: .omp, model: "glm-5.2", input: 20, output: 2, total: 22),
            TokenEvent(date: start, tool: .omp, model: "GLM-5.2:free", input: 5, output: 1, total: 6),
            TokenEvent(date: start, tool: .codex, model: "", input: 100, output: 1, total: 101),
            TokenEvent(date: start, tool: .cursor, model: "cursor/auto", input: 7, output: 1, total: 8),
            TokenEvent(date: start, tool: .codex, model: "gpt-5.6-sol-20260101", input: 3, output: 1, total: 4)
        ]
        let rows = Aggregation.modelBars(
            events: events, range: start...start.addingTimeInterval(60), tools: [.omp, .codex, .cursor])
        #expect(rows.first?.name == "glm-5.2")
        #expect(rows.first?.tokens == 39)
        #expect(rows.contains { $0.name == "cursor/auto" && $0.tokens == 8 })
        #expect(rows.contains { $0.name == "gpt-5.6-sol" && $0.tokens == 4 })
        #expect(rows.count == 3)
    }

    /// "Visivel N" desenha os N maiores, mesmo os pequenos (o corte de 1%
    /// fazia o painel mostrar 4 com 6 pedidos).
    @Test func modelBarsDesenhaExatamenteOVisivelPedido() {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        var events = [TokenEvent(date: start, tool: .codex, model: "grande", input: 10_000, output: 0, total: 10_000)]
        for index in 0..<20 {
            events.append(
                TokenEvent(date: start, tool: .codex, model: "nano-\(index)", input: 10, output: 0, total: 10))
        }
        let rows = Aggregation.modelBars(
            events: events, range: start...start.addingTimeInterval(60), tools: [.codex], limit: 6)
        #expect(rows.count == 6)
        #expect(rows.first?.name == "grande")
    }

    @Test func modelBucketsTrackTopModelsOverTime() {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let events = [
            TokenEvent(date: start, tool: .codex, model: "gpt-5", input: 10, output: 1, total: 11),
            TokenEvent(
                date: start.addingTimeInterval(86400), tool: .codex, model: "gpt-5", input: 20, output: 2, total: 22),
            TokenEvent(date: start, tool: .codex, model: "glm-5.2", input: 5, output: 1, total: 6),
            TokenEvent(date: start, tool: .codex, model: "", input: 100, output: 1, total: 101)
        ]
        let topModels = Set(
            Aggregation.modelBars(
                events: events, range: start...start.addingTimeInterval(90000), tools: [.codex], limit: 12
            ).map(\.name))
        let points = Aggregation.modelBuckets(
            events: events, range: start...start.addingTimeInterval(90000), tools: [.codex], topModels: topModels)
        #expect(points.allSatisfy { $0.model == "gpt-5" || $0.model == "glm-5.2" })
        #expect(points.filter { $0.model == "gpt-5" }.count == 2)
        #expect(points.contains { $0.model == "glm-5.2" && $0.tokens == 6 })
    }

    @Test func modelBarsRespectLimit() {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let events = (0..<8).map { index in
            TokenEvent(date: start, tool: .codex, model: "modelo-\(index)", input: 1_000, output: 0, total: 1_000)
        }
        let range = start...start.addingTimeInterval(60)
        let full = Aggregation.modelBars(events: events, range: range, tools: [.codex])
        #expect(full.count == 8)
        let limited = Aggregation.modelBars(events: events, range: range, tools: [.codex], limit: 5)
        #expect(limited.count == 5)
    }

    @Test func denseModelPointsGoToZeroAcrossEmptySlots() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let hour0 = calendar.date(from: DateComponents(year: 2026, month: 7, day: 1, hour: 10))!
        let hour2 = calendar.date(from: DateComponents(year: 2026, month: 7, day: 1, hour: 12))!
        let hour1 = calendar.date(from: DateComponents(year: 2026, month: 7, day: 1, hour: 11))!
        let range = hour0...hour2.addingTimeInterval(3599)
        let sparse = [
            ModelPoint(date: hour0, model: "gpt", tokens: 40),
            ModelPoint(date: hour2, model: "gpt", tokens: 10)
        ]
        let dense = Aggregation.denseModelPoints(from: sparse, range: range, models: ["gpt"], calendar: calendar)
        let byDate = Dictionary(uniqueKeysWithValues: dense.map { ($0.date, $0.tokens) })
        #expect(byDate[hour0] == 40)
        #expect(byDate[hour1] == 0)
        #expect(byDate[hour2] == 10)
    }
    @Test func modelCutoffIncludesUnnamedTokensOnlyInSelectedPeriodAndTools() {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let events = [
            TokenEvent(date: start, tool: .codex, model: "", input: 989, output: 0, total: 989),
            TokenEvent(date: start, tool: .codex, model: "tiny", input: 1, output: 0, total: 1),
            TokenEvent(date: start, tool: .codex, model: "edge", input: 10, output: 0, total: 10),
            TokenEvent(date: start, tool: .claude, model: "", input: 99999, output: 0, total: 99999),
            TokenEvent(date: start.addingTimeInterval(-1), tool: .codex, input: 99999, output: 0, total: 99999)
        ]
        let rows = Aggregation.modelBars(events: events, range: start...start, tools: [.codex])
        #expect(rows.map(\.name) == ["edge", "tiny"])
        #expect(rows.first?.tokens == 10)
    }

}

extension AggregationTests {
    @Test func modelBarsPinnedIncludeModelsBelowCutoffAndLimit() {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let events = [
            TokenEvent(date: start, tool: .cursor, model: "gpt-5", input: 999, output: 1, total: 1000),
            TokenEvent(date: start, tool: .cursor, model: "sonnet", input: 19, output: 1, total: 20),
            TokenEvent(date: start, tool: .cursor, model: "raro", input: 4, output: 1, total: 5)
        ]
        let range = start...start.addingTimeInterval(60)
        let plain = Aggregation.modelBars(events: events, range: range, tools: [.cursor])
        #expect(plain.map(\.name) == ["gpt-5", "sonnet", "raro"])

        let withRare = Aggregation.modelBars(events: events, range: range, tools: [.cursor], pinned: ["raro"])
        #expect(withRare.map(\.name) == ["gpt-5", "sonnet", "raro"])

        let limited = Aggregation.modelBars(events: events, range: range, tools: [.cursor], limit: 1)
        #expect(limited.map(\.name) == ["gpt-5"])

        let pinnedBeyondLimit = Aggregation.modelBars(
            events: events, range: range, tools: [.cursor], limit: 1, pinned: ["sonnet"]
        )
        #expect(pinnedBeyondLimit.map(\.name) == ["gpt-5", "sonnet"])
    }

    @Test func allModelBarsListEveryModelWithoutCutoff() {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let events = [
            TokenEvent(date: start, tool: .cursor, model: "gpt-5", input: 999, output: 1, total: 1000),
            TokenEvent(date: start, tool: .cursor, model: "raro", input: 4, output: 1, total: 5)
        ]
        let rows = Aggregation.allModelBars(
            events: events, range: start...start.addingTimeInterval(60), tools: [.cursor]
        )
        #expect(rows.map(\.name) == ["gpt-5", "raro"])
    }
}

extension AggregationTests {
    @Test func esforcoParenteticoPreservaFamiliaVersaoEAnotacoes() {
        let casos = [
            "Gemini 3.8 Flash (High)": "gemini 3.8 flash",
            "Gemini 3.8 Flash-high (fast)": "gemini 3.8 flash",
            "Gemini 3.8 Flash (high)-fast": "gemini 3.8 flash",
            "Gemini 3.8 Flash ( HIGH ) (low)": "gemini 3.8 flash",
            "Gemini 3.8 Pro (High)": "gemini 3.8 pro",
            "Gemini 3.9 Flash (High)": "gemini 3.9 flash",
            "modelo (flash)": "modelo (flash)",
            "modelo (high) beta": "modelo (high) beta",
            "swe-2 (kimi k3)": "swe-2 (kimi k3)",
            "(high)": "(high)",
            "-high": "-high"
        ]
        for (bruto, esperado) in casos {
            #expect(Aggregation.normalizedModel(bruto) == esperado)
        }
    }

    @Test func barrasAgrupamEsforcoParenteticoEPreservamFixadosAntigos() {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let events = [
            TokenEvent(date: start, tool: .agy, model: "Gemini 3.8 Flash (High)", input: 90, output: 10, total: 100),
            TokenEvent(date: start, tool: .agy, model: "Gemini 3.8 Flash", input: 90, output: 10, total: 100),
            TokenEvent(date: start, tool: .agy, model: "Gemini 3.8 Pro", input: 9900, output: 100, total: 10000),
            TokenEvent(date: start, tool: .agy, model: "Gemini 3.9 Flash", input: 1, output: 0, total: 1)
        ]
        let range = start...start.addingTimeInterval(60)
        let all = Aggregation.allModelBars(events: events, range: range, tools: [.agy])
        #expect(all.map(\.name) == ["gemini 3.8 pro", "gemini 3.8 flash", "gemini 3.9 flash"])
        #expect(all.first { $0.name == "gemini 3.8 flash" }?.tokens == 200)
        let panel = Aggregation.modelBars(
            events: events, range: range, tools: [.agy], limit: 1,
            pinned: ["gemini 3.8 flash (high)", "gemini 3.9 flash (low)"]
        )
        #expect(panel.map(\.name) == all.map(\.name))
    }

    @Test func modelBarsAgrupamVariantesDeEsforcoDoMesmoModelo() {
        // Nomes reais do uso do usuario: Cursor e Devin exploram sufixos de
        // esforco do mesmo modelo base, inclusive combinados (high-fast).
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let events = [
            TokenEvent(date: start, tool: .cursor, model: "cursor-grok-4.5-high", input: 99, output: 1, total: 100),
            TokenEvent(date: start, tool: .cursor, model: "cursor-grok-4.5-low", input: 9, output: 1, total: 10),
            TokenEvent(date: start, tool: .cursor, model: "cursor-grok-4.5-medium-fast", input: 4, output: 1, total: 5),
            TokenEvent(date: start, tool: .cursor, model: "cursor-grok-4.6-xhigh", input: 49, output: 1, total: 50),
            TokenEvent(date: start, tool: .cursor, model: "cursor-grok-4.6", input: 6, output: 1, total: 7),
            TokenEvent(date: start, tool: .cursor, model: "claude-opus-5-thinking-high", input: 19, output: 1,
                total: 20),
            TokenEvent(date: start, tool: .cursor, model: "claude-opus-5", input: 2, output: 1, total: 3),
            TokenEvent(date: start, tool: .devin, model: "swe-2-max", input: 29, output: 1, total: 30),
            TokenEvent(date: start, tool: .devin, model: "swe-2-high", input: 8, output: 1, total: 9),
            TokenEvent(date: start, tool: .cursor, model: "kimi-k3-max", input: 7, output: 1, total: 8),
            TokenEvent(date: start, tool: .cursor, model: "kimi-k3-high", input: 1, output: 1, total: 2),
            TokenEvent(date: start, tool: .cursor, model: "gpt-5.3-codex-high", input: 39, output: 1, total: 40)
        ]
        let rows = Aggregation.modelBars(
            events: events, range: start...start.addingTimeInterval(60), tools: [.cursor, .devin]
        )
        let byName = Dictionary(uniqueKeysWithValues: rows.map { ($0.name, $0.tokens) })
        #expect(byName["cursor-grok-4.5"] == 115)
        #expect(byName["cursor-grok-4.6"] == 57)
        #expect(byName["claude-opus-5"] == 23)
        #expect(byName["swe-2 (kimi k3)"] == 39)
        #expect(byName["kimi-k3"] == 10)
        #expect(byName["gpt-5.3-codex"] == 40)
        #expect(!byName.keys.contains("swe-2-high"))
        #expect(!byName.keys.contains("cursor-grok-4.5-medium-fast"))
    }

    @Test func modelBarsMantemModelosDistintosDaMesmaFamiliaSeparados() {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let events = [
            TokenEvent(date: start, tool: .omp, model: "glm-5.3", input: 99, output: 1, total: 100),
            TokenEvent(date: start, tool: .omp, model: "glm-5.3-flash", input: 49, output: 1, total: 50),
            TokenEvent(date: start, tool: .codex, model: "gpt-6-luna", input: 9, output: 1, total: 10),
            TokenEvent(date: start, tool: .codex, model: "gpt-6-sol", input: 9, output: 1, total: 10),
            TokenEvent(date: start, tool: .codex, model: "gpt-6-astra", input: 4, output: 1, total: 5),
            TokenEvent(date: start, tool: .claude, model: "claude-4.5-sonnet", input: 9, output: 1, total: 10),
            TokenEvent(date: start, tool: .devin, model: "swe-1-6-slow", input: 6, output: 0, total: 6)
        ]
        let rows = Aggregation.modelBars(
            events: events, range: start...start.addingTimeInterval(60), tools: [.omp, .codex, .claude, .devin]
        )
        let names = Set(rows.map(\.name))
        #expect(names.contains("glm-5.3"))
        #expect(names.contains("glm-5.3-flash"))
        #expect(names.isSuperset(of: ["gpt-6-luna", "gpt-6-sol", "gpt-6-astra"]))
        #expect(names.contains("claude-4.5-sonnet"))
        #expect(names.contains("swe-1.6"))
        #expect(!names.contains("glm-5.3-"))
    }

    /// Rota Devin grava a versao com hifen: junta com a grafia com ponto das outras
    /// ferramentas, sem mexer em nome de duas palavras nem em sufixo de data.
    @Test func versaoComHifenDoDevinJuntaComAGrafiaComPonto() {
        let casos = [
            ("glm-5-3-max", "glm-5.3"), ("glm-5-3-flash-high", "glm-5.3-flash"), ("grok-4-7-xhigh", "grok-4.7"),
            ("gemini-3-8-flash-medium", "gemini-3.8-flash"), ("swe-1-6-slow", "swe-1.6"),
            ("claude-opus-5-5", "claude-opus-5-5"), ("gpt-4-1106-preview", "gpt-4-1106-preview"),
            ("glm-5.3", "glm-5.3"), ("swe-2", "swe-2 (kimi k3)"),
            ("deepseek-v4-1-flash", "deepseek-v4-1-flash")
        ]
        for (cru, esperado) in casos {
            #expect(Aggregation.normalizedModel(cru) == esperado, "\(cru)")
        }
        // A identidade gravada no banco nao muda (fingerprint de linha sem id da fonte).
        #expect(Aggregation.identityModel("glm-5-3-max") == "glm-5-3")
    }

    /// Ordem canonica das cores: uso decrescente, nome no empate; sem nome e
    /// sem tokens ficam de fora.
    @Test func ordemCanonicaDeModelosPorUsoEDepoisNome() {
        let agora = Date(timeIntervalSince1970: 1_700_000_000)
        func evento(_ modelo: String, _ total: Int) -> TokenEvent {
            TokenEvent(date: agora, tool: .codex, model: modelo, input: total, output: 0, total: total)
        }
        let ordem = Aggregation.canonicalModelOrder(events: [
            evento("beta", 10), evento("alfa", 10), evento("gama", 30), evento("", 99), evento("zero", 0)
        ])
        #expect(ordem == ["gama", "alfa", "beta"])
    }

    @Test func fornecedorSeparadoPorPontoSaiDoNomeSemMudarIdentidade() throws {
        #expect(Aggregation.normalizedModel("moonshotai.kimi-k2.5") == "kimi-k2.5")
        #expect(Aggregation.identityModel("moonshotai.kimi-k2.5") == "moonshotai.kimi-k2.5")
        #expect(Aggregation.normalizedModel("moonshotai/kimi-k2.7-code") == "kimi-k2.7-code")
        #expect(Aggregation.normalizedModel("qwen3.5-plus") == "qwen3.5-plus")
        #expect(Aggregation.normalizedModel("Gemini 3.1 Pro (High)") == "gemini 3.1 pro")
        #expect(Aggregation.normalizedModel("deepseek-v4.1-flash") == "deepseek-v4.1-flash")
        #expect(Aggregation.normalizedModel("meituan/longcat-2.5-preview:free") == "longcat-2.5-preview")
        #expect(Aggregation.normalizedModel("stepfun/step-3.7-flash:free") == "step-3.7-flash")
        #expect(Aggregation.normalizedModel("accounts/fireworks/models/glm-5p1") == "glm-5p1")
        #expect(Aggregation.normalizedModel("cursor/auto") == "cursor/auto")
        #expect(Aggregation.normalizedModel("~typesafe/jev-latest") == "~typesafe/jev-latest")
        // Linha do Bito sem id da fonte: a chave e o fingerprint, que nao pode mudar.
        let bito = TokenEvent(
            date: Date(timeIntervalSince1970: 1_791_000_000), tool: .bito, model: "moonshotai.kimi-k2.5",
            input: 10, output: 2, total: 12)
        #expect(try UsageIdentity.fingerprint(bito)
            == UsageIdentity.fingerprint(bito, normalizedModel: "moonshotai.kimi-k2.5"))
    }
}
