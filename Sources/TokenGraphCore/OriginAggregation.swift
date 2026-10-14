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
        var floorCache: [Double: Date] = [:]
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
            UsageOrigin.Kind.allCases.firstIndex { kind in
                name == kind.title || name.hasPrefix(kind == .proxyAutomation ? "Proxy " : kind.title + ":")
            } ?? 0
        }
        return byName.keys.sorted {
            let left = rank($0), right = rank($1)
            if left != right { return left < right }
            if byName[$0] != byName[$1] { return byName[$0]! > byName[$1]! }
            return $0 < $1
        }
    }

    /// Cor da faixa: a da classe; no detalhado, um tom da classe por nome
    /// (estavel entre execucoes, sem depender da ordem de chegada).
    public static func originHex(_ name: String) -> UInt32 {
        let kind = UsageOrigin.Kind.allCases.first { name == $0.title }
            ?? (name.hasPrefix("Automação:") ? .automation
                : name.hasPrefix("Proxy:") ? .proxy
                : name.hasPrefix("Proxy ") ? .proxyAutomation : .direct)
        guard name != kind.title else { return kind.hex }
        let shades: [UsageOrigin.Kind: [UInt32]] = [
            .automation: [0xF59E0B, 0xD97706, 0xFBBF24, 0xB45309, 0xFCD34D],
            .proxy: [0x8B5CF6, 0x7C3AED, 0xA78BFA, 0x6D28D9, 0xC4B5FD],
            .proxyAutomation: [0xEF4444, 0xDC2626, 0xF87171, 0xB91C1C, 0xFCA5A5]
        ]
        let palette = shades[kind] ?? [kind.hex]
        var hash: UInt32 = 2_166_136_261
        for byte in name.utf8 { hash = (hash ^ UInt32(byte)) &* 16_777_619 }
        return palette[Int(hash % UInt32(palette.count))]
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
}

private struct OriginBucketKey: Hashable {
    var date: Date
    var name: String
}
