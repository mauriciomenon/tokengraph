import Foundation

extension Aggregation {
    /// Passo do eixo X: 2h quando o intervalo cabe; senão 1/4, 1/3 ou 1/2 dia; depois dia/semana.
    public static func axisStep(for range: ClosedRange<Date>) -> TimeInterval {
        let duration = max(range.upperBound.timeIntervalSince(range.lowerBound), 3600)
        let twoHours: TimeInterval = 2 * 3600
        let quarterDay: TimeInterval = 6 * 3600
        let thirdDay: TimeInterval = 8 * 3600
        let halfDay: TimeInterval = 12 * 3600
        let day: TimeInterval = 86400
        let maxTicks = 12.0
        if granularity(for: range) == .hour {
            let candidates: [TimeInterval] = [twoHours, quarterDay, thirdDay, halfDay, day, 2 * day, 7 * day]
            return candidates.first { duration / $0 <= maxTicks } ?? 14 * day
        }
        let candidates: [TimeInterval] = [day, 2 * day, 7 * day, 14 * day]
        return candidates.first { duration / $0 <= maxTicks } ?? 30 * day
    }

    /// Ticks do eixo X de graficos de BARRA: no CENTRO de cada barra do
    /// intervalo — o rotulo do dia fica bem no meio da respectiva barra, como
    /// pedido. Os ROTULOS vem em STRIDE: todos os blocos ganham a grade
    /// pontilhada, mas so 1 a cada N rotula (N sai da largura), SEM cortar o
    /// fim — o limite antigo de 20 deixava o final do eixo sem marcacao
    /// nenhuma. Graficos de LINHA seguem com os ticks por escala (o ponto
    /// esta no instante real).
    public static func barAxisTicks(
        for range: ClosedRange<Date>, interval: SampleInterval, calendar: Calendar = .current,
        larguraRotulos: Double = 1_200, larguraRotulo: Double = 38
    ) -> [Date] {
        // Todos os centros de bloco (grade menor).
        var centros: [Date] = []
        var cursor = interval.floor(range.lowerBound, calendar: calendar)
        while cursor < range.upperBound, centros.count < 400 {
            centros.append(
                barSpan(for: cursor, interval: interval, calendar: calendar).center)
            cursor =
                interval.next(after: cursor, calendar: calendar)
                ?? range.upperBound.addingTimeInterval(1)
        }
        guard !centros.isEmpty else { return [] }
        // Stride de ROTULOS: no maximo o que cabe na largura, sem poluir, e o
        // ULTIMO bloco sempre rotulado (cobertura ate o fim).
        let maximoRotulos = max(2, min(16, Int(larguraRotulos / larguraRotulo)))
        let stride = max(1, (centros.count + maximoRotulos - 1) / maximoRotulos)
        var rotulados =
            stride == 1
            ? centros
            : centros.enumerated().compactMap { indice, centro in
                indice % stride == 0 || indice == centros.count - 1 ? centro : nil
            }
        // Stride > 1 pode encostar o ultimo no penultimo: dropa o penultimo.
        if stride > 1, rotulados.count >= 2,
            rotulados[rotulados.count - 2] == centros[max(0, centros.count - 2)],
            rotulados.last == centros.last,
            centros.count >= 2,
            rotulados.count >= 2,
            centros[centros.count - 1].timeIntervalSince(centros[centros.count - 2])
                < Double(interval.seconds) {
            rotulados.remove(at: rotulados.count - 2)
        }
        return rotulados
    }

