import SwiftUI

public enum Palette {
    public static func color(for tool: ToolID, settings: AppSettings) -> Color {
        if let hex = settings.activeCollection.hexByTool[tool.rawValue], let value = UInt32(hex, radix: 16) {
            return Color(hex: value)
        }
        return Color(hex: tool.defaultHex)
    }

    /// Tom usado quando um nome de modelo escapa do mapa da tabela.
    public static let fallbackModelHex: UInt32 = 0x2563EB

    /// Paleta deterministica por nome de modelo com familias de matiz bem
    /// separadas entre si: pares proximos como dois verdes ou dois roxos
    /// viravam colunas vizinhas quase iguais.
    private static let modelHexes: [UInt32] = [
        0x2563EB, 0x0284C7, 0x0F766E, 0x16A34A, 0x65A30D, 0xCA8A04,
        0xEA580C, 0xDC2626, 0xDB2777, 0xC026D3, 0x9333EA, 0x64748B
    ]

    /// Distancia minima em RGB entre vizinhos de exibicao.
    private static let neighborDistance: Double = 72

    private static func modelHex(for model: String) -> UInt32 {
        hashedModelHex(model)
    }

    private static func hashedModelHex(_ model: String) -> UInt32 {
        var hash: UInt64 = 5381
        for byte in model.utf8 {
            hash = (hash << 5) &+ hash &+ UInt64(byte)
        }
        return modelHexes[Int(hash % UInt64(modelHexes.count))]
    }

    private static func hexDistance(_ first: UInt32, _ second: UInt32) -> Double {
        let deltaRed = Double((first >> 16) & 0xFF) - Double((second >> 16) & 0xFF)
        let deltaGreen = Double((first >> 8) & 0xFF) - Double((second >> 8) & 0xFF)
        let deltaBlue = Double(first & 0xFF) - Double(second & 0xFF)
        return (deltaRed * deltaRed + deltaGreen * deltaGreen + deltaBlue * deltaBlue).squareRoot()
    }

    /// Hex por modelo com desempate de vizinhanca: percorre os modelos na
    /// ordem de exibicao e, quando o tom natural do modelo fica parecido com
    /// um dos vizinhos recentes, avanca para candidatos derivados do proprio
    /// nome. Colunas adjacentes nunca ficam com cores quase iguais e o mesmo
    /// conjunto na mesma ordem sempre recebe as mesmas cores, mantendo
    /// horizontal e vertical coerentes entre si.
    public static func distinctHexes(for models: [String]) -> [String: UInt32] {
        var result: [String: UInt32] = [:]
        var recent: [UInt32] = []
        for model in models {
            var candidate = modelHex(for: model)
            var salt = 0
            while salt < modelHexes.count,
                  recent.contains(where: { hexDistance($0, candidate) < neighborDistance }) {
                salt += 1
                candidate = hashedModelHex(model + "#\(salt)")
            }
            result[model] = candidate
            recent.append(candidate)
            if recent.count > 3 { recent.removeFirst() }
        }
        return result
    }

    public static func modelColor(for model: String) -> Color {
        Color(hex: modelHex(for: model))
    }

    /// Degradê da barra de modelo: tom base no comeco e versao escurecida no
    /// fim; vertical usa top/bottom, a barra horizontal leading/trailing.
    public static func modelGradient(
        for model: String, from start: UnitPoint = .top, to end: UnitPoint = .bottom
    ) -> LinearGradient {
        modelGradient(hex: modelHex(for: model), from: start, to: end)
    }

    public static func modelGradient(
        hex: UInt32, from start: UnitPoint = .top, to end: UnitPoint = .bottom
    ) -> LinearGradient {
        func channel(_ shift: UInt32) -> Double {
            Double(Int((hex >> shift) & 0xFF) * 55 / 100) / 255
        }
        let darker = Color(.sRGB, red: channel(16), green: channel(8), blue: channel(0))
        return LinearGradient(colors: [Color(hex: hex), darker], startPoint: start, endPoint: end)
    }

    public static func heatmapSteps(for tools: Set<ToolID>, mode: ColorMode, settings: AppSettings, scheme: ColorScheme)
        -> [Color] {
        switch mode {
        case .brand:
            if tools.count == 1, let tool = tools.first {
                return ramp(from: color(for: tool, settings: settings), dark: scheme == .dark)
            }
            return settings.theme.heatmapSteps(for: scheme)
        case .discreteBlue:
            return scheme == .dark
                ? [Color(hex: 0x1E3A8A), Color(hex: 0x60A5FA)]
                : [Color(hex: 0xBFDBFE), Color(hex: 0x1D4ED8)]
        case .discreteGreen:
            return scheme == .dark
                ? [Color(hex: 0x14532D), Color(hex: 0x4ADE80)]
                : [Color(hex: 0xBBF7D0), Color(hex: 0x15803D)]
        case .github:
            return scheme == .dark
                ? [Color(hex: 0x0E4429), Color(hex: 0x006D32), Color(hex: 0x26A641), Color(hex: 0x39D353)]
                : [Color(hex: 0x9BE9A8), Color(hex: 0x40C463), Color(hex: 0x30A14E), Color(hex: 0x216E39)]
        case .fire:
            return scheme == .dark
                ? [Color(hex: 0x7C2D12), Color(hex: 0xC2410C), Color(hex: 0xF97316), Color(hex: 0xFDE68A)]
                : [Color(hex: 0xFED7AA), Color(hex: 0xFB923C), Color(hex: 0xEA580C), Color(hex: 0x9A3412)]
        case .ice:
            return scheme == .dark
                ? [Color(hex: 0x164E63), Color(hex: 0x0891B2), Color(hex: 0x67E8F9), Color(hex: 0xCFFAFE)]
                : [Color(hex: 0xA5F3FC), Color(hex: 0x22D3EE), Color(hex: 0x0891B2), Color(hex: 0x155E75)]
        case .mono:
            return scheme == .dark
                ? [Color(hex: 0x404040), Color(hex: 0xA3A3A3), Color(hex: 0xE5E5E5)]
                : [Color(hex: 0xD4D4D4), Color(hex: 0x737373), Color(hex: 0x171717)]
        }
    }

