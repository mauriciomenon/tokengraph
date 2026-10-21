import Foundation

public enum BucketGranularity: Sendable {
    case hour
    case day
}

/// Tamanho de cada amostra dos graficos temporais, escolhido no painel. A escada
/// cobre de uma hora a quatro semanas, com alinhamento de calendario (hora dentro
/// do dia, dia no inicio do dia, semanas contadas de uma segunda de 1970).
public enum SampleInterval: String, Codable, Sendable, CaseIterable, CustomStringConvertible {
    case hours1, hours4, hours6, hours12, days1, weeks1, weeks2, weeks4
    /// Blocos de calendario (mes, trimestre, semestre, ano), so no painel Modelos mais utilizados.
    case months1, months3, months6, years1

    public var description: String {
        switch self {
        case .hours1: "1 hora"
        case .hours4: "4 horas"
        case .hours6: "6 horas"
        case .hours12: "12 horas"
        case .days1: "1 dia"
        case .weeks1: "1 semana"
        case .weeks2: "2 semanas"
        case .weeks4: "4 semanas"
        case .months1: "1 mês"
        case .months3: "1 trimestre"
        case .months6: "1 semestre"
        case .years1: "1 ano"
        }
    }

    /// Duracao do bloco. Nos de calendario e a media (o mes real tem 28 a 31 dias): serve para
    /// largura de barra e escala; piso, fim e rotulo do bloco usam o calendario (`floor`/`next`).
    public var seconds: Int {
        switch self {
        case .hours1: 3600
        case .hours4: 14_400
        case .hours6: 21_600
        case .hours12: 43_200
        case .days1: 86_400
        case .weeks1: 604_800
        case .weeks2: 1_209_600
        case .weeks4: 2_419_200
        case .months1: 2_629_746
        case .months3: 7_889_238
        case .months6: 15_778_476
        case .years1: 31_556_952
        }
    }

    /// Meses de um bloco de calendario; nil nos blocos de duracao fixa.
    public var calendarMonths: Int? {
        switch self {
        case .months1: 1
        case .months3: 3
        case .months6: 6
        case .years1: 12
        default: nil
        }
    }

    /// Intervalos que o seletor do painel oferece: os de calendario so no Modelos mais utilizados.
    public static func options(for kind: ChartKind) -> [SampleInterval] {
        allCases.filter { $0.calendarMonths == nil || kind == .leaderModel }
    }

    /// Bloco ao qual a data pertence.
    public func floor(_ date: Date, calendar: Calendar = .current) -> Date {
        switch self {
        case .hours1:
            let offset = Double(calendar.timeZone.secondsFromGMT(for: date))
            let stamp = date.timeIntervalSince1970
            let inicio = Date(timeIntervalSince1970: ((stamp + offset) / 3600).rounded(.down) * 3600 - offset)
            // Mudancas de meia hora produzem um bloco parcial na transicao.
            if let transicao = calendar.timeZone.nextDaylightSavingTimeTransition(
                after: date.addingTimeInterval(-3600)), transicao <= date, transicao > inicio {
                return transicao
            }
            return inicio
        case .hours4, .hours6, .hours12:
            let horas = calendar.component(.hour, from: date)
            let passo = seconds / 3600
            return calendar.date(bySettingHour: (horas / passo) * passo, minute: 0, second: 0, of: date)
                ?? calendar.startOfDay(for: date)
        case .days1:
            return calendar.startOfDay(for: date)
        case .weeks1, .weeks2, .weeks4:
            // Grade de semanas ancorada em SEGUNDA-feira, igual para 1, 2 e 4
            // semanas e igual a grade do heatmap. O deslocamento sai do proprio
            // dia (0 = segunda ... 6 = domingo) e nao do inicio de semana do
            // calendario: era isso que jogava segunda a sabado para o grupo da
            // semana ANTERIOR (o piso nao era idempotente).
            let segunda = calendar.mondayStart(of: date)
            let passo = max(1, seconds / (7 * 86_400))
            guard passo > 1,
                let referencia = calendar.date(from: DateComponents(year: 1970, month: 1, day: 5))
            else { return segunda }
            let semanas = Int((segunda.timeIntervalSince(referencia) / (7 * 86_400)).rounded())
            let inicio = (semanas / passo) * passo
            return calendar.date(byAdding: .day, value: inicio * 7, to: referencia) ?? segunda
        case .months1, .months3, .months6, .years1:
            // Mes, trimestre (jan, abr, jul, out), semestre (jan, jul) ou ano: primeiro dia, 00h local.
            let meses = calendarMonths ?? 1
            let partes = calendar.dateComponents([.year, .month], from: date)
            let mes = ((partes.month ?? 1) - 1) / meses * meses + 1
            return calendar.date(from: DateComponents(year: partes.year, month: mes, day: 1))
                ?? calendar.startOfDay(for: date)
        }
    }

