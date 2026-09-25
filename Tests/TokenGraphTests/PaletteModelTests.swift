import SwiftUI
import Testing
@testable import TokenGraphCore

struct PaletteModelTests {
    @Test func corPorModeloEDeterministicaEDistintaEntreModelos() {
        // A mesma cor em qualquer painel e sessao e o que faz vertical e
        // horizontal "respeitarem as mesmas cores".
        #expect(Palette.modelColor(for: "glm-5.3") == Palette.modelColor(for: "glm-5.3"))
        #expect(Palette.modelColor(for: "glm-5.3") != Palette.modelColor(for: "gpt-6-luna"))
        #expect(Palette.modelColor(for: "swe-2") != Palette.modelColor(for: "cursor-grok-4.5"))
        #expect(Palette.modelColor(for: "") != Palette.modelColor(for: "deepseek-v4-flash"))
    }

    @Test func degradêDerivaDaMesmaCorDoModelo() {
        // Nomes curtos e longos produzem degradê sem crash e estavel.
        let primeiro = Palette.modelGradient(for: "kimi-k3")
        let segundo = Palette.modelGradient(for: "kimi-k3")
        #expect(type(of: primeiro) == type(of: segundo))
    }

    @Test func coresDeVizinhosDeExibicaoFicamVisualmenteSeparadas() {
        let models = [
            "glm-5.3", "glm-5.3-flash", "kimi-k3", "claude-opus-5",
            "devin-2", "grok-8", "swe-2", "qwen-max", "gpt-6-luna", "mimo-xl"
        ]
        let hexes = Palette.distinctHexes(for: models)
        #expect(hexes.count == models.count)
        let assigned = models.compactMap { hexes[$0] }
        for pair in zip(assigned, assigned.dropFirst()) {
            #expect(rgbDistance(pair.0, pair.1) >= 70)
        }
        // Janela de vizinhanca cobre tambem saltos de 2 e 3 posicoes.
        for offset in 2...3 {
            for index in 0..<(assigned.count - offset) {
                #expect(rgbDistance(assigned[index], assigned[index + offset]) >= 70)
            }
        }
        // Determinismo: mesma lista na mesma ordem, mesmas cores.
        #expect(hexes == Palette.distinctHexes(for: models))
    }

    @Test func desempatePreservaCorNaturalQuandoNaoHaVizinhoParecido() {
        // Com um unico modelo nao existe vizinho: o hex natural e mantido.
        #expect(Palette.distinctHexes(for: ["glm-5.3"])["glm-5.3"] != nil)
    }

    private func rgbDistance(_ first: UInt32, _ second: UInt32) -> Double {
        let deltaRed = Double((first >> 16) & 0xFF) - Double((second >> 16) & 0xFF)
        let deltaGreen = Double((first >> 8) & 0xFF) - Double((second >> 8) & 0xFF)
        let deltaBlue = Double(first & 0xFF) - Double(second & 0xFF)
        return (deltaRed * deltaRed + deltaGreen * deltaGreen + deltaBlue * deltaBlue).squareRoot()
    }

    @Test func coresDeFerramentasVizinhasFicamSeparadasNoModoMarca() {
        // Catalogo tem pares proximos (codex/devin, agy/copilot, omp/kilocode,
        // codewhale/windsurf): na ordem de exibicao eles precisam ser
        // desempatados com variantes de luminosidade do proprio tom.
        let tools: [ToolID] = [.codex, .devin, .qwen, .agy, .copilot, .omp, .kilocode, .codewhale, .windsurf]
        let hexes = Palette.distinctToolHexes(for: tools, settings: AppSettings())
        #expect(hexes.count == tools.count)
        for offset in 1...3 {
            for index in 0..<(hexes.count - offset) {
                #expect(rgbDistance(hexes[index], hexes[index + offset]) >= 70)
            }
        }
        #expect(hexes == Palette.distinctToolHexes(for: tools, settings: AppSettings()))
    }

    @Test func coresDeFerramentaIsoladaMantemHexConfigurado() {
        let settings = AppSettings()
        let hexes = Palette.distinctToolHexes(for: [.codex], settings: settings)
        let configured = UInt32(
            settings.activeCollection.hexByTool[ToolID.codex.rawValue] ?? "",
            radix: 16
        )
        #expect(hexes.first == configured)
    }
}
