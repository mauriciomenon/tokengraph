import SwiftUI

public enum Palette {
    public static let discreteLow = Color(hex: 0x93C5FD)
    public static let discreteHigh = Color(hex: 0x1D4ED8)
    public static let emptyLight = Color(hex: 0xE5E7EB)
    public static let emptyDark = Color(hex: 0x292524)

    public static func brand(for tool: ToolID) -> Color {
        switch tool {
        case .claude: Color(hex: 0xD97757)
        case .codex: Color(hex: 0x4F46E5)
        case .cursor: Color(hex: 0xF97316)
        case .opencode: Color(hex: 0x525252)
        case .pi: Color(hex: 0x10B981)
        case .gemini: Color(hex: 0x4285F4)
        }
    }

    public static func heatmapSteps(for tools: Set<ToolID>, mode: ColorMode, scheme: ColorScheme) -> [Color] {
        if mode == .discrete {
            return scheme == .dark
                ? [Color(hex: 0x1E3A8A), Color(hex: 0x60A5FA)]
                : [Color(hex: 0xBFDBFE), Color(hex: 0x1D4ED8)]
        }
        if tools.count == 1, let tool = tools.first {
            return brandRamp(for: tool, scheme: scheme)
        }
        return scheme == .dark
            ? [Color(hex: 0x14532D), Color(hex: 0x16A34A), Color(hex: 0x4ADE80), Color(hex: 0xBBF7D0)]
            : [Color(hex: 0xBBF7D0), Color(hex: 0x4ADE80), Color(hex: 0x16A34A), Color(hex: 0x14532D)]
    }

    public static func seriesColor(for tool: ToolID, index: Int, mode: ColorMode) -> Color {
        if mode == .brand {
            return brand(for: tool)
        }
        return index.isMultiple(of: 2) ? discreteHigh : discreteLow
    }

    public static func fill(tokens: Int, maxTokens: Int, steps: [Color], empty: Color) -> Color {
        guard tokens > 0, maxTokens > 0, !steps.isEmpty else {
            return empty
        }
        let scaled = pow(Double(tokens) / Double(maxTokens), 0.7)
        let index = min(steps.count - 1, max(0, Int(ceil(scaled * Double(steps.count)) - 1)))
        return steps[index]
    }

    private static func brandRamp(for tool: ToolID, scheme: ColorScheme) -> [Color] {
        switch tool {
        case .claude:
            scheme == .dark
                ? [Color(hex: 0x9A3412), Color(hex: 0xC2410C), Color(hex: 0xF97316), Color(hex: 0xFDBA74)]
                : [Color(hex: 0xFED7AA), Color(hex: 0xFDBA74), Color(hex: 0xF97316), Color(hex: 0xC2410C)]
        case .codex:
            scheme == .dark
                ? [Color(hex: 0x312E81), Color(hex: 0x4338CA), Color(hex: 0x818CF8), Color(hex: 0xC7D2FE)]
                : [Color(hex: 0xA5B4FC), Color(hex: 0x818CF8), Color(hex: 0x4F46E5), Color(hex: 0x312E81)]
        case .cursor:
            scheme == .dark
                ? [Color(hex: 0x9A3412), Color(hex: 0xC2410C), Color(hex: 0xF97316), Color(hex: 0xFDBA74)]
                : [Color(hex: 0xFED7AA), Color(hex: 0xFDBA74), Color(hex: 0xF97316), Color(hex: 0x9A3412)]
        case .opencode:
            scheme == .dark
                ? [Color(hex: 0x525252), Color(hex: 0x737373), Color(hex: 0xA3A3A3), Color(hex: 0xFAFAFA)]
                : [Color(hex: 0xD4D4D4), Color(hex: 0xA3A3A3), Color(hex: 0x525252), Color(hex: 0x171717)]
        case .pi:
            scheme == .dark
                ? [Color(hex: 0x065F46), Color(hex: 0x059669), Color(hex: 0x34D399), Color(hex: 0xA7F3D0)]
                : [Color(hex: 0xA7F3D0), Color(hex: 0x6EE7B7), Color(hex: 0x10B981), Color(hex: 0x047857)]
        case .gemini:
            scheme == .dark
                ? [Color(hex: 0x1A73E8), Color(hex: 0x4285F4), Color(hex: 0x8AB4F8), Color(hex: 0xD2E3FC)]
                : [Color(hex: 0xD2E3FC), Color(hex: 0x8AB4F8), Color(hex: 0x4285F4), Color(hex: 0x174EA6)]
        }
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