    /// Inicio do bloco seguinte ao informado.
    public func next(after inicio: Date, calendar: Calendar = .current) -> Date? {
        switch self {
        case .hours1:
            let seguinte = calendar.nextDate(
                after: inicio, matching: DateComponents(minute: 0, second: 0),
                matchingPolicy: .nextTime, repeatedTimePolicy: .first)
            if let transicao = calendar.timeZone.nextDaylightSavingTimeTransition(after: inicio),
                transicao > inicio, let seguinte, transicao < seguinte {
                return transicao
            }
            return seguinte
        case .hours4, .hours6, .hours12:
            let passo = seconds / 3600
            let hora = ((calendar.component(.hour, from: inicio) / passo + 1) * passo) % 24
            return calendar.nextDate(
                after: inicio, matching: DateComponents(hour: hora, minute: 0, second: 0),
                matchingPolicy: .nextTime, repeatedTimePolicy: .first)
        case .days1:
            // startOfDay depois de somar: sem isso o cursor "anda" 01:00 nos dias
            // seguintes a virada de horario de verao a meia-noite e o bloco nao
            // casa mais com a chave do dia (as barras ficavam vazias).
            let seguinte = calendar.date(byAdding: .day, value: 1, to: inicio) ?? inicio
            return calendar.startOfDay(for: seguinte)
        case .weeks1, .weeks2, .weeks4:
            let seguinte = calendar.date(byAdding: .day, value: seconds / 86_400, to: inicio) ?? inicio
            return calendar.startOfDay(for: seguinte)
        case .months1, .months3, .months6, .years1:
            let seguinte = calendar.date(byAdding: .month, value: calendarMonths ?? 1, to: inicio) ?? inicio
            return floor(seguinte, calendar: calendar)
        }
    }

    /// Regra automatica de cada familia de grafico.
    public static func automatic(for range: ClosedRange<Date>) -> SampleInterval {
        let segundos = range.upperBound.timeIntervalSince(range.lowerBound)
        if segundos <= 2 * 86_400 { return .hours1 }
        return segundos <= 120 * 86_400 ? .days1 : .weeks1
    }

    /// Padrao do grafico Modelos mais utilizados (um lider por bloco): hoje e 24 h de 4 em 4 h;
    /// 7 dias e semana atual por dia; mes atual e 30 dias por semana; 3 meses de 2 em 2 semanas;
    /// 6 meses, ano atual e 365 dias em blocos de 4 semanas (a escada nao tem mes de calendario).
    /// Os periodos correntes valem pelo periodo inteiro, nao pelo trecho ja passado (semana atual
    /// na segunda continua por dia); personalizado e sem periodo usam a duracao.
    public static func leaderDefault(for range: ClosedRange<Date>, preset: PeriodPreset? = nil) -> SampleInterval {
        switch preset {
        case .today, .last24h: return .hours4
        case .currentWeek, .last7d, .weeks2: return .days1
        case .currentMonth, .last30d: return .weeks1
        case .threeMonths: return .weeks2
        case .sixMonths, .currentYear, .last365d: return .weeks4
        case .custom, nil: break
        }
        let dias = range.upperBound.timeIntervalSince(range.lowerBound) / 86_400
        if dias <= 2 { return .hours4 }
        if dias <= 8 { return .days1 }
        if dias <= 32 { return .weeks1 }
        if dias <= 120 { return .weeks2 }
        return .weeks4
    }

    /// Escada de intervalos para engrossar barras agrupadas.
    static let escadaLegivel: [SampleInterval] =
        [.hours1, .hours6, .hours12, .days1, .weeks1, .weeks2, .weeks4]

    /// Barras agrupadas inteligentes em relacao ao periodo: enquanto a largura
    /// estimada de cada barra (faixa do bloco dividida pelas ferramentas do
    /// grupo) ficar abaixo do piso, o intervalo engrossa um passo. Periodos
    /// longos com intervalo fino viravam fio de cabelo com espaco morto.
    public static func legivelParaBarras(
        escolhido: SampleInterval, janela: Double, ferramentas: Int, largura: Double, piso: Double = 3
    ) -> SampleInterval {
        // O escolhido e o primeiro degrau mesmo fora da escada (4 h nao esta nela
        // para nao mudar o automatico das linhas); depois sobe pelos mais grossos.
        let degraus = [escolhido] + escadaLegivel.filter { $0.seconds > escolhido.seconds }
        var atual = escolhido
        for passo in degraus {
            atual = passo
            let blocos = max(1.0, janela / Double(atual.seconds))
            let larguraBarra = largura / blocos / Double(max(1, ferramentas))
            if larguraBarra >= piso { return atual }
        }
        return atual
    }

