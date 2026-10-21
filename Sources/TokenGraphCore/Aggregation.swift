import Foundation

public enum Aggregation {
    public static func range(
        preset: PeriodPreset, from: Date, to end: Date, now: Date = Date(), calendar: Calendar = .current
    ) -> ClosedRange<Date> {
        if preset == .custom {
            return min(from, end)...max(from, end)
        }
        if let seconds = preset.fixedSeconds {
            return now.addingTimeInterval(-seconds)...now
        }
        if let anchor = preset.currentStart(now, calendar: calendar) {
            return anchor...now
        }
        guard let components = preset.duration, let start = calendar.date(byAdding: components, to: now) else {
            return from...end
        }
        return start...now
    }

    public static func granularity(for range: ClosedRange<Date>) -> BucketGranularity {
        let seconds = range.upperBound.timeIntervalSince(range.lowerBound)
        return seconds <= (92 * 86400 + 3600) ? .hour : .day
    }

    public static func filtered(_ events: [TokenEvent], range: ClosedRange<Date>, tools: Set<ToolID>) -> [TokenEvent] {
        Array(lazyFiltered(events, range: range, tools: tools))
    }

    static func lazyFiltered(
        _ events: [TokenEvent], range: ClosedRange<Date>, tools: Set<ToolID>
    ) -> LazyFilterSequence<[TokenEvent]> {
        events.lazy.filter { event in
            tools.contains(event.tool) && range.contains(event.date)
        }
    }

    public static func buckets(
        events: [TokenEvent],
        range: ClosedRange<Date>,
        tools: Set<ToolID>,
        calendar: Calendar = .current,
        interval: SampleInterval? = nil
    ) -> [TimeBucket] {
        let intervalo = interval ?? SampleInterval.automatic(for: range)
        var totals: [BucketKey: Int] = [:]
        var floorCache = FloorCache(calendar: calendar)
        for event in lazyFiltered(events, range: range, tools: tools) {
            let floored = blockFloor(
                for: event.date, interval: intervalo, calendar: calendar, cache: &floorCache)
            let key = BucketKey(date: floored, tool: event.tool)
            totals[key, default: 0] += event.total
        }
        return
            totals
            .map { TimeBucket(date: max($0.key.date, range.lowerBound), tool: $0.key.tool, tokens: $0.value) }
            .sorted { lhs, rhs in
                if lhs.date != rhs.date {
                    return lhs.date < rhs.date
                }
                return lhs.tool.rawValue < rhs.tool.rawValue
            }
    }

    /// Barra agrupada: vao entre barras do mesmo bloco e fracao do bloco que o
    /// grupo ocupa. O desenho e o piso da escada de intervalo usam os mesmos.
    public static let vaoAgrupada = 1.5
    public static let ocupacaoAgrupada = 0.75
    public static let barraAgrupadaMinima = 5.0

    /// Layout do grupo de barras agrupadas: vao PEQUENO entre as barras do
    /// mesmo grupo (conforto visual) e ocupacao parcial da faixa do calendario,
    /// deixando a sobra como separacao clara ENTRE grupos. Devolve a largura de
    /// cada barra e o passo entre centros de barras vizinhas do grupo.
    public static func groupedBarLayout(ferramentas: Int, fatia: Double) -> (largura: Double, passo: Double) {
        let vaoIntra = vaoAgrupada
        let ocupacao = ocupacaoAgrupada
        let count = max(1, ferramentas)
        let grupo = fatia * ocupacao
        let largura = max(2.5, (grupo - Double(count - 1) * vaoIntra) / Double(count))
        return (largura, largura + vaoIntra)
    }

    /// Barra empilhada: ocupa 70% da faixa do bloco (os dias nao colam) e nunca
    /// fica abaixo de 3 pt. A escada de intervalo usa o mesmo par (piso / ocupacao),
    /// entao barra desenhada e intervalo escolhido nao divergem.
    public static let ocupacaoEmpilhada = 0.70
    public static let barraEmpilhadaMinima = 3.0
    public static var pisoEscadaEmpilhada: Double { barraEmpilhadaMinima / ocupacaoEmpilhada }