    /// Rotulos em STRIDE para ticks por ESCALA (graficos de LINHA): mesma regra
    /// do eixo de barra — no maximo o que cabe na largura, sem cortar o fim. O
    /// texto do eixo de linha passou a ser desenhado por nos (o `AxisValueLabel`
    /// do Charts ancora pela ESQUERDA no tick), entao o Charts nao faz mais a
    /// propria contencao de colisao: sem stride, periodo longo em painel
    /// estreito encavala os dias.
    public static func labelsInStride(
        _ ticks: [Date], larguraRotulos: Double, larguraRotulo: Double = 38
    ) -> [Date] {
        guard ticks.count > 1 else { return ticks }
        let maximo = max(2, min(16, Int(larguraRotulos / larguraRotulo)))
        let passo = max(1, (ticks.count + maximo - 1) / maximo)
        guard passo > 1 else { return ticks }
        return ticks.enumerated().compactMap { indice, tick in
            indice % passo == 0 || indice == ticks.count - 1 ? tick : nil
        }
    }

    /// Fracao (0...1) da posicao de cada tick dentro do dominio, para
    /// posicionar o rotulo em pixels sem depender do Charts.
    public static func labelFractions(
        ticks: [Date], domain: ClosedRange<Date>
    ) -> [Double] {
        let duracao = domain.upperBound.timeIntervalSince(domain.lowerBound)
        guard duracao > 0 else { return [] }
        return ticks.map {
            max(0, min(1, $0.timeIntervalSince(domain.lowerBound) / duracao))
        }
    }

    /// Grade menor (pontilhada) de BARRA: TODOS os centros de bloco.
    public static func barMinorGrid(
        for range: ClosedRange<Date>, interval: SampleInterval, calendar: Calendar = .current
    ) -> [Date] {
        var centros: [Date] = []
        var cursor = interval.floor(range.lowerBound, calendar: calendar)
        while cursor < range.upperBound, centros.count < 400 {
            centros.append(
                barSpan(for: cursor, interval: interval, calendar: calendar).center)
            cursor =
                interval.next(after: cursor, calendar: calendar)
                ?? range.upperBound.addingTimeInterval(1)
        }
        return centros
    }

    /// Rotulo do tick de BARRA pelo BLOCO (inicio do intervalo que contem a
    /// data): bloco de dia ou maior so com data; bloco de horas com a hora do
    /// inicio (meia-noite vira data, para ancorar o dia).
    public static func barAxisLabel(
        _ date: Date, interval: SampleInterval, calendar: Calendar = .current,
        range: ClosedRange<Date>? = nil
    ) -> String {
        let bloco = interval.floor(date, calendar: calendar)
        if interval.seconds >= 86_400 {
            return dayMonthLabel(bloco, calendar: calendar)
        }
        let hour = calendar.component(.hour, from: bloco)
        let minute = calendar.component(.minute, from: bloco)
        if hour == 0, minute == 0 {
            return dayMonthLabel(bloco, calendar: calendar)
        }
        let hora = String(format: "%02d:%02d", hour, minute)
        // Bloco horario em periodo MULTI-DIA: a hora sozinha nao diz o dia.
        // Meia-noite ancora o dia; as demais mostram dia+hora.
        if let range, range.upperBound.timeIntervalSince(range.lowerBound) > 86_400,
            !calendar.isDate(bloco, inSameDayAs: range.lowerBound) {
            return dayMonthLabel(bloco, calendar: calendar) + " " + hora
        }
        return hora
    }

    public static func axisTicks(for range: ClosedRange<Date>, calendar: Calendar = .current) -> [Date] {
        let step = axisStep(for: range)
        var ticks: [Date] = []
        if step >= 86400 {
            let days = max(Int((step / 86400).rounded()), 1)
            var cursor = calendar.startOfDay(for: range.lowerBound)
            if cursor < range.lowerBound {
                ticks.append(range.lowerBound)
                cursor = calendar.date(byAdding: .day, value: days, to: cursor) ?? cursor
            }
            while cursor <= range.upperBound {
                ticks.append(cursor)
                cursor =
                    calendar.date(byAdding: .day, value: days, to: cursor) ?? range.upperBound.addingTimeInterval(1)
                if ticks.count > 20 { break }
            }
        } else {
            let hours = max(Int((step / 3600).rounded()), 2)
            var cursor = alignToHourStep(range.lowerBound, hours: hours, calendar: calendar)
            if cursor != range.lowerBound { ticks.append(range.lowerBound) }
            if cursor < range.lowerBound {
                cursor = calendar.date(byAdding: .hour, value: hours, to: cursor) ?? cursor
            }
            while cursor <= range.upperBound {
                ticks.append(cursor)
                cursor =
                    calendar.date(byAdding: .hour, value: hours, to: cursor) ?? range.upperBound.addingTimeInterval(1)
                if ticks.count > 20 { break }
            }
        }
        if ticks.isEmpty {
            ticks = [range.lowerBound]
        } else if ticks.count > 1, ticks[1].timeIntervalSince(ticks[0]) < step / 2 {
            ticks.remove(at: 1)
        }
        return ticks
    }

