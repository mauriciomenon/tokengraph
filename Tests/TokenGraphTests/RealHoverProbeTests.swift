import Foundation
import Testing
@testable import TokenGraphCore

/// Sonda opt-in (TG_HOVER_PROBE=<copia do banco>): custo por frame de hover das series
/// de lider, acumulado e empilhado com "Outros", conta direta contra o cache do UsageStore.
@Test(.enabled(if: ProcessInfo.processInfo.environment["TG_HOVER_PROBE"] != nil)) @MainActor
func realHoverProbe() throws {
    let copy = URL(fileURLWithPath: try #require(ProcessInfo.processInfo.environment["TG_HOVER_PROBE"]))
    #expect(!copy.path.contains("Application Support"))
    let store = UsageStore(settings: AppSettings())
    store.events = try UsageDisplayHistory().read(at: copy)
    let fim = Date()
    let range = fim.addingTimeInterval(-183 * 86_400)...fim
    let tools = Set(ToolID.allCases)
    let frames = 60
    medirFrios(store, range: range, tools: tools)
    for interval in [SampleInterval.days1, .weeks1] {
        // Aquece os caches que ja existiam (base dos dois lados).
        _ = store.stackedModelPoints(range: range, tools: tools, limit: 8, interval: interval)
        _ = store.cumulativeModelBuckets(range: range, tools: tools, limit: 8, interval: interval)
        _ = store.leaderModelBuckets(range: range, tools: tools, interval: interval)
        let direto = ContinuousClock().measure {
            for _ in 0..<frames {
                _ = Aggregation.leaderPerBucket(store.allModelBuckets(range: range, tools: tools, interval: interval))
                _ = Aggregation.cumulativeByModel(
                    store.denseModelBuckets(range: range, tools: tools, limit: 8, interval: interval))
                let top = store.modelBuckets(range: range, tools: tools, limit: 8, interval: interval)
                _ = Aggregation.otherModelPoints(
                    shown: top, buckets: store.buckets(range: range, tools: tools, interval: interval))
            }
        }
        let memo = ContinuousClock().measure {
            for _ in 0..<frames {
                _ = store.leaderModelBuckets(range: range, tools: tools, interval: interval)
                _ = store.cumulativeModelBuckets(range: range, tools: tools, limit: 8, interval: interval)
                _ = store.stackedModelPoints(range: range, tools: tools, limit: 8, interval: interval)
            }
        }
        // O que continua no body do empilhado: ordem unica, segmentos e datas do hover.
        let pontos = store.stackedModelPoints(range: range, tools: tools, limit: 8, interval: interval)
        let nomes = Array(Set(pontos.map(\.model))).sorted()
        let resto = ContinuousClock().measure {
            for _ in 0..<frames {
                let ordenados = Aggregation.stackedOrder(pontos, name: \.model, order: nomes, date: \.date)
                _ = Aggregation.stackedSegments(ordenados, date: \.date, name: \.model, tokens: \.tokens, gap: 1)
                _ = Array(Set(ordenados.map(\.date))).sorted()
            }
        }
        print("HOVER|\(interval.rawValue)|\(store.events.count) eventos|\(frames) frames|direto \(direto)|memo \(memo)"
            + "|resto do empilhado \(resto)|\(pontos.count) pontos")
    }
}

/// Custo frio (primeiro desenho apos recarga) de cada agregacao de modelo, na ordem em que os paineis pedem.
@MainActor
private func medirFrios(_ store: UsageStore, range: ClosedRange<Date>, tools: Set<ToolID>) {
    let frios: [(String, () -> Void)] = [
        ("totals", { _ = store.totals(range: range, tools: tools) }),
        ("modelBars", { _ = store.modelBars(range: range, tools: tools, limit: 8) }),
        ("allModelStats", { _ = store.allModelStats(range: range, tools: tools) }),
        ("allModelBuckets", { _ = store.allModelBuckets(range: range, tools: tools, interval: .days1) }),
        ("modelBuckets", { _ = store.modelBuckets(range: range, tools: tools, limit: 8, interval: .days1) }),
        ("buckets", { _ = store.buckets(range: range, tools: tools, interval: .days1) })
    ]
    _ = store.modelEvents
    for (nome, conta) in frios {
        print("FRIO|\(nome)|\(ContinuousClock().measure(conta))")
    }
}
