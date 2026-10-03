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
        var floorCache: [Int: Date] = [:]
        for event in lazyFiltered(events, range: range, tools: tools) {
            let floored = blockFloor(
                for: event.date, interval: intervalo, calendar: calendar, cache: &floorCache)
            let key = BucketKey(date: floored, tool: event.tool)
            totals[key, default: 0] += event.total
        }
        return totals
            .map { TimeBucket(date: max($0.key.date, range.lowerBound), tool: $0.key.tool, tokens: $0.value) }
            .sorted { lhs, rhs in
                if lhs.date != rhs.date {
                    return lhs.date < rhs.date
                }
                return lhs.tool.rawValue < rhs.tool.rawValue
            }
    }

    /// Layout do grupo de barras agrupadas: vao PEQUENO entre as barras do
    /// mesmo grupo (conforto visual) e ocupacao parcial da faixa do calendario,
    /// deixando a sobra como separacao clara ENTRE grupos. Devolve a largura de
    /// cada barra e o passo entre centros de barras vizinhas do grupo.
    public static func groupedBarLayout(
        ferramentas: Int, fatia: Double, vaoIntra: Double = 1.5, ocupacao: Double = 0.75
    ) -> (largura: Double, passo: Double) {
        let n = max(1, ferramentas)
        let grupo = fatia * ocupacao
        let largura = max(2.5, (grupo - Double(n - 1) * vaoIntra) / Double(n))
        return (largura, largura + vaoIntra)
    }

    /// Piso da ESCADA para barras agrupadas, na unidade que a escada compara
    /// (fatia do bloco por ferramenta): o piso vem do layout do GRUPO, nao da
    /// barra nua — barra decente (>= 5 pt) + vaos dentro da ocupacao de 75%.
    /// Com o piso da barra nua (3,3), 7 ferramentas em 6 h sobre 7 dias ainda
    /// desenhavam barras de ~3,7 pt.
    public static func pisoEscadaAgrupada(
        ferramentas: Int, barraMinima: Double = 5, vaoIntra: Double = 1.5, ocupacao: Double = 0.75
    ) -> Double {
        let n = max(1, ferramentas)
        let fatiaNecessaria = (barraMinima * Double(n) + vaoIntra * Double(n - 1)) / ocupacao
        return fatiaNecessaria / Double(n)
    }

    /// Piso do bloco, memoizado pelo indice do bloco. O quociente pelo epoch so
    /// vale quando a grade do intervalo coincide com ele (hora e dia); a grade de
    /// SEMANAS e ancorada na segunda e o epoch cai numa quinta, entao o piso sai
    /// direto — com o cache por quociente um slot continha dois pisos e segunda a
    /// quarta era somada na semana anterior.
    static func blockFloor(
        for date: Date, interval: SampleInterval, calendar: Calendar, cache: inout [Int: Date]
    ) -> Date {
        switch interval {
        case .hours1, .hours6, .hours12, .days1:
            let divisor = Double(interval.seconds)
            let offset = Double(calendar.timeZone.secondsFromGMT(for: date))
            let slot = Int((date.timeIntervalSince1970 + offset) / divisor)
            if let cached = cache[slot] { return cached }
            let calculado = interval.floor(date, calendar: calendar)
            cache[slot] = calculado
            return calculado
        case .weeks1, .weeks2, .weeks4:
            return interval.floor(date, calendar: calendar)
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

    public static func resolvedRange(
        global: ClosedRange<Date>,
        panel: ChartPanel,
        events: [TokenEvent],
        now: Date = Date()
    ) -> ClosedRange<Date> {
        let base: ClosedRange<Date>
        if panel.usesCustomScale {
            if panel.scalePreset == .custom {
                base = min(panel.scaleFrom, panel.scaleTo)...max(panel.scaleFrom, panel.scaleTo)
            } else {
                base = panel.scaleFrom...panel.scaleTo
            }
        } else {
            base = global
        }
        guard panel.bestFit else { return base }
        // As ferramentas do corte sao as que DESENHAM algo no periodo. Com a
        // lista crua (ferramenta desligada, sem consumo ou so com dado fora da
        // janela), o "Cortar inicio vazio" nao cortava nada e o painel abria com
        // dias vazios na frente.
        let desenhadas = Set(lazyFiltered(events, range: base, tools: panel.tools).map(\.tool))
        return trimLeadingEmpty(events: events, range: base, tools: desenhadas)
    }

    public static func trimLeadingEmpty(
        events: [TokenEvent],
        range: ClosedRange<Date>,
        tools: Set<ToolID>
    ) -> ClosedRange<Date> {
        var first = range.upperBound
        var count = 0
        for event in lazyFiltered(events, range: range, tools: tools) {
            first = min(first, event.date)
            count += 1
        }
        guard count >= 2, first > range.lowerBound else { return range }
        return first...range.upperBound
    }

    /// Ordem dentro de cada dia para segmentos empilhados e cards de hover:
    /// maior uso primeiro, desempate por nome e, por ultimo, ordem recebida.
    /// A data permanece o criterio primario (o grafico e uma serie temporal).
    /// Ordem de empilhamento dos graficos de barra: a serie segue a posicao fixa
    /// que ela tem na legenda e, dentro dela, as barras ficam em ordem de data.
    /// Ordenar por uso de cada barra (o maior primeiro) fazia a mesma cor pular de
    /// altura a cada barra, e o grafico parecia dado sobreposto com so uma parte
    /// visivel: com a ordem fixa, a cor forma uma faixa continua de altura.
    /// Serie que nao esta na lista vai para o fim da pilha.
    public static func stackedOrder<T>(
        _ items: [T],
        name: (T) -> String,
        order: [String],
        date: (T) -> Date
    ) -> [T] {
        var rank: [String: Int] = [:]
        for (position, entry) in order.enumerated() { rank[entry] = position }
        return items.sorted { lhs, rhs in
            let left = rank[name(lhs)] ?? order.count
            let right = rank[name(rhs)] ?? order.count
            if left != right { return left < right }
            return date(lhs) < date(rhs)
        }
    }

    /// Barra natural de um bloco: centro no meio do bloco e largura de 85% do
    /// intervalo (a folga que separa uma barra da outra). A barra e desenhada
    /// INTEIRA mesmo quando o bloco comeca antes do periodo ou termina depois
    /// dele; quem cobre isso e o dominio X (`drawnRange`), que estende o periodo
    /// ate a borda dessas barras.
    ///
    /// Cortar a barra na borda do periodo (ou encolhe-la) deixava a primeira
    /// barra pela metade; deslocar o centro para dentro do periodo encostava uma
    /// barra na outra.
    public static func barSpan(
        for bucket: Date,
        interval: SampleInterval,
        calendar: Calendar = .current
    ) -> (center: Date, halfWidth: TimeInterval) {
        let passo = TimeInterval(interval.seconds)
        let grade = interval.floor(bucket, calendar: calendar)
        return (grade.addingTimeInterval(passo / 2), passo * 0.85 / 2)
    }

    /// Intervalo X desenhado: o periodo estendido ate a borda da barra do
    /// primeiro e do ultimo bloco com dados, quando eles nao caem inteiros
    /// dentro do periodo. Mantem a barra do primeiro bloco inteira, na posicao
    /// do calendario, sem empurrar as outras nem abrir mao do vao entre elas.
    public static func drawnRange(
        buckets: [Date],
        interval: SampleInterval,
        range: ClosedRange<Date>,
        calendar: Calendar = .current,
        fatorDesenho: Double = 0.70
    ) -> ClosedRange<Date> {
        guard let primeiro = buckets.min(), let ultimo = buckets.max() else { return range }
        let faixaInicial = barSpan(for: primeiro, interval: interval, calendar: calendar)
        let faixaFinal = barSpan(for: ultimo, interval: interval, calendar: calendar)
        // Borda da barra DESENHADA (fator real do desenho), nao a faixa teorica
        // de 0,85: a diferenca era espaco morto antes da primeira barra — o
        // zero do eixo ficava deslocado meio periodo.
        let meiaBarra = TimeInterval(interval.seconds) * fatorDesenho / 2
        let inicio = min(range.lowerBound, faixaInicial.center.addingTimeInterval(-meiaBarra))
        let fim = max(range.upperBound, faixaFinal.center.addingTimeInterval(meiaBarra))
        return inicio...fim
    }

    /// Recuo visual nas pontas do eixo X: alguns pontos de folga entre a barra e
    /// a borda da area de plotagem. Vale so para o desenho (nenhum dado muda e
    /// nenhuma barra e cortada): sem ele a primeira barra encosta na calha do
    /// eixo Y.
    public static func xDomainWithPadding(
        _ domain: ClosedRange<Date>,
        points: Double,
        plotWidth: Double
    ) -> ClosedRange<Date> {
        guard points > 0 else { return domain }
        // Largura nao medida (sentinela 0) nao pode virar recuo gigante: piso
        // plausivel em vez de 1.
        let largura = max(40, plotWidth)
        let duracao = domain.upperBound.timeIntervalSince(domain.lowerBound)
        let segundosPorPonto = duracao / largura
        // Recuo minimo de MEIO ROTULO em cada ponta: sem ele, o rotulo centrado
        // da primeira/ultima barra passa da borda do plot e o Swift Charts o
        // DESLOCA para dentro — o texto caia na borda com a barra a direita.
        let recuo = max(duracao * (points / largura), 19 * segundosPorPonto)
        let inicio = domain.lowerBound.addingTimeInterval(-recuo)
        let fim = domain.upperBound.addingTimeInterval(recuo)
        return inicio...fim
    }

    /// Pico por barra DESENHADA no periodo: agrupa os itens pelo centro que a
    /// barra ocupa, nao pelo inicio do bloco. A legenda flutuante decide o lado
    /// livre por onde as barras aparecem: num periodo de quatro semanas com barra
    /// semanal o ultimo quarto parecia vazio (o ultimo bloco comeca tres dias e
    /// meio antes do centro da barra) e a legenda ia justamente para o lado da
    /// barra mais alta.
    public static func drawnPeaks<T>(
        _ items: [T],
        date: (T) -> Date,
        tokens: (T) -> Int,
        interval: SampleInterval,
        calendar: Calendar = .current,
        combine: (Int, Int) -> Int
    ) -> [(date: Date, tokens: Int)] {
        var posicao: [Date: Date] = [:]
        var total: [Date: Int] = [:]
        var ordem: [Date] = []
        for item in items {
            let bloco = date(item)
            if posicao[bloco] == nil {
                ordem.append(bloco)
                posicao[bloco] = barSpan(
                    for: bloco, interval: interval, calendar: calendar).center
                total[bloco] = tokens(item)
            } else {
                total[bloco] = combine(total[bloco] ?? 0, tokens(item))
            }
        }
        return ordem.map { bloco in
            (date: posicao[bloco] ?? bloco, tokens: total[bloco] ?? 0)
        }
    }

    /// Teto do eixo Y dos graficos temporais: `pico * 1.1`, o respiro padrao.
    /// `legendGuard` e a fracao da altura da area de plotagem que a legenda
    /// flutuante ocupa no topo: nesse caso o teto tambem respeita um pico de no
    /// maximo `1 - 2 * folga` da altura, que deixa a caixa da legenda inteira
    /// livre acima da maior barra. Sem folga (0) o resultado e o de sempre, nas
    /// duas escalas; em escala log a folga entra no espaco dos logaritmos.
    public static func chartTop(_ maxValue: Int, log isLog: Bool, legendGuard: Double = 0) -> Double {
        let folga = min(0.4, max(0, legendGuard))
        let peak = Double(max(maxValue, 1))
        if isLog {
            let padrao = log(max(peak * 1.1, 10))
            guard folga > 0 else { return exp(padrao) }
            return exp(max(padrao, log(peak) / (1 - 2 * folga)))
        }
        let padrao = max(peak * 1.1, 1)
        guard folga > 0, peak > 1 else { return padrao }
        return max(padrao, peak / (1 - 2 * folga))
    }

    /// Segmento de uma barra empilhada, com o vao de separacao ja descontado nas
    /// fronteiras internas. O BarMark do Swift Charts nao tem contorno: a
    /// separacao entre as series vem do vao, que deixa aparecer o fundo do
    /// cartao, com a espessura pedida convertida para unidade do eixo.
    public struct StackedSegment: Sendable, Hashable {
        public var date: Date
        public var name: String
        public var start: Double
        public var end: Double

        public init(date: Date, name: String, start: Double, end: Double) {
            self.date = date
            self.name = name
            self.start = start
            self.end = end
        }
    }

    /// Empilha os itens na ordem recebida (que e a ordem das series no grafico) e
    /// corta `gap` de cada lado das fronteiras internas, mantendo a base no zero e
    /// o topo no total da barra.
    public static func stackedSegments<T>(
        _ items: [T],
        date: (T) -> Date,
        name: (T) -> String,
        tokens: (T) -> Int,
        gap: Double
    ) -> [StackedSegment] {
        var porData: [Date: [T]] = [:]
        var ordem: [Date] = []
        for item in items where tokens(item) > 0 {
            let dia = date(item)
            if porData[dia] == nil { ordem.append(dia) }
            porData[dia, default: []].append(item)
        }
        let vao = max(0, gap)
        var segmentos: [StackedSegment] = []
        for dia in ordem {
            let doDia = porData[dia] ?? []
            var base = 0.0
            for (index, item) in doDia.enumerated() {
                let valor = Double(tokens(item))
                let primeiro = index == 0
                let ultimo = index == doDia.count - 1
                let inicio = base + (primeiro ? 0 : vao / 2)
                let fim = base + valor - (ultimo ? 0 : vao / 2)
                base += valor
                segmentos.append(
                    StackedSegment(date: dia, name: name(item), start: inicio, end: max(inicio, fim)))
            }
        }
        return segmentos.sorted { lhs, rhs in
            lhs.date != rhs.date ? lhs.date < rhs.date : lhs.start < rhs.start
        }
    }

    public static func floor(_ date: Date, granularity: BucketGranularity, calendar: Calendar) -> Date {
        switch granularity {
        case .hour:
            return calendar.date(from: calendar.dateComponents([.year, .month, .day, .hour], from: date)) ?? date
        case .day:
            return calendar.startOfDay(for: date)
        }
    }

}

private struct BucketKey: Hashable {
    var date: Date
    var tool: ToolID
}