    /// Hex configurado da ferramenta: colecao ativa do usuario ou padrao.
    private static func configuredHex(for tool: ToolID, settings: AppSettings) -> UInt32 {
        if let hex = settings.activeCollection.hexByTool[tool.rawValue], let value = UInt32(hex, radix: 16) {
            return value
        }
        return tool.defaultHex
    }

    /// Variante de luminosidade do mesmo tom: fator positivo clareia
    /// (mistura com branco), negativo escurece; o matiz e preservado.
    private static func shadedVariant(_ hex: UInt32, factor: Double) -> UInt32 {
        func channel(_ shift: UInt32) -> UInt32 {
            let value = Double((hex >> shift) & 0xFF)
            let adjusted = factor >= 0 ? value + (255 - value) * factor : value * (1 + factor)
            return UInt32(min(255, max(0, adjusted.rounded())))
        }
        return (channel(16) << 16) | (channel(8) << 8) | channel(0)
    }

    /// Cores por ferramenta com desempate de vizinhanca na ordem de
    /// exibicao: em modo marca, ferramentas vizinhas com cores configuradas
    /// quase iguais recebem variantes de luminosidade do proprio tom,
    /// preservando o matiz escolhido pelo usuario. Outros modos seguem a
    /// resolucao de series original.
    public static func distinctSeriesColors(
        for tools: [ToolID], mode: ColorMode, settings: AppSettings, scheme: ColorScheme
    ) -> [Color] {
        guard mode == .brand else {
            return tools.enumerated().map { index, tool in
                seriesColor(for: tool, index: index, mode: mode, settings: settings, scheme: scheme)
            }
        }
        return distinctToolHexes(for: tools, settings: settings).map { Color(hex: $0) }
    }

    /// Hexes por ferramenta com desempate de vizinhanca, na ordem recebida.
    /// Entre variantes de luminosidade do proprio tom, escolhe a mais
    /// distante dos vizinhos recentes; o matiz configurado e preservado.
    public static func distinctToolHexes(for tools: [ToolID], settings: AppSettings) -> [UInt32] {
        let variantFactors: [Double] = [0, 0.3, -0.3, 0.5, -0.5, 0.65, -0.65]
        var hexes: [UInt32] = []
        var recent: [UInt32] = []
        for tool in tools {
            let base = configuredHex(for: tool, settings: settings)
            let candidates = variantFactors.map { shadedVariant(base, factor: $0) }
            let candidate = recent.isEmpty
                ? base
                : candidates.max { first, second in
                    nearestDistance(first, to: recent) < nearestDistance(second, to: recent)
                } ?? base
            hexes.append(candidate)
            recent.append(candidate)
            if recent.count > 3 { recent.removeFirst() }
        }
        return hexes
    }

    private static func nearestDistance(_ hex: UInt32, to recent: [UInt32]) -> Double {
        recent.map { hexDistance($0, hex) }.min() ?? 0
    }

    public static func seriesColor(
        for tool: ToolID,
        index: Int,
        mode: ColorMode,
        settings: AppSettings,
        scheme: ColorScheme
    ) -> Color {
        if mode == .brand {
            return color(for: tool, settings: settings)
        }
        let steps = heatmapSteps(for: [tool], mode: mode, settings: settings, scheme: scheme)
        return steps[min(index, steps.count - 1)]
    }

    public static func empty(scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: 0x292524) : Color(hex: 0xE5E7EB)
    }

    public static func fill(tokens: Int, maxTokens: Int, steps: [Color], empty: Color) -> Color {
        guard tokens > 0, maxTokens > 0, !steps.isEmpty else { return empty }
        let scaled = pow(Double(tokens) / Double(maxTokens), 0.7)
        let index = min(steps.count - 1, max(0, Int(ceil(scaled * Double(steps.count)) - 1)))
        return steps[index]
    }

    private static func ramp(from color: Color, dark: Bool) -> [Color] {
        dark
            ? [color.opacity(0.35), color.opacity(0.55), color.opacity(0.8), color]
            : [color.opacity(0.25), color.opacity(0.45), color.opacity(0.7), color]
    }
}

public extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        let red = Double((hex >> 16) & 0xFF) / 255
        let green = Double((hex >> 8) & 0xFF) / 255
        let blue = Double(hex & 0xFF) / 255
        self.init(.sRGB, red: red, green: green, blue: blue, opacity: opacity)
    }
}
