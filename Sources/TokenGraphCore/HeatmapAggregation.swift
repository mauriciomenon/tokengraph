import Foundation

extension Aggregation {
    public static func heatmapCells(
        events: [TokenEvent],
        range: ClosedRange<Date>,
        tools: Set<ToolID>,
        calendar: Calendar = .current,
        maxColumns: Int = 52,
        intervalo: SampleInterval? = nil
    ) -> HeatmapResult {
        if granularity(for: range) == .hour {
            return hourlyHeatmap(
                events: events, range: range, tools: tools, calendar: calendar,
                maxColumns: maxColumns, intervalo: intervalo)
        }
        let usage = dailyHeatmapUsage(events: events, range: range, tools: tools, calendar: calendar)
        let startDay = calendar.startOfDay(for: range.lowerBound)
        let endDay = calendar.startOfDay(for: range.upperBound)
        let gridStart = calendar.mondayStart(of: startDay)
        // Vai ate o DOMINGO da ultima semana: sem isso a coluna final saia
        // incompleta e a grade ficava assimetrica em relacao a coluna de rotulos.
        let ultimoDia =
            calendar.date(byAdding: .day, value: 6 - ((calendar.component(.weekday, from: endDay) + 5) % 7), to: endDay)
            ?? endDay
        var cells: [HeatmapCell] = []
        var maxTokens = 0
        var cursor = gridStart
        var column = 0
        while cursor <= ultimoDia {
            let row = (calendar.component(.weekday, from: cursor) + 5) % 7
            if row == 0 && cursor != gridStart {
                column += 1
            }
            let inRange = cursor >= startDay && cursor <= endDay
            let tokens = inRange ? (usage.totals[cursor] ?? 0) : 0
            maxTokens = max(maxTokens, tokens)
            // O mouse over de um dia fala SO daquele dia: horas e modelos saem
            // da mesma chave do total, nao de uma janela recalculada por fora.
            let hover =
                inRange
                ? HeatmapHover(
                    models: hoverEntries(usage.models[cursor] ?? [:]),
                    tools: hoverEntries(
                        (usage.tools[cursor] ?? [:]).reduce(into: [String: Int]()) { $0[$1.key.rawValue] = $1.value }))
                : HeatmapHover()
            var celula = HeatmapCell(date: cursor, tokens: inRange ? tokens : -1, weekIndex: column, rowIndex: row)
            celula.spanStart = cursor
            celula.spanEnd = calendar.date(byAdding: .day, value: 1, to: cursor)
                .map { calendar.startOfDay(for: $0) }
            celula.hover = hover
            cells.append(celula)
            // O cursor volta para a meia-noite a cada passo: em zona que vira o
            // horario de verao a meia-noite, somar um dia a partir do startOfDay
            // devolve 01:00 e, alimentando o proximo passo, TODOS os dias
            // seguintes deixavam de casar com a chave do dia (a grade inteira
            // reportava zero uso a partir da virada).
            let seguinte = calendar.date(byAdding: .day, value: 1, to: cursor) ?? endDay.addingTimeInterval(1)
            cursor = calendar.startOfDay(for: seguinte)
        }
        return HeatmapResult(
            cells: cells, max: maxTokens, rows: 7, columns: max(column + 1, 1),
            rowLabels: ["Seg", "Ter", "Qua", "Qui", "Sex", "Sáb", "Dom"]
        )
    }

    private struct DailyHeatmapUsage {
        let totals: [Date: Int]
        let models: [Date: [String: Int]]
        let tools: [Date: [ToolID: Int]]
    }

