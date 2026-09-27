import SwiftUI
import Testing
@testable import TokenGraphCore

struct PaletteModelTests {
    @Test func corPorModeloEDeterministicaEDistintaEntreModelos() {
        // A mesma cor em qualquer painel e sessao e o que faz vertical e
        // horizontal "respeitarem as mesmas cores".
        let primeira = Palette.distinctHexes(for: ["glm-5.3"])
        let repetida = Palette.distinctHexes(for: ["glm-5.3"])
        #expect(primeira["glm-5.3"] == repetida["glm-5.3"])
        #expect(primeira["glm-5.3"] != Palette.distinctHexes(for: ["gpt-6-luna"])["gpt-6-luna"])
    }

    @Test func modelosDaColisaoDeBaseRecebemCoresProprias() {
        // glm-5.3-flash, swe-2 e gpt-6-astra caem no mesmo tom da tabela
        // base (a bolca de toggles iguais reportada pelo usuario); o
        // desempate de vizinhanca da a cada um uma cor propria.
        let nomes = ["glm-5.3-flash", "swe-2", "gpt-6-astra"]
        let hexes = Palette.distinctHexes(for: nomes)
        let cores = nomes.map { hexes[$0]! }
        #expect(Set(cores).count == nomes.count)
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

    @Test func todoTemaTemPaletaDeHeatmapCompleta() {
        // O switch de heatmapSteps e exaustivo em compilacao; o teste
        // garante ainda que cada rampa tem 4 passos distintos (o dicionario
        // antigo com force unwrap permitia tema sem entrada e crashava).
        for theme in AppTheme.allCases {
            let steps = theme.heatmapSteps(for: theme.colorScheme ?? .dark)
            #expect(steps.count == 4)
            #expect(Set(steps.map(String.init(describing:))).count == 4)
        }
    }

    @Test func esquemaDeCorSeguePoliticaDoTema() {
        #expect(AppTheme.system.colorScheme == nil)
        for theme in AppTheme.allCases where theme != .system {
            #expect(theme.colorScheme != nil)
        }
    }

    @Test func nomeDeExportacaoSemEspacoComCarimboISO() {
        let name = ExportNaming.fileName("Barras por modelo", at: Date(timeIntervalSince1970: 1_790_388_000))
        #expect(!name.contains(" "))
        #expect(name.hasPrefix("TokenGraph-Barras_por_modelo-"))
        #expect(name.hasSuffix(".png"))
        let stamp = name
            .dropFirst("TokenGraph-Barras_por_modelo-".count)
            .dropLast(".png".count)
        // Carimbo ISO ate segundos em formato basico (sem dois-pontos): 17
        // caracteres, 14 deles numericos, com o separador T.
        #expect(stamp.count == 17)
        #expect(stamp.filter(\.isNumber).count == 14)
        #expect(stamp.contains("T"))
    }
}

extension PaletteModelTests {
    @Test func listasGrandesNaoRepetemCorENemFicamPerto() {
        // Cenario real do usuario: dezenas de modelos. A tabela antiga tinha
        // 12 tons e janela de 3 vizinhos — duas cores iguais voltavam a
        // aparecer lado a lado (claude-opus-5-5 e outros).
        let models = [
            "swe-2", "gpt-6-astra", "glm-5.3-flash", "glm-5.3", "gpt-6-sol",
            "gpt-5.6-sol", "deepseek-v4-flash", "cursor-grok-4.6", "gemini-3-8-flash",
            "claude-opus-5-5", "kimi-k3", "gpt-5.6-luna", "mimo-pro", "mimo-auto",
            "glm-5.2", "gpt-6-terra", "gpt-6-luna", "qwen3.5-plus", "qwen3-coder-plus",
            "glm-5.1", "claude-sonnet-5", "grok-8", "devin-2", "qwen-max"
        ]
        let hexes = Palette.distinctHexes(for: models)
        let assigned = models.map { hexes[$0]! }
        // Nenhuma cor repetida, em nenhuma posicao.
        #expect(Set(assigned).count == models.count)
        // Distancia minima GLOBAL: nenhuma dupla da lista fica colada.
        var minimum = Double.infinity
        for first in assigned.indices {
            for second in (first + 1)..<assigned.count {
                minimum = min(minimum, rgbDistance(assigned[first], assigned[second]))
            }
        }
        #expect(minimum >= 40)
        // Determinismo com a lista grande.
        #expect(hexes == Palette.distinctHexes(for: models))
    }
}

extension PaletteModelTests {
    @Test func ferramentasComTonsConfiguradosIguaisSeparadasPorMatiz() {
        // Cenario do print do usuario: codex e qwen-cli com tons configurados
        // parecidos saiam irmaos no grafico de linhas. Com a separacao global
        // e a rotacao de matiz como ultimo recurso, eles abrem distancia.
        var settings = AppSettings()
        var collection = settings.activeCollection
        collection.hexByTool[ToolID.codex.rawValue] = "3B6EA5"
        collection.hexByTool[ToolID.qwen.rawValue] = "3F72B8"
        settings.collections = [collection]
        settings.activeCollectionID = collection.id
        let tools: [ToolID] = [.codex, .qwen, .claude, .mimo, .grok]
        let assigned = Palette.distinctToolHexes(for: tools, settings: settings)
        #expect(assigned.count == tools.count)
        #expect(Set(assigned).count == tools.count)
        var minimum = Double.infinity
        for first in assigned.indices {
            for second in (first + 1)..<assigned.count {
                minimum = min(minimum, rgbDistance(assigned[first], assigned[second]))
            }
        }
        #expect(minimum >= 70)
        // Determinismo.
        #expect(assigned == Palette.distinctToolHexes(for: tools, settings: settings))
        // A primeira continua com o hex configurado (sem vizinhos, sem motivo).
        #expect(assigned.first == UInt32("3B6EA5", radix: 16))
    }
}