    /// Largura em pontos da barra empilhada no dominio X. Com eixo de data o
    /// `ratio` do Swift Charts colapsa a barra, por isso a medida vai fixa.
    public static func larguraBarraEmpilhada(
        dominio: ClosedRange<Date>, intervalo: SampleInterval, larguraPlot: Double
    ) -> Double {
        let faixas = max(1.0, dominio.upperBound.timeIntervalSince(dominio.lowerBound) / Double(intervalo.seconds))
        let base = larguraPlot > 0 ? larguraPlot : 900
        return max(barraEmpilhadaMinima, base / faixas * ocupacaoEmpilhada)
    }

    /// Piso da ESCADA para barras agrupadas, na unidade que a escada compara
    /// (fatia do bloco por ferramenta): o piso vem do layout do GRUPO, nao da
    /// barra nua — barra decente (>= 5 pt) + vaos dentro da ocupacao de 75%.
    /// Com o piso da barra nua (3,3), 7 ferramentas em 6 h sobre 7 dias ainda
    /// desenhavam barras de ~3,7 pt.
    public static func pisoEscadaAgrupada(
        ferramentas: Int
    ) -> Double {
        let barraMinima = barraAgrupadaMinima
        let vaoIntra = vaoAgrupada
        let ocupacao = ocupacaoAgrupada
        let count = max(1, ferramentas)
        let fatiaNecessaria = (barraMinima * Double(count) + vaoIntra * Double(count - 1)) / ocupacao
        return fatiaNecessaria / Double(count)
    }

    /// Piso do bloco, memoizado pelo indice do bloco. O quociente pelo epoch so
    /// vale quando a grade do intervalo coincide com ele (hora e dia); a grade de
    /// SEMANAS e ancorada na segunda e o epoch cai numa quinta, entao o piso sai
    /// direto — com o cache por quociente um slot continha dois pisos e segunda a
    /// quarta era somada na semana anterior.
    /// Caches de uma agregacao: piso por bloco e fuso por dia (ver `CivilOffsets`).
    struct FloorCache {
        var pisos: [Double: Date] = [:]
        var offsets: CivilOffsets

        init(calendar: Calendar) { offsets = CivilOffsets(calendar.timeZone) }
    }

    static func blockFloor(
        for date: Date, interval: SampleInterval, calendar: Calendar, cache: inout FloorCache
    ) -> Date {
        let offset = Double(cache.offsets.offset(for: date))
        switch interval {
        case .hours1, .hours4, .hours6, .hours12, .days1:
            let divisor = Double(interval.seconds)
            // A ancora absoluta distingue as duas ocorrencias da hora repetida.
            let slot = ((date.timeIntervalSince1970 + offset) / divisor).rounded(.down) * divisor - offset
            if let cached = cache.pisos[slot] { return cached }
            let calculado = interval.floor(date, calendar: calendar)
            cache.pisos[slot] = calculado
            return calculado
        case .weeks1, .weeks2, .weeks4, .months1, .months3, .months6, .years1:
            // O piso da semana (e do mes, trimestre, semestre e ano) depende so do dia civil: cache por dia. Sem ele,
            // cada um dos ~265 mil eventos passava pelo calendario completo
            // (mondayStart) a cada desenho, e a rolagem travava nos periodos
            // longos (6 meses, ano), onde os graficos usam semanas.
            let dia = ((date.timeIntervalSince1970 + offset) / 86_400).rounded(.down)
            if let cached = cache.pisos[dia] { return cached }
            let calculado = interval.floor(date, calendar: calendar)
            cache.pisos[dia] = calculado
            return calculado
        }
    }

    public static func combinedBuckets(from buckets: [TimeBucket]) -> [(date: Date, tokens: Int)] {
        var totals: [Date: Int] = [:]
        for bucket in buckets {
            totals[bucket.date, default: 0] += bucket.tokens
        }
        return totals.keys.sorted().map { ($0, totals[$0] ?? 0) }
    }

    public static func cumulative(from buckets: [TimeBucket]) -> [(date: Date, tokens: Int)] {
        var running = 0
        return combinedBuckets(from: buckets).map { date, tokens in
            running += tokens
            return (date, running)
        }
    }

