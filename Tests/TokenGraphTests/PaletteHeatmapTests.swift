import AppKit
import SwiftUI
import Testing
@testable import TokenGraphCore

extension PaletteModelTests {
    /// O modo de cor PADRAO e `brand`: nele a rampa do heatmap vinha CRUA do
    /// tema e, em 10 temas escuros, o primeiro degrau era exatamente a cor do
    /// cartao — dia com pouco uso ficava igual a dia sem uso (a grade parecia
    /// sem quadrados). Este teste cobre o caminho que o teste anterior nao
    /// cobria.
    @Test func degrausDoModoBrandTambemSeAfastamDoPainel() {
        for tema in AppTheme.allCases {
            for esquema in (tema.colorScheme.map { [$0] } ?? [.dark, .light]) {
                var settings = AppSettings()
                settings.theme = tema
                let painel = Palette.luminance(Palette.resolvedTheme(tema, scheme: esquema).card)
                var falhas: [String] = []
                // Uma ferramenta (rampa da cor da ferramenta) e duas (rampa do
                // tema): os dois ramos do modo brand.
                for ferramentas in [Set([ToolID.claude]), Set([ToolID.claude, ToolID.codex])] {
                    let degraus = Palette.heatmapDisplaySteps(
                        for: ferramentas, mode: .brand, settings: settings, scheme: esquema)
                    for (indice, degrau) in degraus.enumerated() {
                        let delta = abs(Palette.luminance(degrau) - painel)
                        if delta < 0.075 {
                            falhas.append("\(ferramentas.count) ferramenta(s) degrau \(indice) delta \(delta)")
                        }
                    }
                }
                if !falhas.isEmpty {
                    Issue.record("\(tema) \(esquema): \(falhas.joined(separator: ", "))")
                }
            }
        }
    }

    /// A rampa do heatmap no modo padrao (`brand`) e a do TEMA, independente de
    /// quantas (ou quais) ferramentas o painel tem. Com uma ferramenta a rampa
    /// vinha da cor dela e o tema ficava de fora: o painel de uma ferramenta saia
    /// verde-agua no gruvbox, no dracula e no catppuccin.
    /// O degrade das barras de ferramenta usa o MESMO calco do degrade dos
    /// modelos: cor pura na ponta e versao a 55% de brilho no zero, com a
    /// direcao pedida. Era o que faltava nos empilhamentos e nas barras
    /// horizontais/verticais de ferramenta, que ficavam chapadas.
    @Test @MainActor func degradeDaSerieEspelhaODegradeDoModelo() throws {
        let hex: UInt32 = 0xAC8735
        let esperado = Palette.modelGradient(hex: hex, from: .leading, to: .trailing)
        let obtido = Palette.serieGradient(cor: Color(hex: hex), from: .leading, to: .trailing)

        func imagem(_ gradiente: LinearGradient) throws -> NSBitmapImageRep {
            let renderer = ImageRenderer(content: Rectangle().fill(gradiente).frame(width: 64, height: 4))
            renderer.scale = 1
            return NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
        }
        let imagemEsperada = try imagem(esperado)
        let imagemObtida = try imagem(obtido)
        for positionX in [1, 32, 62] {
            let corEsperada = try #require(imagemEsperada.colorAt(x: positionX, y: 2)?.usingColorSpace(.sRGB))
            let corObtida = try #require(imagemObtida.colorAt(x: positionX, y: 2)?.usingColorSpace(.sRGB))
            #expect(abs(corEsperada.redComponent - corObtida.redComponent) < 0.005)
            #expect(abs(corEsperada.greenComponent - corObtida.greenComponent) < 0.005)
            #expect(abs(corEsperada.blueComponent - corObtida.blueComponent) < 0.005)
        }

        // O tom do zero do degrade de ferramenta e o MESMO do degrade de modelo.
        let canais = try #require(NSColor(Palette.tomDoZero(NSColor(Color(hex: hex)))).usingColorSpace(.sRGB))
        let base = try #require(NSColor(Color(hex: hex)).usingColorSpace(.sRGB))
        #expect(abs(canais.redComponent - base.redComponent * 0.55) < 0.005)
        #expect(abs(canais.greenComponent - base.greenComponent * 0.55) < 0.005)
        #expect(abs(canais.blueComponent - base.blueComponent * 0.55) < 0.005)
        #expect(
            canais.redComponent + canais.greenComponent + canais.blueComponent
                < (base.redComponent + base.greenComponent + base.blueComponent) * 0.62)
    }

    /// Cor que nao converge para sRGB sai chapada, sem crash.
    @Test func degradeDaSerieToleraCorNaoResolvida() {
        let gradiente = Palette.serieGradient(cor: Color(nsColor: .controlAccentColor))
        // Sem introspeccao de LinearGradient no SDK: o contrato e nao crashar e
        // devolver o degrade (ou cor chapada quando nao converte).
        _ = gradiente
    }

    @Test func rampaDoBrandSegueOTemaComQualquerNumeroDeFerramentas() {
        let conjuntos: [Set<ToolID>] = [
            [], [.mimo], [.claude], [.cursor],
            [.claude, .codex], [.mimo, .piCLI, .zcode]
        ]
        for tema in AppTheme.allCases {
            for esquema in (tema.colorScheme.map { [$0] } ?? [.dark, .light]) {
                var settings = AppSettings()
                settings.theme = tema
                let esperada = tema.heatmapSteps(for: esquema)
                for tools in conjuntos {
                    let rampa = Palette.heatmapSteps(
                        for: tools, mode: .brand, settings: settings, scheme: esquema)
                    #expect(
                        rampa == esperada,
                        "tema \(tema) com \(tools.count) ferramenta(s) nao usou a rampa do tema")
                }
                // E a rampa tem degraus de verdade (nao e uma cor chapada).
                let distintos = Set(esperada.map { String(describing: $0) })
                #expect(distintos.count == esperada.count, "rampa do tema \(tema) com cores repetidas")
            }
        }
    }

    @Test func todoTemaTemContrasteEntreFundoEDegrausDoHeatmap() {
        // O contraste e resolvido em Palette.heatmapPalette a partir do fundo do
        // PAINEL (`theme.card`), que e onde a grade e desenhada; o teste percorre
        // todos os temas e esquemas e falha se algum degrau (ou o tom vazio)
        // ficar perto da cor do painel — era o fio invisivel que sumia com a
        // grade nos temas em que o cartao difere do fundo da janela.
        // Cada tema e conferido no esquema em que ele realmente roda (temas sem
        // esquema fixo valem nos dois).
        for tema in AppTheme.allCases {
            for esquema in (tema.colorScheme.map { [$0] } ?? [.dark, .light]) {
                let palette = Palette.heatmapPalette(theme: tema, scheme: esquema)
                // O tema do sistema usa cores dinamicas: o calculo vale sobre o
                // tema concreto do esquema (Palette.resolvedTheme).
                let painel = Palette.luminance(Palette.resolvedTheme(tema, scheme: esquema).card)
                var falhas: [String] = []
                for (indice, degrau) in palette.steps.enumerated() {
                    let delta = abs(Palette.luminance(degrau) - painel)
                    if delta < 0.075 { falhas.append("degrau \(indice) delta \(delta)") }
                }
                let vazio = abs(Palette.luminance(palette.empty) - painel)
                if vazio < 0.075 { falhas.append("vazio delta \(vazio)") }
                if !falhas.isEmpty {
                    Issue.record("\(tema) \(esquema): \(falhas.joined(separator: ", "))")
                }
            }
        }
    }
}
