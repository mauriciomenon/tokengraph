import Foundation

public enum TokenFormat {
    public static func periodo(
        _ range: ClosedRange<Date>, locale: Locale = .current, timeZone: TimeZone = .current
    ) -> String {
        let dates = [range.lowerBound, range.upperBound]
        let seconds = dates.contains { $0.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 60) != 0 }
        let fractions = dates.contains { $0.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1) != 0 }
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = timeZone
        formatter.dateStyle = .short
        formatter.timeStyle = seconds ? .medium : .short
        let format = formatter.dateFormat ?? "dd/MM/yy, HH:mm:ss"
        func text(_ date: Date) -> String {
            guard fractions else { return formatter.string(from: date) }
            let whole = date.timeIntervalSinceReferenceDate.rounded(.down)
            let microseconds = Int(((date.timeIntervalSinceReferenceDate - whole) * 1_000_000).rounded())
            let carry = microseconds == 1_000_000
            let suffix = String(format: "%06d", carry ? 0 : microseconds)
            formatter.dateFormat = format.replacingOccurrences(of: "ss", with: "ss'.\(suffix)'")
            return formatter.string(from: Date(timeIntervalSinceReferenceDate: whole + (carry ? 1 : 0)))
        }
        return "\(text(range.lowerBound)) \u{2192} \(text(range.upperBound))"
    }

    /// Formato compacto com ponto decimal e uma casa: 999, 1.0k, 180.5M, 85.6B.
    public static func people(_ value: Int) -> String {
        let sign = value < 0 ? "-" : ""
        let amount = value.magnitude
        if amount >= 1_000_000_000 {
            return sign + String(format: "%.1fB", Double(amount) / 1_000_000_000)
        }
        if amount >= 1_000_000 {
            return sign + String(format: "%.1fM", Double(amount) / 1_000_000)
        }
        if amount >= 1_000 {
            return sign + String(format: "%.1fk", Double(amount) / 1_000)
        }
        return sign + String(amount)
    }

    /// Percentual positivo com uma casa para preservar a leitura da cobertura.
    public static func percent(_ part: Int, of whole: Int) -> String {
        guard whole > 0, part > 0 else { return "0%" }
        let value = Double(part) / Double(whole) * 100
        return String(format: "%.1f%%", value)
    }
}

public enum ToolSortMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case usage
    case alphabetical
    case custom

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .usage: "Por uso"
        case .alphabetical: "Alfabética"
        case .custom: "Personalizada"
        }
    }
}

public enum ToolOrder {
    public static func sorted(
        _ tools: [ToolID],
        mode: ToolSortMode,
        custom: [String],
        usage: (ToolID) -> Int
    ) -> [ToolID] {
        switch mode {
        case .usage:
            return tools.sorted { lhs, rhs in
                let left = usage(lhs)
                let right = usage(rhs)
                if left != right {
                    return left > right
                }
                return lhs.title.localizedCompare(rhs.title) == .orderedAscending
            }
        case .alphabetical:
            return tools.sorted { $0.title.localizedCompare($1.title) == .orderedAscending }
        case .custom:
            return tools.sorted { lhs, rhs in
                let left = custom.firstIndex(of: lhs.rawValue) ?? Int.max
                let right = custom.firstIndex(of: rhs.rawValue) ?? Int.max
                if left != right {
                    return left < right
                }
                return lhs.title.localizedCompare(rhs.title) == .orderedAscending
            }
        }
    }
}

/// Nome de arquivo para exportacoes: sem espacos, ASCII, com carimbo ISO
/// ate segundos (formato basico, sem dois-pontos, portavel em qualquer disco).
public enum ExportNaming {
    public static func fileName(_ title: String, at date: Date = Date()) -> String {
        let sanitized = String(
            title.map { character -> Character in
                let ascii =
                    character.isASCII
                    && (character.isLetter || character.isNumber
                        || character == "-" || character == "_")
                return ascii ? character : "_"
            })
        let stamp = DateFormatter()
        stamp.locale = Locale(identifier: "en_US_POSIX")
        stamp.dateFormat = "yyyy-MM-dd'T'HHmmss"
        return "TokenGraph-\(sanitized)-\(stamp.string(from: date)).png"
    }
}
