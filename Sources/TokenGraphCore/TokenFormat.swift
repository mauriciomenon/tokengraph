import Foundation

public enum TokenFormat {
    public static func periodo(
        _ range: ClosedRange<Date>, locale: Locale = .current, timeZone: TimeZone = .current
    ) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = timeZone
        formatter.dateStyle = .short
        formatter.timeStyle = .short
        return "\(formatter.string(from: range.lowerBound)) \u{2192} \(formatter.string(from: range.upperBound))"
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
        "TokenGraph-\(sanitized(title))-\(stamp(date)).png"
    }

    /// Pasta de "Exportar todos os gráficos": `tokengraph-2026-10-21T112258`.
    public static func folderName(at date: Date = Date()) -> String {
        "tokengraph-\(stamp(date))"
    }

    /// Arquivo de um painel dentro da pasta: ordem do painel e titulo.
    public static func panelFile(index: Int, title: String) -> String {
        String(format: "%02d-", index) + sanitized(title) + ".png"
    }

    /// Destino padrao: Downloads; se a pasta Downloads nao existir, a pasta pessoal.
    public static func defaultBase(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> URL {
        let downloads = home.appendingPathComponent("Downloads", isDirectory: true)
        var pasta: ObjCBool = false
        let existe = FileManager.default.fileExists(atPath: downloads.path, isDirectory: &pasta)
        return existe && pasta.boolValue ? downloads : home
    }

    private static func sanitized(_ title: String) -> String {
        String(
            title.map { character -> Character in
                let ascii =
                    character.isASCII
                    && (character.isLetter || character.isNumber
                        || character == "-" || character == "_")
                return ascii ? character : "_"
            })
    }

    private static func stamp(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd'T'HHmmss"
        return formatter.string(from: date)
    }
}