    /// Intervalo EFETIVO desenhado num painel. Unica conta para a tela e para o
    /// PNG do export (antes eram duas copias que divergiam no numero de
    /// ferramentas e no piso da barra agrupada).
    /// - Mapa de calor: o escolhido puro (nil = automatico pela largura).
    /// - Linha: o escolhido vale; no automatico, o passo mais fino que cabe.
    /// - Barras: o escolhido (ou o automatico) engrossado pela escada de
    ///   legibilidade; barra agrupada usa o piso do layout do grupo.
    /// `larguraContainer` e a do grafico inteiro; a calha do eixo Y sai aqui.
    /// Container ainda nao medido (<= 70 pt) usa a largura tipica de 1500.
    public static func efetivo(
        kind: ChartKind, escolhido: SampleInterval?, range: ClosedRange<Date>, preset: PeriodPreset? = nil,
        larguraContainer: Double, ferramentasPorBloco: Int
    ) -> SampleInterval? {
        let calhaEixoY = 65.0
        let largura = larguraContainer > 70 ? larguraContainer - calhaEixoY : 1_500
        // Bloco de calendario guardado num painel que mudou de tipo: os outros graficos voltam ao automatico.
        let escolhido = escolhido.flatMap { options(for: kind).contains($0) ? $0 : nil }
        if kind == .heatmap { return escolhido }
        let base = escolhido
            ?? (kind == .leaderModel ? leaderDefault(for: range, preset: preset) : automatic(for: range))
        guard kind.usesBars else {
            return escolhido ?? automaticoParaLinha(range: range, largura: largura)
        }
        let porBloco = kind == .bar ? max(1, ferramentasPorBloco) : 1
        return legivelParaBarras(
            escolhido: base,
            janela: range.upperBound.timeIntervalSince(range.lowerBound),
            ferramentas: porBloco,
            largura: largura,
            // Empilhado: piso da barra sobre a ocupacao (Aggregation); barra agrupada deriva
            // do layout do grupo (barra >= 5 pt com vaos e ocupacao de 75%).
            piso: kind == .bar
                ? Aggregation.pisoEscadaAgrupada(ferramentas: porBloco) : Aggregation.pisoEscadaEmpilhada)
    }

    /// Intervalo automatico de LINHA: o grafico de linha LIGA ponto a ponto,
    /// entao o desenho anguloso vem de passo grosso demais — uma amostra por DIA
    /// numa semana liga 7 totais diarios em reta e esconde o formato real do dia
    /// (era o comportamento do `automatic`, que escolhe por DURACAO). Aqui o
    /// passo e o MAIS FINO da escada que ainda caiba na largura com pelo menos
    /// `minimoPorPonto` de largura por amostra: semana sai de 6 em 6 h, dois dias
    /// de hora em hora, mes de 12 em 12 h. Nenhum valor e inventado (mesmo dado
    /// real, passo menor) e a legenda "Cada ponto cobre X" acompanha.
    ///
    /// Nunca devolve passo MAIS GROSSO que a regra por duracao: o automatico de
    /// linha so pode ficar mais fino, nunca piorar periodos longos.
    public static func automaticoParaLinha(
        range: ClosedRange<Date>, largura: Double, minimoPorPonto: Double = 12
    ) -> SampleInterval {
        let janela = range.upperBound.timeIntervalSince(range.lowerBound)
        let larguraValida = max(80, largura)
        var escolhido = escadaLegivel.last ?? .weeks4
        for passo in escadaLegivel {
            let pontos = max(1.0, janela / Double(passo.seconds))
            if larguraValida / pontos >= minimoPorPonto {
                escolhido = passo
                break
            }
        }
        let porDuracao = automatic(for: range)
        guard let indiceEscolhido = escadaLegivel.firstIndex(of: escolhido),
            let indiceDuracao = escadaLegivel.firstIndex(of: porDuracao)
        else { return escolhido }
        return indiceEscolhido <= indiceDuracao ? escolhido : porDuracao
    }
}