    public static func hoverLabel(
        _ date: Date, range: ClosedRange<Date>, calendar: Calendar = .current,
        interval: SampleInterval? = nil
    ) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "pt_BR")
        formatter.timeZone = calendar.timeZone
        // O rotulo segue o intervalo DESENHADO: com amostra de um dia ou mais
        // nao faz sentido mostrar hora no hover.
        let amostra = interval ?? SampleInterval.automatic(for: range)
        formatter.dateFormat = amostra.seconds < 86_400 ? "dd/MM HH:mm" : "dd/MM"
        return formatter.string(from: date)
    }

    public static func axisLabel(_ date: Date, range: ClosedRange<Date>, calendar: Calendar = .current) -> String {
        let step = axisStep(for: range)
        let days = range.upperBound.timeIntervalSince(range.lowerBound) / 86400
        let dayMonth = dayMonthLabel(date, calendar: calendar)
        if step >= 86400 {
            return dayMonth
        }
        let hour = calendar.component(.hour, from: date)
        let minute = calendar.component(.minute, from: date)
        let time = String(format: "%02d:%02d", hour, minute)
        if days <= 1 {
            return time
        }
        if hour == 0 && minute == 0 {
            return dayMonth
        }
        return time
    }

    private static func dayMonthLabel(_ date: Date, calendar: Calendar) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "pt_BR")
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "dd/MM"
        return formatter.string(from: date)
    }

    private static func alignToHourStep(_ date: Date, hours: Int, calendar: Calendar) -> Date {
        let start = calendar.startOfDay(for: date)
        let hour = calendar.component(.hour, from: date)
        let aligned = (hour / hours) * hours
        return calendar.date(byAdding: .hour, value: aligned, to: start) ?? date
    }

    /// Centros dos rotulos do eixo X em coordenadas da view. `positions` vem de
    /// `ChartProxy.position(forX:)`, relativo a area de plotagem, por isso soma
    /// `plotMinX`. Cada centro fica dentro do plot (2 pt de margem) e rotulos que
    /// colidiriam (menos de 4 pt entre si) caem; o ultimo sempre fica.
    /// Devolve os indices mantidos com o centro de cada um.
    public static func axisLabelCenters(
        positions: [Double], widths: [Double], plotMinX: Double, plotMaxX: Double
    ) -> [(index: Int, center: Double)] {
        let gap = 4.0
        let all = zip(positions, widths).enumerated().map { index, item in
            let (position, width) = item
            let center = min(max(plotMinX + position, plotMinX + width / 2 + 2), plotMaxX - width / 2 - 2)
            return (index: index, center: center)
        }
        guard let first = all.first, let last = all.last, all.count > 1 else { return all }
        func right(_ label: (index: Int, center: Double)) -> Double { label.center + widths[label.index] / 2 }
        func left(_ label: (index: Int, center: Double)) -> Double { label.center - widths[label.index] / 2 }
        guard right(first) + gap <= left(last) else { return [last] }
        var kept = [first]
        for label in all.dropFirst().dropLast()
        where left(label) >= right(kept[kept.count - 1]) + gap && right(label) + gap <= left(last) {
            kept.append(label)
        }
        kept.append(last)
        return kept
    }
}
