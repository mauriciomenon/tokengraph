import Foundation

extension Aggregation {
    public static func insights(
        events: [TokenEvent],
        range: ClosedRange<Date>,
        tools: Set<ToolID>,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> HeatmapInsights {
        let selected = filtered(events, range: range, tools: tools)
        let rangeDays = heatmapContentDays(for: range, calendar: calendar)
        let recentWindowDays = min(30, rangeDays)
        let anchor = min(now, range.upperBound)
        let recentStart = max(
            range.lowerBound, calendar.date(byAdding: .day, value: -recentWindowDays, to: anchor) ?? anchor)
        let recentSelected = selected.filter { $0.date >= recentStart }
        var dias = DayStarts(calendar: calendar)
        var daySet = Set<Date>()
        for event in selected where event.total > 0 {
            daySet.insert(dias.start(of: event.date))
        }
        let days = daySet.sorted()
        return HeatmapInsights(
            topModels: topModels(in: selected, limit: 4),
            recentModels: topModels(in: recentSelected, limit: 4),
            recentWindowDays: recentWindowDays,
            longestStreak: longestStreak(days: days, calendar: calendar),
            currentStreak: currentStreak(
                days: days, end: calendar.startOfDay(for: min(now, range.upperBound)), calendar: calendar)
        )
    }

    private static let modelProviderPrefixes: Set<String> = [
        "zai-org", "z-ai", "zai", "opencode-go", "xai", "tencent", "cohere",
        "nvidia", "minimaxai", "google", "anthropic", "openai", "meta-llama",
        "meta", "deepseek", "mistralai", "mistral", "qwen", "amazon",
        "microsoft", "moonshotai", "kimi", "openrouter"
    ]

    private static let modelGenericRemainders: Set<String> = ["free", "auto", "router", "latest", ""]

    /// Sufixos terminais de esforco ou velocidade do MESMO modelo: variantes
    /// como medium/high/xhigh/fast somam no modelo base (Cursor e Devin usam
    /// isso aos montes). Nomes de produto ou de modelo distinto da familia
    /// (flash, pro, mini, luna, sol, terra, sonnet, opus) ficam de fora.
    private static let effortSuffixes: Set<String> = [
        "low", "medium", "high", "xhigh", "fast", "slow", "max", "thinking", "rapido"
    ]

    /// Nome exibido e agrupado: a identidade (`identityModel`) mais o fornecedor
    /// separado por ponto, como o Bito grava (`moonshotai.kimi-k2.5` vira `kimi-k2.5`).
    static func normalizedModel(_ name: String) -> String {
        let base = identityModel(name)
        if base.hasPrefix(fireworksPath) { return String(base.dropFirst(fireworksPath.count)) }
        for separator in ["/", "."] {
            guard let cut = base.range(of: separator) else { continue }
            let prefix = String(base[..<cut.lowerBound])
            let remainder = String(base[cut.upperBound...])
            guard modelProviderPrefixes.contains(prefix) || displayProviderPrefixes.contains(prefix),
                  !modelGenericRemainders.contains(remainder) else { continue }
            return dottedVersion(remainder)
        }
        return dottedVersion(base)
    }

    /// Versao com hifen no lugar do ponto, numa familia de uma palavra (rota Devin: `glm-5-3`,
    /// `grok-4-7`, `gemini-3-8-flash`), vira a grafia das demais ferramentas (`glm-5.3`). So um
    /// digito depois do hifen: `gpt-4-1106` fica como esta; `claude-opus-5-5` (duas palavras) tambem.
    static func dottedVersion(_ name: String) -> String {
        let parts = name.split(separator: "-", omittingEmptySubsequences: false).map(String.init)
        let digits: (String) -> Bool = { !$0.isEmpty && $0.allSatisfy { $0.isASCII && $0.isNumber } }
        guard parts.count >= 3, !parts[0].isEmpty, parts[0].allSatisfy(\.isLetter),
              digits(parts[1]), parts[2].count == 1, digits(parts[2]) else { return name }
        return ([parts[0], parts[1] + "." + parts[2]] + parts.dropFirst(3)).joined(separator: "-")
    }

    /// Fornecedores que so saem do nome exibido. Ficam fora de `modelProviderPrefixes` de proposito:
    /// aquela lista entra no fingerprint (`identityModel`) e mudar a identidade duplicaria linhas.
    private static let displayProviderPrefixes: Set<String> = ["meituan", "stepfun", "moonshot"]
    private static let fireworksPath = "accounts/fireworks/models/"

    /// Nome que entra no fingerprint do evento. NAO MUDAR: linha sem id da fonte (Bito, por exemplo)
    /// tem a chave pelo fingerprint, e nome novo deixaria a linha antiga no historico em dobro.
    /// Ajuste de exibicao vai em `normalizedModel`.
    static func identityModel(_ name: String) -> String {
        var text = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if let slash = text.firstIndex(of: "/") {
            let prefix = text[..<slash].lowercased()
            let remainder = text[text.index(after: slash)...].lowercased()
            if modelProviderPrefixes.contains(prefix), !modelGenericRemainders.contains(remainder) {
                text = String(text[text.index(after: slash)...])
            }
        }
        if let colon = text.firstIndex(of: ":") {
            let suffix = text[colon...].lowercased()
            if suffix == ":free" || suffix == ":beta" {
                text = String(text[..<colon])
            }
        }
        text = text.lowercased()
        if text.count > 9 {
            let suffix = text.suffix(9)
            if suffix.first == "-", suffix.dropFirst().allSatisfy(\.isNumber) {
                text = String(text.dropLast(9))
            }
        }
        let base = strippingEffortSuffixes(text)
        // Anotacao de familia a pedido do usuario: swe-2 e o agente SWE da
        // familia Kimi K3; o rotulo precisa dizer isso onde for reportado.
        return base == "swe-2" ? "swe-2 (kimi k3)" : base
    }

    /// Remove sufixos de esforco repetidamente (high-fast vira high vira o
    /// modelo base), sem nunca esvaziar o nome.
    private static func strippingEffortSuffixes(_ text: String) -> String {
        var name = text
        while true {
            let boundary: String.Index
            let suffix: String
            if name.hasSuffix(")"), let opening = name.lastIndex(of: "(") {
                boundary = opening
                suffix = String(name[name.index(after: opening)..<name.index(before: name.endIndex)])
                    .trimmingCharacters(in: .whitespacesAndNewlines)
            } else if let hyphen = name.lastIndex(of: "-") {
                boundary = hyphen
                suffix = String(name[name.index(after: hyphen)...])
            } else {
                return name
            }
            guard effortSuffixes.contains(suffix) else { return name }
            let base = String(name[..<boundary]).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !base.isEmpty else { return name }
            name = base
        }
    }

    private static func topModels(in events: [TokenEvent], limit: Int) -> [ModelStat] {
        var totals: [String: Int] = [:]
        var normCache: [String: String] = [:]
        for event in events {
            let name = cachedNormalizedModel(event, cache: &normCache)
            guard !name.isEmpty else { continue }
            totals[name, default: 0] += event.total
        }
        return
            totals
            .filter { $0.value > 0 }
            .map { ModelStat(name: $0.key, tokens: $0.value) }
            .sorted {
                if $0.tokens != $1.tokens { return $0.tokens > $1.tokens }
                return $0.name < $1.name
            }
            .prefix(max(limit, 0))
            .map { $0 }
    }

    /// Marca no cache de um nome cru cujo resultado depende do evento (DeepSeek).
    private static let contextualMark = "\u{0}"

    /// Nome normalizado do evento com cache por nome cru: a busca de "deepseek"
    /// sem diferenciar maiusculas roda uma vez por nome, nao por evento (era o
    /// grosso do custo dos passes de modelo). So o DeepSeek, que resolve pela
    /// data e pelo provedor, usa a chave composta.
    static func cachedNormalizedModel(_ event: TokenEvent, cache: inout [String: String]) -> String {
        let plain = cache[event.model]
        if let plain, plain != contextualMark { return plain }
        guard plain != nil || event.model.range(of: "deepseek", options: .caseInsensitive) != nil else {
            let normalized = normalizedModel(event.model)
            cache[event.model] = normalized
            return normalized
        }
        cache[event.model] = contextualMark
        let key = [event.model, event.provider ?? "", event.qualifiedModel ?? "",
                   event.effectiveModel ?? "", event.timePrecision ?? "",
                   String(Foundation.floor(event.date.timeIntervalSince1970 / 86_400))]
            .joined(separator: "\u{001F}")
        if let cached = cache[key] { return cached }
        let normalized = normalizedModel(event)
        cache[key] = normalized
        return normalized
    }

    private static func longestStreak(days: [Date], calendar: Calendar) -> Int {
        guard let first = days.first else { return 0 }
        var longest = 1
        var running = 1
        var previous = first
        for day in days.dropFirst() {
            // Compara DIA do calendario: somar um dia e comparar INSTANTE falha
            // entre o dia da virada de horario de verao e o seguinte (uma
            // sequencia de 365 dias era contada como 249).
            let seguinte = calendar.date(byAdding: .day, value: 1, to: previous) ?? previous
            if calendar.isDate(seguinte, inSameDayAs: day) {
                running += 1
                longest = max(longest, running)
            } else {
                running = 1
            }
            previous = day
        }
        return longest
    }

    private static func currentStreak(days: [Date], end: Date, calendar: Calendar) -> Int {
        guard let last = days.last else { return 0 }
        let fimDoDia = calendar.startOfDay(for: end)
        if !calendar.isDate(last, inSameDayAs: fimDoDia),
            !calendar.isDate(last, inSameDayAs: calendar.date(byAdding: .day, value: -1, to: fimDoDia) ?? fimDoDia) {
            return 0
        }
        var current = 1
        var cursor = last
        for day in days.dropLast().reversed() {
            let anterior = calendar.date(byAdding: .day, value: -1, to: cursor) ?? cursor
            guard calendar.isDate(anterior, inSameDayAs: day) else { break }
            current += 1
            cursor = day
        }
        return current
    }

    /// Ordem canonica de modelos (uso desc, desempate por nome) sobre TODOS
    /// os eventos, sem filtro de periodo nem ferramenta: e a base da
    /// atribuicao de cores, que precisa ser identica em qualquer superficie.
    public static func canonicalModelOrder(events: [TokenEvent]) -> [String] {
        topModels(in: events, limit: .max).map(\.name)
    }

    /// Inventario por modelo normalizado do periodo: contagem de eventos, IN,
    /// OUT e TOTAL em um passe unico. Nomes vazios ficam de fora, igual aos
    /// graficos de modelo.
    public static func inventoryByModel(
        events: [TokenEvent],
        range: ClosedRange<Date>,
        tools: Set<ToolID>
    ) -> [String: TokenTotals] {
        var result: [String: TokenTotals] = [:]
        var normCache: [String: String] = [:]
        for event in lazyFiltered(events, range: range, tools: tools) {
            let name = cachedNormalizedModel(event, cache: &normCache)
            guard !name.isEmpty else { continue }
            var current = result[name] ?? TokenTotals()
            current.input += event.input
            current.output += event.output
            current.total += event.total
            current.eventCount += 1
            result[name] = current
        }
        return result
    }

    public static func modelBars(
        events: [TokenEvent],
        range: ClosedRange<Date>,
        tools: Set<ToolID>,
        limit: Int = 12,
        pinned: Set<String> = [],
        periodTotal: Int? = nil
    ) -> [ModelStat] {
        var totals: [String: Int] = [:]
        var grand = 0
        var normCache: [String: String] = [:]
        for event in lazyFiltered(events, range: range, tools: tools) {
            grand += event.total
            let name = cachedNormalizedModel(event, cache: &normCache)
            guard !name.isEmpty else { continue }
            totals[name, default: 0] += event.total
        }
        return panelModelNames(totals: totals, grand: periodTotal ?? grand, limit: limit,
                               pinned: resolvedModelSelection(pinned, events: events))
            .map { ModelStat(name: $0, tokens: totals[$0] ?? 0) }
    }

    /// Mesmas linhas de `modelBars`, tiradas do levantamento completo do periodo
    /// (`allModelBars`) sem novo passe pelos eventos: cada painel com limite ou
    /// fixados proprios custava um passe inteiro.
    public static func modelBars(
        from all: [ModelStat], periodTotal: Int, limit: Int, pinned: Set<String>
    ) -> [ModelStat] {
        let totals = Dictionary(all.map { ($0.name, $0.tokens) }, uniquingKeysWith: +)
        return panelModelNames(totals: totals, grand: periodTotal, limit: limit, pinned: pinned)
            .map { ModelStat(name: $0, tokens: totals[$0] ?? 0) }
    }

    /// Linhas que entram no painel: os N maiores (limite) e os fixados.
    /// Fixados entram mesmo abaixo do corte ou do limite; o ranking continua
    /// sendo por tokens, sem promocao artificial.
    private static func panelModelNames(
        totals: [String: Int], grand: Int, limit: Int, pinned: Set<String>
    ) -> [String] {
        guard grand > 0 else { return [] }
        let pinned = Set(pinned.map(displayModelName))
        let rows =
            totals
            .map { ModelStat(name: $0.key, tokens: $0.value) }
            .sorted { lhs, rhs in
                if lhs.tokens != rhs.tokens {
                    return lhs.tokens > rhs.tokens
                }
                return lhs.name.localizedCompare(rhs.name) == .orderedAscending
            }
        // "Visivel N" desenha os N maiores: sem corte de 1% (o corte fazia o
        // painel mostrar 4 com 6 pedidos). So fica de fora quem nao tem consumo.
        let significant = rows.filter { $0.tokens > 0 }
        let head = significant.prefix(max(0, limit))
        let missedPinned = significant.dropFirst(max(0, limit)).filter { pinned.contains($0.name) }
        return (head + missedPinned).map(\.name)
    }

    /// Todas as linhas de modelo do periodo, sem limite:
    /// alimenta o menu de adicionar modelo ao painel.
    public static func allModelBars(
        events: [TokenEvent],
        range: ClosedRange<Date>,
        tools: Set<ToolID>
    ) -> [ModelStat] {
        var totals: [String: Int] = [:]
        var normCache: [String: String] = [:]
        for event in lazyFiltered(events, range: range, tools: tools) {
            let name = cachedNormalizedModel(event, cache: &normCache)
            guard !name.isEmpty else { continue }
            totals[name, default: 0] += event.total
        }
        return
            totals
            .filter { $0.value > 0 }
            .map { ModelStat(name: $0.key, tokens: $0.value) }
            .sorted {
                if $0.tokens != $1.tokens { return $0.tokens > $1.tokens }
                return $0.name.localizedCompare($1.name) == .orderedAscending
            }
    }

    public static func modelBuckets(
        events: [TokenEvent],
        range: ClosedRange<Date>,
        tools: Set<ToolID>,
        topModels: Set<String>,
        calendar: Calendar = .current,
        interval: SampleInterval? = nil
    ) -> [ModelPoint] {
        guard !topModels.isEmpty else { return [] }
        let intervalo = interval ?? SampleInterval.automatic(for: range)
        var floorCache = FloorCache(calendar: calendar)
        var normCache: [String: String] = [:]
        var totals: [ModelBucketKey: Int] = [:]
        for event in lazyFiltered(events, range: range, tools: tools) {
            let name = cachedNormalizedModel(event, cache: &normCache)
            guard topModels.contains(name) else { continue }
            let floored = blockFloor(
                for: event.date, interval: intervalo, calendar: calendar, cache: &floorCache)
            totals[ModelBucketKey(date: floored, model: name), default: 0] += event.total
        }
        return
            totals
            .map { ModelPoint(date: max($0.key.date, range.lowerBound), model: $0.key.model, tokens: $0.value) }
            .sorted { lhs, rhs in
                if lhs.date != rhs.date {
                    return lhs.date < rhs.date
                }
                return lhs.model < rhs.model
            }
    }
}

private struct ModelBucketKey: Hashable {
    var date: Date
    var model: String
}

extension Aggregation {
    /// Um ponto por bloco: o modelo com mais tokens naquele bloco (empate: ordem
    /// alfabetica, para a escolha nao oscilar entre recargas).
    public static func leaderPerBucket(_ points: [ModelPoint]) -> [ModelPoint] {
        var best: [Date: ModelPoint] = [:]
        for point in points {
            guard let atual = best[point.date] else { best[point.date] = point; continue }
            if point.tokens > atual.tokens || (point.tokens == atual.tokens && point.model < atual.model) {
                best[point.date] = point
            }
        }
        return best.values.sorted { $0.date < $1.date }
    }
}