    private static func dailyHeatmapUsage(
        events: [TokenEvent], range: ClosedRange<Date>, tools: Set<ToolID>, calendar: Calendar
    ) -> DailyHeatmapUsage {
        // A grade daqui e de DIAS (7 linhas): o bloco tem de ser um dia. Sem
        // intervalo, `automatic` cai em semana acima de 120 dias e a grade
        // inteira colapsa numa linha so.
        let combined = combinedBuckets(
            from: buckets(
                events: events, range: range, tools: tools, calendar: calendar, interval: .days1))
        // Dois buckets podem cair no mesmo dia civil (transicao de horario de
        // verao); somar em vez de supor chave unica evita derrubar o app.
        let byDate = combined.reduce(into: [Date: Int]()) { totals, bucket in
            totals[calendar.startOfDay(for: bucket.date), default: 0] += bucket.tokens
        }
        var modelosPorDia: [Date: [String: Int]] = [:]
        var toolsPorDia: [Date: [ToolID: Int]] = [:]
        // Dia e nome do modelo com cache: calendario e normalizacao por evento
        // custavam caro a cada desenho nos periodos longos.
        var dias = DayStarts(calendar: calendar)
        var nomes: [String: String] = [:]
        for event in lazyFiltered(events, range: range, tools: tools) {
            let dia = dias.start(of: event.date)
            if !event.model.isEmpty {
                modelosPorDia[dia, default: [:]][cachedNormalizedModel(event, cache: &nomes), default: 0] +=
                    event.total
            }
            toolsPorDia[dia, default: [:]][event.tool, default: 0] += event.total
        }
        return DailyHeatmapUsage(totals: byDate, models: modelosPorDia, tools: toolsPorDia)
    }

    /// Ordem de uso das entradas do mouse over, limitada ao teto guardado.
    private static func hoverEntries(_ totals: [String: Int]) -> [HeatmapHoverEntry] {
        totals.map { HeatmapHoverEntry(name: $0.key, tokens: $0.value) }
            .sorted { $0.tokens > $1.tokens || ($0.tokens == $1.tokens && $0.name < $1.name) }
            .prefix(HeatmapHover.maximumEntries)
            .map { $0 }
    }

    private static func hourlyHeatmap(
        events: [TokenEvent], range: ClosedRange<Date>, tools: Set<ToolID>,
        calendar: Calendar, maxColumns: Int, intervalo: SampleInterval? = nil
    ) -> HeatmapResult {
        let columnHours = heatmapColumnHours(
            for: range, maxColumns: maxColumns, calendar: calendar, escolhido: intervalo)
        let rowHours = heatmapRowHours(for: range, calendar: calendar, escolhido: intervalo)
        let rows = 24 / rowHours
        let lowerSeconds =
            range.lowerBound.timeIntervalSince1970 + Double(calendar.timeZone.secondsFromGMT(for: range.lowerBound))
        let endSeconds =
            range.upperBound.timeIntervalSince1970 + Double(calendar.timeZone.secondsFromGMT(for: range.upperBound))
        let bloco = Double(columnHours * 3600)
        // Colunas na hora cheia (multiplo do tamanho da coluna desde a meia-noite; coluna de dia = 00h a
        // 24h): uma por bloco que o periodo toca. O primeiro e o ultimo (o atual) podem ser parciais; a
        // parte fora do periodo fica vazia. Nenhum evento sai da grade e nenhuma celula junta dois dias.
        // Hoje: o dia inteiro, horas por vir vazias.
        let mesmoDia = calendar.isDate(range.lowerBound, inSameDayAs: range.upperBound)
        let primeiro = Foundation.floor(lowerSeconds / bloco)
        // Bloco atual = o que contem o instante anterior ao fim (fim na meia-noite nao abre bloco vazio).
        let tocados = Int(max(1, ceil(endSeconds / bloco) - primeiro))
        let columns = mesmoDia ? max(24 / columnHours, tocados) : tocados
        let origin =
            mesmoDia ? calendar.startOfDay(for: range.lowerBound) : civilDate(primeiro * bloco, calendar: calendar)
        let originSeconds = origin.timeIntervalSince1970 + Double(calendar.timeZone.secondsFromGMT(for: origin))
        var cells = hourlyCells(
            origin: origin, dimensions: (columns, rows), columnHours: columnHours,
            range: range, calendar: calendar)
        var maxTokens = 0
        var modelosPorCelula: [Int: [String: Int]] = [:]
        var toolsPorCelula: [Int: [ToolID: Int]] = [:]
        var offsets = CivilOffsets(calendar.timeZone)
        var nomes: [String: String] = [:]
        for event in lazyFiltered(events, range: range, tools: tools) {
            let civilSeconds = event.date.timeIntervalSince1970 + Double(offsets.offset(for: event.date))
            let hour = (Int(Foundation.floor(civilSeconds / 3600)) % 24 + 24) % 24
            let seconds = civilSeconds - originSeconds
            // Horas civis agrupam a hora repetida do DST na mesma celula.
            let column = min(columns - 1, max(0, Int(seconds / Double(columnHours * 3600))))
            let index = column * rows + hour / rowHours
            cells[index].tokens = max(0, cells[index].tokens) + event.total
            maxTokens = max(maxTokens, cells[index].tokens)
            if !event.model.isEmpty {
                modelosPorCelula[index, default: [:]][cachedNormalizedModel(event, cache: &nomes), default: 0] +=
                    event.total
            }
            toolsPorCelula[index, default: [:]][event.tool, default: 0] += event.total
        }
        for index in cells.indices where cells[index].tokens > 0 {
            cells[index].hover = HeatmapHover(
                models: hoverEntries(modelosPorCelula[index] ?? [:]),
                tools: hoverEntries(
                    (toolsPorCelula[index] ?? [:]).reduce(into: [String: Int]()) { $0[$1.key.rawValue] = $1.value }))
        }
        return HeatmapResult(
            cells: cells, max: maxTokens, rows: rows, columns: columns,
            rowLabels: (0..<rows).map { String(format: "%02dh", $0 * rowHours) }
        )
    }

