import Foundation

extension Aggregation {
    public static func resolvedRange(
        global: ClosedRange<Date>,
        panel: ChartPanel,
        events: [TokenEvent]
    ) -> ClosedRange<Date> {
        // Skills nao oferecem controles de periodo proprio ou corte de inicio.
        guard !panel.kind.isSkills else { return global }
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

    /// Ordem da legenda dos graficos de modelo: os modelos do corte em ordem de
    /// uso, depois os demais presentes em ordem alfabetica, e "Outros" sempre
    /// no fim. Unica regra para linha e empilhamento por modelo.
    public static func modelLegendOrder(usage: [String], present: Set<String>) -> [String] {
        let outros = "Outros"
        return usage.filter { present.contains($0) && $0 != outros }
            + present.subtracting(usage).subtracting([outros]).sorted()
            + (present.contains(outros) ? [outros] : [])
    }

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
                posicao[bloco] =
                    barSpan(
                        for: bloco, interval: interval, calendar: calendar
                    ).center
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
