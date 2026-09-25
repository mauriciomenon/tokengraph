import SwiftUI

public enum Palette {
    public static func color(for tool: ToolID, settings: AppSettings) -> Color {
        if let hex = settings.activeCollection.hexByTool[tool.rawValue], let value = UInt32(hex, radix: 16) {
            return Color(hex: value)
        }
        return Color(hex: tool.defaultHex)
    }

    /// Paleta deterministica por nome de modelo: o mesmo modelo recebe a
    /// mesma cor em qualquer painel e sessao, independentemente da ordem em
    /// que aparece, para vertical e horizontal baterem.
    private static let modelHexes: [UInt32] = [
        0x2563EB, 0xF97316, 0x16A34A, 0xDC2626, 0x9333EA, 0x0891B2,
        0xCA8A04, 0xDB2777, 0x4F46E5, 0x059669, 0xB45309, 0x7C3AED
    ]

    private static func modelHex(for model: String) -> UInt32 {
        var hash: UInt64 = 5381
        for byte in model.utf8 {
            hash = (hash << 5) &+ hash &+ UInt64(byte)
        }
        return modelHexes[Int(hash % UInt64(modelHexes.count))]
    }

    public static func modelColor(for model: String) -> Color {
        Color(hex: modelHex(for: model))
    }

    /// Degradê da barra de modelo: tom base no comeco e versao escurecida no
    /// fim; vertical usa top/bottom, a barra horizontal leading/trailing.
    public static func modelGradient(
        for model: String, from start: UnitPoint = .top, to end: UnitPoint = .bottom
    ) -> LinearGradient {
        let hex = modelHex(for: model)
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
