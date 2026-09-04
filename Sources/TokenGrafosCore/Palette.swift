import SwiftUI

public enum Palette {
    public static func color(for tool: ToolID, settings: AppSettings) -> Color {
        if let hex = settings.activeCollection.hexByTool[tool.rawValue], let value = UInt32(hex, radix: 16) {
            return Color(hex: value)
        }
        return Color(hex: tool.defaultHex)
    }

    public static func heatmapSteps(for tools: Set<ToolID>, mode: ColorMode, settings: AppSettings, scheme: ColorScheme) -> [Color] {
        switch mode {
        case .brand:
            if tools.count == 1, let tool = tools.first {
                return ramp(from: color(for: tool, settings: settings), dark: scheme == .dark)
            }
            return scheme == .dark
                ? [Color(hex: 0x14532D), Color(hex: 0x16A34A), Color(hex: 0x4ADE80), Color(hex: 0xBBF7D0)]
                : [Color(hex: 0xBBF7D0), Color(hex: 0x4ADE80), Color(hex: 0x16A34A), Color(hex: 0x14532D)]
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

    public static func seriesColor(for tool: ToolID, index: Int, mode: ColorMode, settings: AppSettings) -> Color {
        if mode == .brand {
            return color(for: tool, settings: settings)
        }
        let steps = heatmapSteps(for: [tool], mode: mode, settings: settings, scheme: .dark)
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
