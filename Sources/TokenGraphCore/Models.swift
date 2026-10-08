import Foundation

public enum ColorMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case brand
    case discreteBlue
    case discreteGreen
    case github
    case fire
    case ice
    case mono

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .brand: "Cores das ferramentas"
        case .discreteBlue: "Discreto azul"
        case .discreteGreen: "Discreto verde"
        case .github: "GitHub"
        case .fire: "Fogo"
        case .ice: "Gelo"
        case .mono: "Mono"
        }
    }
}

/// Periodos em duas semanticas: correntes (Hoje, Mes atual, Ano atual comecam
/// a 0h local) e janelas moveis (Ultimas 24 h, 7, 30 ou 365 dias contam para
/// tras a partir de agora). Os dois sao validos e ficam lado a lado no menu;
/// correntes agrupam no fim, antes do Personalizado.
extension Calendar {
    /// Segunda-feira as 0h da semana local que contem a data: ancora unica do
    /// produto (preset "Semana atual", piso do agrupamento semanal e grade do
    /// heatmap), independente de `firstWeekday`. Com o inicio de semana do
    /// calendario, segunda a sabado caia na semana anterior.
    func mondayStart(of date: Date) -> Date {
        let dia = startOfDay(for: date)
        let deslocamento = (component(.weekday, from: dia) + 5) % 7
        // Normaliza de novo: em zona cujo horario de verao vira a MEIA-NOITE
        // (Santiago, Havana, Cairo...) nao existe 00:00 no dia da virada e somar
        // dias a partir do startOfDay devolve 01:00 — a ancora deixava de ser
        // meia-noite e uma semana virava dois blocos.
        let alvo = self.date(byAdding: .day, value: -deslocamento, to: dia) ?? dia
        return startOfDay(for: alvo)
    }
}

public enum PeriodPreset: String, CaseIterable, Identifiable, Codable, Sendable {
    case today, last24h, currentWeek, last7d, weeks2, currentMonth, last30d
    case threeMonths, sixMonths, currentYear, last365d, custom

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .today: "Hoje"
        case .last24h: "Últimas 24 h"
        case .currentWeek: "Semana atual"
        case .last7d: "Últimos 7 dias"
        case .weeks2: "Últimas 2 semanas"
        case .last30d: "Últimos 30 dias"
        case .threeMonths: "Últimos 3 meses"
        case .sixMonths: "Últimos 6 meses"
        case .currentMonth: "Mês atual"
        case .last365d: "Últimos 365 dias"
        case .currentYear: "Ano atual"
        case .custom: "Personalizado"
        }
    }

    /// Duracao das janelas moveis, contada para tras a partir de agora.
    /// Dias e meses seguem o calendario; 24 h e duracao fixa de relogio, nao
    /// o dia civil que encolhe ou cresce na virada de DST.
    public var duration: DateComponents? {
        switch self {
        case .last7d: DateComponents(day: -7)
        case .weeks2: DateComponents(day: -14)
        case .last30d: DateComponents(day: -30)
        case .threeMonths: DateComponents(month: -3)
        case .sixMonths: DateComponents(month: -6)
        case .last365d: DateComponents(day: -365)
        case .today, .currentWeek, .currentMonth, .currentYear, .custom, .last24h: nil
        }
    }

    /// Janela movil medida em segundos exatos; hoje so as ultimas 24 h.
    public var fixedSeconds: TimeInterval? {
        switch self {
        case .last24h: 86400
        default: nil
        }
    }

    /// Inicio da janela do preset ancorada em `now` (fim = now). Unica conta
    /// para o periodo global, o periodo proprio dos paineis e a recarga.
    public func inicioAncorado(em now: Date) -> Date {
        Aggregation.range(preset: self, from: now, to: now, now: now).lowerBound
    }

    /// Inicio dos periodos correntes a 0h local: hoje, dia 1 do mes e
    /// 1 de janeiro. Presets de janela movel e custom nao tem ancora.
    public func currentStart(_ now: Date = Date(), calendar: Calendar = .current) -> Date? {
        switch self {
        case .today:
            calendar.startOfDay(for: now)
        case .currentWeek:
            calendar.mondayStart(of: now)
        case .currentMonth:
            calendar.date(from: calendar.dateComponents([.year, .month], from: now))
        case .currentYear:
            calendar.date(from: calendar.dateComponents([.year], from: now))
        default:
            nil
        }
    }

    /// Valores gravados por versoes antigas viram o preset equivalente da
    /// semantica nova, para preferencias e layout salvos continuarem validos.
    public static func migrated(rawValue: String) -> PeriodPreset {
        switch rawValue {
        case "day": .last24h
        case "week": .last7d
        case "month": .last30d
        case "year": .last365d
        case "fifteenDays": .weeks2
        default: PeriodPreset(rawValue: rawValue) ?? .last7d
        }
    }

    public init(from decoder: Decoder) throws {
        let raw = (try? decoder.singleValueContainer().decode(String.self)) ?? ""
        let preset = Self.migrated(rawValue: raw)
        if preset == .last7d, raw != "last7d", raw != "week" {
            // Valor fora do catalogo nao deve passar despercebido: cache ou
            // layout gravados com problema continuam trazendo o fallback.
            AppLog.cache.notice("periodo desconhecido \(raw, privacy: .public); usando Ultimos 7 dias")
        }
        self = preset
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}
