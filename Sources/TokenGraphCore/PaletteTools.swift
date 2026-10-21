import AppKit
import SwiftUI

extension Palette {
    /// Hex configurado da ferramenta: colecao ativa do usuario ou padrao.
    /// Rosa e trocado pelo mesmo tom fora da faixa proibida.
    static func configuredHex(for tool: ToolID, settings: AppSettings) -> UInt32 {
        if let hex = settings.activeCollection.hexByTool[tool.rawValue], let value = UInt32(hex, radix: 16) {
            return dePinked(value)
        }
        return dePinked(tool.defaultHex)
    }

    /// Variante de luminosidade do mesmo tom: fator positivo clareia
    /// (mistura com branco), negativo escurece; o matiz e preservado.
    static func shadedVariant(_ hex: UInt32, factor: Double) -> UInt32 {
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
    /// Cor de cada ferramenta de um conjunto (painel, sidebar, hover). Unica
    /// regra de cor por ferramenta: a ordem alfabetica por titulo e aplicada
    /// aqui dentro, porque nos modos de rampa a cor e o degrau da posicao; um
    /// chamador que ordenasse diferente pintaria o hover diferente da linha.
    public static func toolColors(
        for tools: some Collection<ToolID>, mode: ColorMode, settings: AppSettings, scheme: ColorScheme
    ) -> [ToolID: Color] {
        let ordered = tools.sorted { $0.title < $1.title }
        return Dictionary(
            uniqueKeysWithValues: zip(
                ordered, distinctSeriesColors(for: ordered, mode: mode, settings: settings, scheme: scheme)))
    }

    public static func distinctSeriesColors(
        for tools: [ToolID], mode: ColorMode, settings: AppSettings, scheme: ColorScheme
    ) -> [Color] {
        guard mode == .brand else {
            return tools.enumerated().map { index, tool in
                seriesColor(for: tool, index: index, mode: mode, settings: settings, scheme: scheme)
            }
        }
        return drawnToolHexes(for: tools, settings: settings, scheme: scheme).map { Color(hex: $0) }
    }

    /// Hex desenhado de cada ferramenta: o configurado; nos temas escuros, o tom que nao chega a 3:1
    /// (contraste WCAG de elemento grafico) contra o fundo e clareado so no desenho. A cor salva nao muda.
    public static func drawnToolHexes(for tools: [ToolID], settings: AppSettings, scheme: ColorScheme) -> [UInt32] {
        guard scheme == .dark else { return distinctToolHexes(for: tools, settings: settings) }
        let atribuido = darkToolHexes(settings: settings)
        return tools.map { atribuido[$0] ?? legibleOnDark(configuredHex(for: $0, settings: settings)) }
    }

    /// Cores do escuro: as do claro (mesmo matiz, identidade da ferramenta) clareadas ate 3:1. Se duas
    /// ficam perto (Codex, Devin e DSH sao azuis), a segunda so clareia mais; o matiz nunca muda. Rodar o
    /// desempate de matiz sobre as clareadas deixava o Claude Code amarelo e o Zcode marrom.
    static func darkToolHexes(settings: AppSettings) -> [ToolID: UInt32] {
        let claras = canonicalToolHexes(settings: settings)
        func clara(_ tool: ToolID) -> UInt32 { claras[tool] ?? configuredHex(for: tool, settings: settings) }
        // Quem ja passa de 3:1 fica com a cor exata do claro (Claude Code segue coral) e entra primeiro;
        // so as clareadas se afastam das demais.
        let ordem = ToolID.allCases.sorted {
            let (passaA, passaB) = (contrastOnDark(clara($0)) >= 3, contrastOnDark(clara($1)) >= 3)
            return passaA != passaB ? passaA : $0.rawValue < $1.rawValue
        }
        var usadas: [UInt32] = []
        var atribuido: [ToolID: UInt32] = [:]
        for tool in ordem {
            let base = legibleOnDark(clara(tool))
            var cor = base
            if base != clara(tool), nearestDistance(base, to: usadas) < limiarColisaoHex {
                cor = [0.15, 0.3, 0.45, 0.6].map { shadedVariant(base, factor: $0) }
                    .max { nearestDistance($0, to: usadas) < nearestDistance($1, to: usadas) } ?? base
                if nearestDistance(cor, to: usadas) <= nearestDistance(base, to: usadas) { cor = base }
            }
            atribuido[tool] = cor
            usadas.append(cor)
        }
        return atribuido
    }

    /// Contraste WCAG contra o fundo escuro de referencia.
    static func contrastOnDark(_ hex: UInt32) -> Double {
        (hexLuminance(hex) + 0.05) / (hexLuminance(darkReferenceBackground) + 0.05)
    }

    /// Fundo de referencia dos temas escuros: o mais claro deles (Everforest). 3:1 contra ele vale
    /// para todos. ponytail: referencia unica; passar o fundo do tema se algum tema escuro clarear.
    static let darkReferenceBackground: UInt32 = 0x2D353B

    /// Mesmo matiz, misturado com branco em passos de 5% ate o contraste chegar a 3:1.
    static func legibleOnDark(_ hex: UInt32) -> UInt32 {
        let fundo = hexLuminance(darkReferenceBackground)
        var fator = 0.0
        var cor = hex
        while (hexLuminance(cor) + 0.05) / (fundo + 0.05) < 3, fator < 1 {
            fator += 0.05
            cor = shadedVariant(hex, factor: fator)
        }
        return cor
    }

    /// Luminosidade relativa (WCAG) direto do hex sRGB, sem passar por NSColor (roda no hover).
    static func hexLuminance(_ hex: UInt32) -> Double {
        func channel(_ shift: UInt32) -> Double {
            let value = Double((hex >> shift) & 0xFF) / 255
            return value <= 0.03928 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channel(16) + 0.7152 * channel(8) + 0.0722 * channel(0)
    }

    /// Hexes por ferramenta com desempate deterministico GLOBAL: a atribuicao
    /// roda sobre a ordem CANONICA de todas as ferramentas (alfabetica por
    /// identificador), nunca sobre o conjunto visivel do painel. Assim o mesmo
    /// tool tem a mesma cor em qualquer superficie (grafico com 3 ou 30 itens,
    /// sidebar, swatch, menu), atendendo ao pedido de cores condizentes.
    ///
    /// Regra da variante: o hex configurado VENCE; a variante (luminosidade e,
    /// como ultimo recurso, matiz) so entra quando o tom colide com uma cor ja
    /// atribuida (distancia RGB abaixo do limiar). Era o problema das listas
    /// grandes: maximizar distancia sempre empurrava variante em ferramentas
    /// tardias cujo tom base ja era distinguivel.
    public static func distinctToolHexes(for tools: [ToolID], settings: AppSettings) -> [UInt32] {
        let atribuido = canonicalToolHexes(settings: settings)
        return tools.map { atribuido[$0] ?? configuredHex(for: $0, settings: settings) }
    }

    /// Limiar de colisao na distancia RGB: abaixo disso o tom configurado
    /// enfrenta outro ja atribuido e a variante entra.
    static let limiarColisaoHex: Double = 50

    private static func canonicalToolHexes(settings: AppSettings) -> [ToolID: UInt32] {
        let variantFactors: [Double] = [0, 0.3, -0.3, 0.5, -0.5, 0.65, -0.65]
        let hueSteps: [Double] = [0, 22, -22, 44, -44, 66, -66]
        var atribuido: [ToolID: UInt32] = [:]
        var used: [UInt32] = []
        for tool in ToolID.allCases.sorted(by: { $0.rawValue < $1.rawValue }) {
            // Rosa banido GLOBAL: com cor fixa por ferramenta, a mesma
            // ferramenta pode ser destaque num periodo e pouco usada noutro, e
            // o rosa nao pode depender da posicao de exibicao.
            let base = configuredHex(for: tool, settings: settings)
            var candidate = base
            if !used.isEmpty, nearestDistance(base, to: used) < limiarColisaoHex {
                var candidates: [UInt32] = []
                for hueStep in hueSteps {
                    let hueBase = hueStep == 0 ? base : rotatedHue(base, degrees: hueStep)
                    for factor in variantFactors {
                        let variant = shadedVariant(hueBase, factor: factor)
                        // Indigo rodado 66 graus cai exatamente no magenta: era
                        // dai que saia o "codex rosa" nas barras por ferramenta.
                        if isPinkHex(variant) { continue }
                        candidates.append(variant)
                    }
                }
                candidate =
                    candidates
                    .drop { used.contains($0) }
                    .max { first, second in
                        nearestDistance(first, to: used) < nearestDistance(second, to: used)
                    } ?? base
            }
            let safe = dePinked(candidate)
            atribuido[tool] = safe
            used.append(safe)
        }
        return atribuido
    }

    /// Rotaciona o matiz mantendo saturacao e luminancia (ultimo recurso de
    /// separacao; o hex configurado segue intacto enquanto ha espaco).
    private static func rotatedHue(_ hex: UInt32, degrees: Double) -> UInt32 {
        let color = hexToHSL(hex)
        return hslHex(color.hue + degrees, color.saturation, color.lightness)
    }

    static func nearestDistance(_ hex: UInt32, to recent: [UInt32]) -> Double {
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
        let steps = heatmapSteps(mode: mode, settings: settings, scheme: scheme)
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

}

public extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        let red = Double((hex >> 16) & 0xFF) / 255
        let green = Double((hex >> 8) & 0xFF) / 255
        let blue = Double(hex & 0xFF) / 255
        self.init(.sRGB, red: red, green: green, blue: blue, opacity: opacity)
    }
}
