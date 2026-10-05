import AppKit
import SwiftUI

extension Palette {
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