    private static func hourlyCells(
        origin: Date, dimensions: (columns: Int, rows: Int), columnHours: Int,
        range: ClosedRange<Date>, calendar: Calendar
    ) -> [HeatmapCell] {
        let columns = dimensions.columns
        let rows = dimensions.rows
        let originComponents = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: origin)
        // Data `horas` depois da origem, por componentes (hora civil, estavel no horario de verao).
        func depois(_ horas: Int) -> Date {
            var components = originComponents
            components.hour = (components.hour ?? 0) + horas
            return calendar.date(from: components) ?? origin
        }
        // Faixa de cada celula: a da linha dentro do dia (multi-dia, coluna = dia) ou a coluna inteira.
        let horasDaFaixa = rows > 1 ? 24 / rows : columnHours
        return (0..<columns).flatMap { column in
            let date = depois(column * columnHours)
            return (0..<rows).map { row in
                // Faixa ainda por vir no dia atual fica fora do periodo (vazia), nao zerada.
                let inicioFaixa = depois(column * columnHours + (rows > 1 ? row * horasDaFaixa : 0))
                let fimFaixa = depois(column * columnHours + (rows > 1 ? row * horasDaFaixa : 0) + horasDaFaixa)
                let outside = inicioFaixa > range.upperBound || fimFaixa <= range.lowerBound
                var celula = HeatmapCell(date: date, tokens: outside ? -1 : 0, weekIndex: column, rowIndex: row)
                // Periodo da propria celula (a faixa do dia, nao o dia inteiro): e o que o mouse over mostra.
                celula.spanStart = inicioFaixa
                celula.spanEnd = fimFaixa
                return celula
            }
        }
    }

    /// Data local de um instante em segundos civis (segundos UTC + fuso): monta pelos componentes, para a
    /// hora cheia nao escorregar uma hora no dia da troca de horario de verao.
    private static func civilDate(_ civilSeconds: Double, calendar: Calendar) -> Date {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(secondsFromGMT: 0) ?? calendar.timeZone
        let partes = utc.dateComponents(
            [.year, .month, .day, .hour], from: Date(timeIntervalSince1970: civilSeconds))
        return calendar.date(from: partes) ?? Date(timeIntervalSince1970: civilSeconds)
    }

    /// Dias de conteúdo do período (duração), não contagem inclusiva (7 ≠ 8).
    public static func heatmapContentDays(for range: ClosedRange<Date>, calendar: Calendar = .current) -> Int {
        let offset =
            calendar.timeZone.secondsFromGMT(for: range.upperBound)
            - calendar.timeZone.secondsFromGMT(for: range.lowerBound)
        return max(1, Int(ceil((range.upperBound.timeIntervalSince(range.lowerBound) + Double(offset)) / 86400)))
    }

    /// Horas por coluna no eixo X. Quadrado fixo; 1/2/4/6/8/12h conforme período e largura.
    public static func heatmapColumnHours(
        for range: ClosedRange<Date>, maxColumns: Int = 52, calendar: Calendar = .current,
        escolhido: SampleInterval? = nil
    ) -> Int {
        // Multi-dia (linhas = faixas da hora do dia): a coluna e o DIA. Coluna de 4 h com linha de 4 h da
        // hora do dia so acende a faixa do proprio horario e o mapa virava uma diagonal (escada).
        if heatmapRowHours(for: range, calendar: calendar, escolhido: escolhido) < 24 { return 24 }
        let totalHours = max(heatmapContentDays(for: range, calendar: calendar) * 24, 1)
        let cap = max(maxColumns, 8)
        // UMA coisa define a grade: o seletor Intervalo do painel. O escolhido
        // vale a partir de si mesmo e so engrossa (mesma escada) quando a
        // coluna nao caberia na largura — 1 hora sobre 30 dias nao existe.
        let escada = [1, 2, 4, 6, 8, 12, 24]
        // Horas do escolhido (1, 4, 6, 12); dia ou maior = 24; nil comeca em 1.
        let inicio = escolhido.map { min(24, max(1, $0.seconds / 3600)) } ?? 1
        if escolhido == nil {
            for hours in [1, 2, 4, 6, 8, 12] where (totalHours + hours - 1) / hours <= cap {
                return hours
            }
            return 24
        }
        for hours in escada where hours >= inicio {
            if (totalHours + hours - 1) / hours <= cap { return hours }
        }
        return 24
    }

    /// Faixas do eixo Y (hora do dia). Independente do X — multi-dia nunca vira 1 linha.
    /// Multi-dia: o seletor Intervalo define a altura da faixa (1, 4, 6 ou 12 h); a coluna e o dia.
    public static func heatmapRowHours(
        for range: ClosedRange<Date>, calendar: Calendar = .current, escolhido: SampleInterval? = nil
    ) -> Int {
        let days = heatmapContentDays(for: range, calendar: calendar)
        if days <= 1 {
            return 24  // 1 dia: tempo no eixo X (colunas de 1h)
        }
        switch escolhido {
        case .hours1: return 1
        case .hours4: return 4
        case .hours6: return 6
        case .hours12: return 12
        default: break
        }
        if days <= 21 {
            return 4  // semana: 00h…20h (6 linhas)
        }
        return 2  // mês: 12 linhas de 2h
    }

    /// slotsPerDay = colunas por dia (eixo X); rowHours = faixa vertical (eixo Y). Escalas separadas.
    public static func heatmapPlan(for range: ClosedRange<Date>, maxColumns: Int = 52) -> (
        slotsPerDay: Int, rowHours: Int
    ) {
        let columnHours = heatmapColumnHours(for: range, maxColumns: maxColumns)
        let rowHours = heatmapRowHours(for: range)
        let slotsPerDay = max(1, 24 / columnHours)
        return (slotsPerDay, rowHours)
    }

    public static func headingMarks(
        cells: [HeatmapCell],
        columns: Int,
        rows: Int,
        calendar: Calendar = .current,
        maxLabels: Int = 10
    ) -> [(column: Int, text: String)] {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "pt_BR")
        formatter.timeZone = calendar.timeZone
        // Grades multidia usam datas; a grade de um dia mantem as horas.
        formatter.dateFormat = rows <= 1 && columns <= 24 ? "HH:mm" : "dd/MM"
        guard columns > 0 else { return [] }

        func label(for column: Int) -> String? {
            guard
                let cell = cells.first(where: { $0.weekIndex == column && $0.rowIndex == 0 })
                    ?? cells.first(where: { $0.weekIndex == column })
            else {
                return nil
            }
            return formatter.string(from: cell.date)
        }

        // No modo diário (hora×dia), limitar rótulos para não empilhar dd/MM.
        let limit = max(2, maxLabels)
        let step = max(1, Int(ceil(Double(columns) / Double(limit))))
        var marks: [(column: Int, text: String)] = []
        var lastText = ""
        var column = 0
        while column < columns {
            if let text = label(for: column), text != lastText || marks.isEmpty {
                marks.append((column, text))
                lastText = text
            }
            column += step
        }
        let lastColumn = columns - 1
        if let text = label(for: lastColumn) {
            if let previous = marks.last {
                // Só acrescenta o fim se couber sem colidir com o anterior.
                if lastColumn - previous.column >= step, text != previous.text {
                    marks.append((lastColumn, text))
                }
            } else {
                marks.append((lastColumn, text))
            }
        }
        return marks
    }

    public static func heatmapColumnCaption(
        columns: Int, range: ClosedRange<Date>, maxColumns: Int = 52,
        escolhido: SampleInterval? = nil
    ) -> String {
        if granularity(for: range) != .hour {
            return "\(columns) semanas"
        }
        let days = heatmapContentDays(for: range)
        let daysText = days == 1 ? "1 dia" : "\(days) dias"
        let columnHours = heatmapColumnHours(for: range, maxColumns: maxColumns, escolhido: escolhido)
        if columnHours < 24 {
            return "\(daysText) · \(columnHours)h"
        }
        // Coluna de dia: o "Xh" das faixas de LINHA nao pode aparecer aqui (o
        // usuario le como largura de coluna).
        return days > 1 ? "\(daysText) · coluna por dia" : daysText
    }
}

