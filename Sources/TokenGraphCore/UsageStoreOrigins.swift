import Foundation

/// Origem do uso na barra lateral e nos graficos de origem.
extension UsageStore {
    public func isOriginEnabled(_ kind: UsageOrigin.Kind) -> Bool {
        !settings.disabledOrigins.contains(kind.rawValue)
    }

    public func setOriginEnabled(_ kind: UsageOrigin.Kind, enabled: Bool) {
        perform {
            var origins = settings.disabledOrigins.filter { $0 != kind.rawValue }
            if !enabled { origins.append(kind.rawValue) }
            settings.disabledOrigins = UsageOrigin.Kind.allCases.map(\.rawValue).filter(origins.contains)
        }
    }

    /// Totais do periodo por classe, sem o filtro de origem (a classe desligada
    /// continua mostrando quanto pesa).
    public func originTotals(range: ClosedRange<Date>) -> [UsageOrigin.Kind: TokenTotals] {
        memoized("originTotals|\(range.lowerBound.timeIntervalSince1970)|\(range.upperBound.timeIntervalSince1970)") {
            Aggregation.originTotals(events: toolEvents, range: range)
        }
    }

    /// Cor de uma serie de origem pela MESMA regra das series de modelo (`Palette.distinctHexes`,
    /// com a protecao contra tons parecidos). A ordem canonica e a do historico inteiro, do maior
    /// para o menor consumo, com as series simples e as detalhadas juntas: a cor nao muda com o
    /// periodo nem com o preset.
    public func originHex(_ name: String) -> UInt32 {
        let table = memoized("originHexes") { () -> [String: UInt32] in
            var totals: [String: Int] = [:]
            for event in events {
                let origin = event.usageOrigin
                totals[origin.kind.title, default: 0] += event.total
                totals[origin.detailTitle, default: 0] += event.total
            }
            for kind in UsageOrigin.Kind.allCases { totals[kind.title, default: 0] += 0 }
            let order = totals.keys.sorted {
                totals[$0] != totals[$1] ? totals[$0]! > totals[$1]! : $0 < $1
            }
            return Palette.distinctHexes(for: order)
        }
        return table[name] ?? Palette.distinctHexes(for: [name])[name] ?? Palette.fallbackModelHex
    }

    public func originBuckets(
        range: ClosedRange<Date>, tools: Set<ToolID>, detailed: Bool, interval: SampleInterval? = nil
    ) -> [ModelPoint] {
        let toolKey = tools.map(\.rawValue).sorted().joined(separator: ",")
        let key = "originBuckets|\(range.lowerBound.timeIntervalSince1970)|\(range.upperBound.timeIntervalSince1970)|"
            + "\(toolKey)|\(detailed)|\(interval?.rawValue ?? "auto")"
        return memoized(key) {
            Aggregation.originBuckets(
                events: activeEvents, range: range, tools: tools, detailed: detailed, interval: interval)
        }
    }
}
