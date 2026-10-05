import AppKit
import SwiftUI

public enum Palette {
    public static func color(for tool: ToolID, settings: AppSettings) -> Color {
        Color(hex: configuredHex(for: tool, settings: settings))
    }

    /// Tom usado quando um nome de modelo escapa do mapa da tabela.
    public static let fallbackModelHex: UInt32 = 0x2563EB

    /// Posicoes em destaque que nunca recebem rosa/magenta (regra do usuario:
    /// rosa so para itens pouco usados, nunca nos primeiros).
    public static let safeHighlightCount = 5

    /// Faixa de matiz proibida nos graficos. Rosa, magenta e rose (matiz 278
    /// a 358 graus) nunca entram em paleta nenhuma, em posicao nenhuma — a
    /// regra e do usuario e vale para destaque e para serie secundaria. O
    /// vermelho puro (matiz 0) segue permitido.
    private static let pinkHueRange: ClosedRange<Double> = 278...358

    /// Rosa/magenta por matiz, nao por distancia de RGB: pegava apenas os
    /// tons medios e deixava passar rosa claro (FAC8F6) e rose escuro.
    public static func isPinkHex(_ hex: UInt32) -> Bool {
        let color = hexToHSL(hex)
        guard color.saturation > 0.2, color.lightness > 0.12, color.lightness < 0.94 else {
            return false
        }
        return pinkHueRange.contains(color.hue)
    }

    /// Mesmo tom com o matiz girado para fora da faixa rosa, preservando
    /// saturacao e luminosidade. Aplicado ao hex configurado da ferramenta:
    /// uma cor rosa nas preferencias nao derruba a regra do grafico.
    public static func dePinked(_ hex: UInt32) -> UInt32 {
        guard isPinkHex(hex) else { return hex }
        let color = hexToHSL(hex)
        return hslHex(color.hue - 85, color.saturation, color.lightness)
    }

    /// Paleta deterministica por nome de modelo com familias de matiz bem
    /// separadas entre si: pares proximos como dois verdes ou dois roxos
    /// viravam colunas vizinhas quase iguais. Sem slots rosa: o rosa saia em
    /// primeiro lugar sempre que um nome caia no slot (0.77).
    private static let modelHexes: [UInt32] = [
        0x2563EB, 0x0284C7, 0x0F766E, 0x16A34A, 0x65A30D, 0xCA8A04,
        0xEA580C, 0xDC2626, 0xB45309, 0x7C3AED, 0x9333EA, 0x64748B
    ]

    /// Distancia minima em RGB entre vizinhos de exibicao.
    private static let neighborDistance: Double = 72

    /// Cor natural do modelo: slot da tabela de 12 matizes pelo hash do nome.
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

    static func hexDistance(_ first: UInt32, _ second: UInt32) -> Double {
        let deltaRed = Double((first >> 16) & 0xFF) - Double((second >> 16) & 0xFF)
        let deltaGreen = Double((first >> 8) & 0xFF) - Double((second >> 8) & 0xFF)
        let deltaBlue = Double(first & 0xFF) - Double(second & 0xFF)
        return (deltaRed * deltaRed + deltaGreen * deltaGreen + deltaBlue * deltaBlue).squareRoot()
    }

    // Conversoes HSL para derivar variantes do tom natural do modelo.

    struct RGBtoHSLResult {
        var hue: Double
        var saturation: Double
        var lightness: Double
    }

    private struct RGBColor {
        var red: Double
        var green: Double
        var blue: Double
    }

    static func hexToHSL(_ hex: UInt32) -> RGBtoHSLResult {
        let red = Double((hex >> 16) & 0xFF) / 255
        let green = Double((hex >> 8) & 0xFF) / 255
        let blue = Double(hex & 0xFF) / 255
        let maximum = max(red, green, blue)
        let minimum = min(red, green, blue)
        let lightness = (maximum + minimum) / 2
        guard maximum != minimum else {
            return RGBtoHSLResult(hue: 0, saturation: 0, lightness: lightness)
        }
        let delta = maximum - minimum
        let saturation = delta / (1 - abs(2 * lightness - 1))
        let hue: Double
        if maximum == red {
            hue = ((green - blue) / delta).truncatingRemainder(dividingBy: 6)
        } else if maximum == green {
            hue = (blue - red) / delta + 2
        } else {
            hue = (red - green) / delta + 4
        }
        let degrees = hue * 60
        return RGBtoHSLResult(
            hue: degrees < 0 ? degrees + 360 : degrees, saturation: saturation, lightness: lightness)
    }

