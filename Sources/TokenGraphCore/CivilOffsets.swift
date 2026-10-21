import Foundation

/// Deslocamento do fuso (segundos em relacao ao GMT) sem consultar o fuso a
/// cada evento. O deslocamento so muda na troca de horario de verao: guarda um
/// valor por dia UTC e, no dia da troca, consulta o fuso de verdade. Consultar
/// `secondsFromGMT(for:)` para cada um dos ~265 mil eventos, a cada desenho,
/// era parte do custo que travava a rolagem.
struct CivilOffsets {
    let timeZone: TimeZone
    private var porDia: [Int: Int] = [:]
    private var diasComTroca: Set<Int> = []

    init(_ timeZone: TimeZone) { self.timeZone = timeZone }

    mutating func offset(for date: Date) -> Int {
        let dia = Int((date.timeIntervalSince1970 / 86_400).rounded(.down))
        if let fixo = porDia[dia] { return fixo }
        if diasComTroca.contains(dia) { return timeZone.secondsFromGMT(for: date) }
        let inicio = Date(timeIntervalSince1970: Double(dia) * 86_400)
        let noInicio = timeZone.secondsFromGMT(for: inicio)
        // Mesmo deslocamento no primeiro e no ultimo segundo do dia: sem troca nele.
        if noInicio == timeZone.secondsFromGMT(for: inicio.addingTimeInterval(86_399)) {
            porDia[dia] = noInicio
            return noInicio
        }
        diasComTroca.insert(dia)
        return timeZone.secondsFromGMT(for: date)
    }
}

/// Inicio do dia civil com cache por dia: `startOfDay` por evento era caro.
struct DayStarts {
    let calendar: Calendar
    private var offsets: CivilOffsets
    private var cache: [Int: Date] = [:]

    init(calendar: Calendar) {
        self.calendar = calendar
        offsets = CivilOffsets(calendar.timeZone)
    }

    mutating func start(of date: Date) -> Date {
        let civil = date.timeIntervalSince1970 + Double(offsets.offset(for: date))
        let slot = Int((civil / 86_400).rounded(.down))
        if let dia = cache[slot] { return dia }
        let dia = calendar.startOfDay(for: date)
        cache[slot] = dia
        return dia
    }
}
