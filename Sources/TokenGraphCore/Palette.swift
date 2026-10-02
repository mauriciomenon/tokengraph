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

    private static func hexDistance(_ first: UInt32, _ second: UInt32) -> Double {
        let deltaRed = Double((first >> 16) & 0xFF) - Double((second >> 16) & 0xFF)
        let deltaGreen = Double((first >> 8) & 0xFF) - Double((second >> 8) & 0xFF)
        let deltaBlue = Double(first & 0xFF) - Double(second & 0xFF)
        return (deltaRed * deltaRed + deltaGreen * deltaGreen + deltaBlue * deltaBlue).squareRoot()
    }

    // Conversoes HSL para derivar variantes do tom natural do modelo.

    private struct RGBtoHSLResult {
        var hue: Double
        var saturation: Double
        var lightness: Double
    }

    private struct RGBColor {
        var red: Double
        var green: Double
        var blue: Double
    }

    private static func hexToHSL(_ hex: UInt32) -> RGBtoHSLResult {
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

    private static func hslHex(_ hue: Double, _ saturation: Double, _ lightness: Double) -> UInt32 {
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
            let chosen = candidates(for: model, allowPink: position >= safeHighlightCount)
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

    public static func heatmapSteps(for tools: Set<ToolID>, mode: ColorMode, settings: AppSettings, scheme: ColorScheme)
        -> [Color] {
        switch mode {
        case .brand:
            // Rampa do TEMA, sempre. Antes, com UMA ferramenta, a rampa vinha da
            // cor daquela ferramenta em opacidades: o painel de uma ferramenta
            // ignorava o tema inteiro e, se a cor fosse o verde-agua do mimo, a
            // grade ficava verde em gruvbox, dracula e catppuccin — justamente os
            // temas de paleta bem definida.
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

    /// Degraus do heatmap COMO SAO DESENHADOS: toda rampa passa pelo mesmo
    /// afastamento do fundo do painel que `heatmapPalette` aplica. No modo
    /// `brand` com mais de uma ferramenta a rampa vinha CRUA do tema e, em 10
    /// temas escuros, o primeiro degrau era exatamente a cor do cartao: dia com
    /// pouco uso ficava identico a dia sem uso e a escala perdia o primeiro nivel.
    public static func heatmapDisplaySteps(
        for tools: Set<ToolID>, mode: ColorMode, settings: AppSettings, scheme: ColorScheme,
        surface: Color? = nil
    ) -> [Color] {
        let alvo = surface ?? resolvedTheme(settings.theme, scheme: scheme).card
        return heatmapSteps(for: tools, mode: mode, settings: settings, scheme: scheme).map {
            lifted($0, from: alvo, minimum: 0.09)
        }
    }

    /// Hex configurado da ferramenta: colecao ativa do usuario ou padrao.
    /// Rosa e trocado pelo mesmo tom fora da faixa proibida.
    private static func configuredHex(for tool: ToolID, settings: AppSettings) -> UInt32 {
        if let hex = settings.activeCollection.hexByTool[tool.rawValue], let value = UInt32(hex, radix: 16) {
            return dePinked(value)
        }
        return dePinked(tool.defaultHex)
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
                candidate = candidates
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

}

public extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        let red = Double((hex >> 16) & 0xFF) / 255
        let green = Double((hex >> 8) & 0xFF) / 255
        let blue = Double(hex & 0xFF) / 255
        self.init(.sRGB, red: red, green: green, blue: blue, opacity: opacity)
    }
}

extension Palette {
    /// Tom do quadrado sem uso e degraus da escala com contraste garantido
    /// contra o FUNDO DO PROPRIO TEMA (clareia em tema escuro, escurece em tema
    /// claro). Cada tema e conferido por teste: nenhum tom pode ficar na cor do
    /// fundo, porque o dia com pouco uso virava buraco na grade (Everforest).
    public static func heatmapPalette(
        theme: AppTheme, scheme: ColorScheme, surface: Color? = nil
    ) -> (empty: Color, steps: [Color]) {
        // Contraste ancorado no fundo do PAINEL (`theme.card`), que e onde a
        // grade realmente e desenhada: ancorar em `theme.background` garantia o
        // afastamento do FUNDO DA JANELA e, nos temas em que o cartao difere
        // dele, o fio do quadrado ficava na cor do proprio painel e a grade
        // sumia. Em tema escuro a escala clareia, em claro escurece, ate a
        // diferenca minima de luminosidade; o matiz de cada tema e preservado.
        // `.system` usa cores DINAMICAS do macOS: fora da aparencia em uso elas
        // nao convertem para sRGB e a garantia de contraste escapava (era o caso
        // do tema do sistema, onde a grade ficava invisivel). Resolve para o
        // tema concreto do esquema antes de calcular.
        let efetivo = resolvedTheme(theme, scheme: scheme)
        // `surface` e a superficie REALMENTE pintada: na tela e o cartao do
        // painel, no PNG e o fundo do tema (o export nao desenha cartao).
        // Derivar da superficie errada zera a garantia de contraste.
        let alvo = surface ?? efetivo.card
        let base = lifted(empty(scheme: scheme), from: alvo, minimum: 0.09)
        let degraus = efetivo.heatmapSteps(for: scheme).map {
            lifted($0, from: alvo, minimum: 0.09)
        }
        return (base, degraus)
    }

    /// Tema concreto para o calculo de cor: `.system` vale como o tema claro ou
    /// escuro equivalente, porque as cores dinamicas nao resolvem fora da
    /// aparencia em uso.
    static func resolvedTheme(_ theme: AppTheme, scheme: ColorScheme) -> AppTheme {
        theme == .system ? (scheme == .dark ? .dark : .light) : theme
    }

    /// Afasta a cor do fundo do tema ate a diferenca minima de luminosidade,
    /// preservando o matiz (clareia sobre fundo escuro, escurece sobre claro).
    static func lifted(_ color: Color, from background: Color, minimum: Double) -> Color {
        guard let rgb = NSColor(color).usingColorSpace(.sRGB),
              let fundo = NSColor(background).usingColorSpace(.sRGB)
        else { return color }
        var red = rgb.redComponent
        var green = rgb.greenComponent
        var blue = rgb.blueComponent
        let alvo = luminance(fundo)
        let cresce = alvo < 0.5
        var passos = 0
        func atual() -> Double {
            let atual = NSColor(srgbRed: red, green: green, blue: blue, alpha: 1)
            return luminance(atual)
        }
        while passos < 40 {
            let delta = atual() - alvo
            if cresce ? delta >= minimum : delta <= -minimum { break }
            let fator = 0.12
            if cresce {
                red += (1 - red) * fator
                green += (1 - green) * fator
                blue += (1 - blue) * fator
            } else {
                red *= (1 - fator)
                green *= (1 - fator)
                blue *= (1 - fator)
            }
            passos += 1
        }
        return Color(.sRGB, red: red, green: green, blue: blue, opacity: 1)
    }

    /// Luminosidade relativa (WCAG) de uma cor.
    public static func luminance(_ color: Color) -> Double {
        guard let rgb = NSColor(color).usingColorSpace(.sRGB) else { return 0 }
        return luminance(rgb)
    }

    private static func luminance(_ rgb: NSColor) -> Double {
        func channel(_ value: Double) -> Double {
            value <= 0.03928 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channel(rgb.redComponent) + 0.7152 * channel(rgb.greenComponent)
            + 0.0722 * channel(rgb.blueComponent)
    }
}
