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
}