public enum HeatmapLayout {
    public static let minCell = 8.0
    /// Altura da celula (largura minima): nao muda entre semana,
    /// mes e ano, entao a grade tem sempre o mesmo formato entre datas.
    public static let maxCell = 24.0
    /// A celula e um retangulo: com largura sobrando ela estica na horizontal
    /// ate este teto para a grade ocupar o painel, sem virar listra. Esticada
    /// aqui e so na largura; a altura permanece a de sempre.
    public static let maxCellWidth = 48.0
    public static let gap = 3.0
    public static let labelWidth = 28.0

    public static func cell(
        availableWidth: Double,
        availableHeight: Double,
        columns: Int,
        rows: Int
    ) -> (width: Double, height: Double) {
        let cols = Double(max(columns, 1))
        let natural = availableWidth / cols - gap
        let width = min(maxCellWidth, max(minCell, natural))
        // Nunca mais alta que larga: em painel apertado ela volta a ser quadrada
        // (e encolhe como antes) em vez de virar listra em pe.
        let height = min(maxCell, width)
        _ = availableHeight
        _ = rows
        return (width, height)
    }

    /// O cartao "Mais usados" so fica ao lado quando a celula ali tem pelo menos
    /// dois tercos da altura de sempre (16 pt); mais apertada, a grade ganha a
    /// largura toda e o cartao desce. Com a celula minima (8 pt) o PNG de 3
    /// meses saia espremido e com um vao abaixo da grade.
    public static func fitsBeside(columns: Int, width: Double) -> Bool {
        Double(max(columns, 1)) * (maxCell * 2 / 3 + gap) <= width
    }

    public static func canvasHeight(rows: Int, cell: Double) -> Double {
        Double(max(rows, 1)) * (cell + gap)
    }
}