    static func hslHex(_ hue: Double, _ saturation: Double, _ lightness: Double) -> UInt32 {
        let chroma = (1 - abs(2 * lightness - 1)) * saturation
        let normalized = hue.truncatingRemainder(dividingBy: 360)
        let match = chroma * (1 - abs((normalized / 60).truncatingRemainder(dividingBy: 2) - 1))
        let second = lightness - chroma / 2
        let channels: RGBColor
        switch normalized {
        case ..<60: channels = RGBColor(red: chroma, green: match, blue: 0)
        case ..<120: channels = RGBColor(red: match, green: chroma, blue: 0)
        case ..<180: channels = RGBColor(red: 0, green: chroma, blue: match)
        case ..<240: channels = RGBColor(red: 0, green: match, blue: chroma)
        case ..<300: channels = RGBColor(red: match, green: 0, blue: chroma)
        default: channels = RGBColor(red: chroma, green: 0, blue: match)
        }
        func channel(_ value: Double) -> UInt32 {
            UInt32(min(255, max(0, (value + second) * 255).rounded()))
        }
        return (channel(channels.red) << 16) | (channel(channels.green) << 8) | channel(channels.blue)
    }

    /// Candidatos deterministicos do modelo: o tom natural primeiro e uma
    /// escada de variantes (luz e matiz) do PROPRIO tom. A ordem e fixa, então
    /// a mesma lista sempre resolve para as mesmas cores.
    private static func candidates(for model: String, allowPink: Bool) -> [UInt32] {
        let base = modelHex(for: model)
        let hsl = hexToHSL(base)
        var result = [base]
        // A escada cobre dezenas de modelos sem repetir tom: luz em passos e
        // matiz em rotacoes curtas, mantendo a familia de cor do modelo.
        for lightStep in [0.16, -0.16, 0.30, -0.30, 0.42, -0.42] {
            for hueStep in [0.0, 20.0, -20.0, 40.0, -40.0, 60.0, -60.0] {
                let lightness = min(0.85, max(0.18, hsl.lightness + lightStep))
                let saturation = min(0.9, max(0.35, hsl.saturation + lightStep * 0.25))
                let candidate = hslHex(hsl.hue + hueStep, saturation, lightness)
                // Rotacao curta de um vermelho ou laranja cai direto no
                // magenta: variante rosa nao entra na paleta.
                if !allowPink, isPinkHex(candidate) { continue }
                result.append(candidate)
            }
        }
        return result
    }

    /// Hex por modelo com separacao GLOBAL: cada cor e escolhida entre os
    /// candidatos do proprio nome maximizando a distancia minima a TODAS as
    /// ja atribuidas (nao so aos vizinhos imediatos). Com a escada de
    /// variantes, listas grandes nao colidem por falta de opcoes — o bug das
    /// duas cores iguais lado a lado vinha da tabela de 12 tons com janela
    /// de 3 posicoes.
    public static func distinctHexes(for models: [String]) -> [String: UInt32] {
        var result: [String: UInt32] = [:]
        var used: [UInt32] = []
        // Rosa e permitido para itens pouco usados (fora das primeiras
        // posicoes) e proibido em destaque, como o usuario definiu.
        for (position, model) in models.enumerated() {
            let chosen =
                candidates(for: model, allowPink: position >= safeHighlightCount)
                .drop { used.contains($0) }
                .max { first, second in
                    nearestDistance(first, to: used) < nearestDistance(second, to: used)
                } ?? dePinked(modelHex(for: model))
            let safe = position >= safeHighlightCount ? chosen : dePinked(chosen)
            result[model] = safe
            used.append(safe)
        }
        return result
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

    /// Degrade das barras de FERRAMENTA (mesmo calco do `modelGradient`):
    /// cor pura na ponta do valor e versao a 55% de brilho no zero. Aceita
    /// Color para servir as series que resolvem a cor por modo (sem hex
    /// canonico); se a cor nao converte para sRGB, sai chapada.
    public static func serieGradient(
        cor: Color, from start: UnitPoint = .top, to end: UnitPoint = .bottom
    ) -> LinearGradient {
        guard let rgb = NSColor(cor).usingColorSpace(.sRGB) else {
            return LinearGradient(colors: [cor, cor], startPoint: start, endPoint: end)
        }
        return LinearGradient(colors: [cor, tomDoZero(rgb)], startPoint: start, endPoint: end)
    }

    /// Versao a 55 por cento de brilho: o tom que o degrade usa no zero. Mesma
    /// conta do `modelGradient` (canal * 55 / 100), exposta para teste.
    public static func tomDoZero(_ rgb: NSColor) -> Color {
        Color(
            .sRGB, red: rgb.redComponent * 0.55, green: rgb.greenComponent * 0.55,
            blue: rgb.blueComponent * 0.55)
    }

}
