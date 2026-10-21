import Foundation

/// Series dos graficos de origem: cada evento entra numa faixa pela classe
/// (preset simples) ou pela classe com o nome do proxy e da automacao (preset
/// detalhado). A soma das faixas de uma barra e o total da barra.
extension Aggregation {
    public static func originSeriesName(_ origin: UsageOrigin, detailed: Bool) -> String {
        detailed ? origin.detailTitle : origin.kind.title
    }

    public static func originBuckets(
        events: [TokenEvent], range: ClosedRange<Date>, tools: Set<ToolID>, detailed: Bool,
        calendar: Calendar = .current, interval: SampleInterval? = nil
    ) -> [ModelPoint] {
        let intervalo = interval ?? SampleInterval.automatic(for: range)
        var floorCache = FloorCache(calendar: calendar)
        var names: [String?: String] = [:]
        var totals: [OriginBucketKey: Int] = [:]
        for event in lazyFiltered(events, range: range, tools: tools) {
            let stored = event.storedUsageOrigin
            let name: String
            if let known = names[stored] {
                name = known
            } else {
                name = originSeriesName(UsageOrigin(stored: stored), detailed: detailed)
                names[stored] = name
            }
            let floored = blockFloor(for: event.date, interval: intervalo, calendar: calendar, cache: &floorCache)
            totals[OriginBucketKey(date: floored, name: name), default: 0] += event.total
        }
        return totals
            .map { ModelPoint(date: max($0.key.date, range.lowerBound), model: $0.key.name, tokens: $0.value) }
            .sorted { $0.date != $1.date ? $0.date < $1.date : $0.model < $1.model }
    }

    /// Totais do periodo por classe de origem (secao Origem da barra lateral).
    public static func originTotals(
        events: [TokenEvent], range: ClosedRange<Date>
    ) -> [UsageOrigin.Kind: TokenTotals] {
        var totals: [UsageOrigin.Kind: TokenTotals] = [:]
        for event in events where range.contains(event.date) {
            let kind = UsageOrigin(stored: event.storedUsageOrigin).kind
            var current = totals[kind] ?? TokenTotals()
            current.input += event.input
            current.output += event.output
            current.total += event.total
            current.eventCount += 1
            totals[kind] = current
        }
        return totals
    }

    /// Ordem das faixas: as quatro classes na ordem fixa; no detalhado, dentro
    /// de cada classe, do maior para o menor consumo.
    public static func originLegendOrder(_ points: [ModelPoint]) -> [String] {
        var byName: [String: Int] = [:]
        for point in points { byName[point.model, default: 0] += point.tokens }
        func rank(_ name: String) -> Int {
            UsageOrigin.Kind.allCases.firstIndex(of: UsageOrigin.kind(ofSeries: name)) ?? 0
        }
        return byName.keys.sorted {
            let left = rank($0), right = rank($1)
            if left != right { return left < right }
            if byName[$0] != byName[$1] { return byName[$0]! > byName[$1]! }
            return $0 < $1
        }
    }

}

extension Aggregation {
    /// Acumulado por modelo: cada ponto passa a ser a soma do modelo do inicio
    /// do periodo ate ele. Entrada densa (todos os blocos de cada modelo), entao
    /// a curva so cresce e o ultimo ponto e o total do modelo no periodo.
    public static func cumulativeByModel(_ points: [ModelPoint]) -> [ModelPoint] {
        var running: [String: Int] = [:]
        return points.sorted { $0.date != $1.date ? $0.date < $1.date : $0.model < $1.model }.map { point in
            let total = (running[point.model] ?? 0) + point.tokens
            running[point.model] = total
            return ModelPoint(date: point.date, model: point.model, tokens: total)
        }
    }

    /// "Outros" de cada bloco: total do bloco (todas as ferramentas) menos o que os
    /// modelos exibidos ja somam. Bloco sem resto nao gera ponto; saida em ordem de data.
    public static func otherModelPoints(shown: [ModelPoint], buckets: [TimeBucket]) -> [ModelPoint] {
        var restByDate = [Date: Int]()
        for bucket in buckets { restByDate[bucket.date, default: 0] += bucket.tokens }
        for point in shown { restByDate[point.date, default: 0] -= point.tokens }
        return restByDate.filter { $0.value > 0 }.sorted { $0.key < $1.key }
            .map { ModelPoint(date: $0.key, model: "Outros", tokens: $0.value) }
    }
}

private struct OriginBucketKey: Hashable {
    var date: Date
    var name: String
}