    /// Preenche cada slot do período com 0 quando não há eventos — evita diagonal no gráfico de linha.
    public static func denseBuckets(
        from buckets: [TimeBucket],
        range: ClosedRange<Date>,
        tools: Set<ToolID>,
        calendar: Calendar = .current,
        interval: SampleInterval? = nil
    ) -> [TimeBucket] {
        var byTool: [ToolID: [Date: Int]] = [:]
        for bucket in buckets where tools.contains(bucket.tool) {
            byTool[bucket.tool, default: [:]][max(bucket.date, range.lowerBound), default: 0] += bucket.tokens
        }
        let orderedTools = tools.sorted { $0.rawValue < $1.rawValue }
        guard !orderedTools.isEmpty else { return [] }
        let dates = denseDates(range: range, calendar: calendar, interval: interval)
        var result: [TimeBucket] = []
        result.reserveCapacity(orderedTools.count * dates.count)
        for date in dates {
            for tool in orderedTools {
                result.append(TimeBucket(date: date, tool: tool, tokens: byTool[tool]?[date] ?? 0))
            }
        }
        return result
    }

    /// Mesma ideia para modelos: buracos viram 0, sem reta diagonal.
    public static func denseModelPoints(
        from points: [ModelPoint],
        range: ClosedRange<Date>,
        models: Set<String>,
        calendar: Calendar = .current,
        interval: SampleInterval? = nil
    ) -> [ModelPoint] {
        var byModel: [String: [Date: Int]] = [:]
        for point in points where models.contains(point.model) {
            byModel[point.model, default: [:]][max(point.date, range.lowerBound), default: 0] += point.tokens
        }
        let ordered = models.sorted()
        guard !ordered.isEmpty else { return [] }
        let dates = denseDates(range: range, calendar: calendar, interval: interval)
        var result: [ModelPoint] = []
        result.reserveCapacity(ordered.count * dates.count)
        for date in dates {
            for model in ordered {
                result.append(ModelPoint(date: date, model: model, tokens: byModel[model]?[date] ?? 0))
            }
        }
        return result
    }

    /// Acumulado denso: nos buracos mantém o valor (degrau), nunca desce nem sobe em diagonal.
    public static func denseCumulative(
        from buckets: [TimeBucket],
        range: ClosedRange<Date>,
        calendar: Calendar = .current,
        interval: SampleInterval? = nil
    ) -> [(date: Date, tokens: Int)] {
        var byDate: [Date: Int] = [:]
        for bucket in buckets {
            byDate[max(bucket.date, range.lowerBound), default: 0] += bucket.tokens
        }
        var running = 0
        return denseDates(range: range, calendar: calendar, interval: interval).map { date in
            running += byDate[date] ?? 0
            return (date, running)
        }
    }

    private static func denseDates(
        range: ClosedRange<Date>, calendar: Calendar, interval: SampleInterval? = nil
    ) -> [Date] {
        let intervalo = interval ?? SampleInterval.automatic(for: range)
        var cursor = intervalo.floor(range.lowerBound, calendar: calendar)
        let end = intervalo.floor(range.upperBound, calendar: calendar)
        var dates: [Date] = []
        while cursor <= end {
            let date = max(cursor, range.lowerBound)
            if dates.last != date { dates.append(date) }
            guard let next = intervalo.next(after: cursor, calendar: calendar), next > cursor else { break }
            cursor = next
        }
        return dates
    }

    public static func totalsByTool(
        events: [TokenEvent],
        range: ClosedRange<Date>
    ) -> [ToolID: TokenTotals] {
        var result: [ToolID: TokenTotals] = [:]
        for event in events where range.contains(event.date) {
            var current = result[event.tool] ?? TokenTotals()
            current.input += event.input
            current.output += event.output
            current.total += event.total
            current.eventCount += 1
            result[event.tool] = current
        }
        return result
    }

    public static func totals(events: [TokenEvent], range: ClosedRange<Date>, tools: Set<ToolID>) -> TokenTotals {
        var input = 0
        var output = 0
        var total = 0
        var eventCount = 0
        for event in lazyFiltered(events, range: range, tools: tools) {
            input += event.input
            output += event.output
            total += event.total
            eventCount += 1
        }
        return TokenTotals(input: input, output: output, total: total, eventCount: eventCount)
    }

}

private struct BucketKey: Hashable {
    var date: Date
    var tool: ToolID
}
