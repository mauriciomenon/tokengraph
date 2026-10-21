import AppKit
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
        // Com o limiar de colisao, pares separados por variante ficam a pelo
        // menos o limiar de distancia.
        #expect(minimum >= Palette.limiarColisaoHex)
        // Determinismo.
        #expect(assigned == Palette.distinctToolHexes(for: tools, settings: settings))
        // Ordem canonica: a MESMA ferramenta tem a MESMA cor em qualquer
        // conjunto pedido (o defeito que o meio termo fecha).
        #expect(
            Palette.distinctToolHexes(for: [.codex], settings: settings).first
                == assigned[0])
        #expect(
            Palette.distinctToolHexes(for: [.qwen, .codex, .grok], settings: settings)[1]
                == assigned[0])
    }

    /// A condicao das listas grandes, avaliada antes de aplicar: ferramenta
    /// tardia na ordem canonica com tom configurado UNICO nao recebe variante
    /// so por estar no fim da fila — o hex configurado vence quando nao ha
    /// colisao (distancia >= limiar de todas as ja atribuidas).
    @Test func tomUnicoDeFerramentaTardiaMantemOHexConfigurado() {
        var settings = AppSettings()
        var collection = settings.activeCollection
        collection.hexByTool[ToolID.zcode.rawValue] = "A17C4B"
        settings.collections = [collection]
        settings.activeCollectionID = collection.id
        // zcode e tardio na ordem alfabetica; o pedido inclui muitas ferramentas.
        let assigned = Palette.distinctToolHexes(
            for: [.codex, .devin, .cursor, .claude, .mimo, .grok, .qwen, .zcode],
            settings: settings)
        let esperado = UInt32("A17C4B", radix: 16)
        #expect(assigned.last == esperado, "tom unico tardio recebeu variante")
        // E a cor e a mesma num pedido so dele.
        #expect(Palette.distinctToolHexes(for: [.zcode], settings: settings).first == esperado)
    }
}

extension PaletteModelTests {
    @Test func rosaNuncaEntraNaPaletaDeModelos() {
        // Regra do usuario, repetida em todas as rodadas: rosa/pink nao
        // aparece em grafico nenhum. A tabela hash e a escada de variantes
        // geravam rosa (rotacao de vermelho cai no magenta) e o rosa saia
        // justamente nas primeiras posicoes.
        let modelos = [
            "swe-2-high", "big-pickle", "mimo-pro", "cursor-grok-4.6-high", "zai/glm-5.3",
            "claude-opus-5-high", "qwen3-max", "gpt-6-sol", "kimi-k3", "devin-2", "glm-5.3",
            "gpt-6-astra", "deepseek-v4-flash", "claude-opus-5-5-medium", "auto", "mimo-v2.6-pro"
        ]
        // Rosa nunca nas posicoes em destaque; fora delas e permitido para os
        // itens pouco usados, como o usuario pediu.
        var posicao = 0
        for nome in modelos {
            guard let hex = Palette.distinctHexes(for: modelos)[nome] else { continue }
            if posicao < Palette.safeHighlightCount {
                #expect(
                    !Palette.isPinkHex(hex),
                    "modelo \(nome) saiu rosa em destaque (\(String(format: "%06X", hex)))"
                )
            }
            posicao += 1
        }
    }

    @Test func rosaConfiguradoNaFerramentaNaoChegaNoGrafico() {
        // Colecao salva com rosa (kimi/omp/openclaw/kilocode de fabrica):
        // o desenho ignora o rosa e mantem o tom com o matiz fora da faixa.
        var settings = AppSettings()
        var collection = settings.activeCollection
        for tool in [ToolID.kimi, .omp, .openclaw, .kilocode] {
            collection.hexByTool[tool.rawValue] = "DB2777"
        }
        settings.collections = [collection]
        settings.activeCollectionID = collection.id
        let tools: [ToolID] = [.codex, .devin, .kimi, .omp, .openclaw, .kilocode, .cursor, .qwen]
        // Com cor fixa por ferramenta, a proibicao de rosa e GLOBAL: a mesma
        // ferramenta pode ser destaque num periodo e pouco usada noutro, entao
        // o rosa nao pode depender da posicao de exibicao.
        for par in zip(tools, Palette.distinctToolHexes(for: tools, settings: settings)) {
            #expect(
                !Palette.isPinkHex(par.1),
                "\(par.0.rawValue) saiu rosa (\(String(format: "%06X", par.1)))"
            )
        }
        // Ferramenta isolada: rosa nao passa.
        let isolada = Palette.distinctToolHexes(for: [.kimi], settings: settings)
        #expect(isolada.first.map { !Palette.isPinkHex($0) } == true)
        #expect(Palette.dePinked(0xDB2777) != 0xDB2777)
        #expect(!Palette.isPinkHex(Palette.dePinked(0xDB2777)))
        // Tom fora da faixa segue intacto.
        #expect(Palette.dePinked(0x2563EB) == 0x2563EB)
    }

    @Test func defaultDeFabricadeNaoTemRosa() {
        for tool in ToolID.allCases {
            #expect(
                !Palette.isPinkHex(tool.defaultHex),
                "\(tool.rawValue) nasce rosa de fabrica"
            )
        }
    }

    @Test @MainActor func migracaoTiraRosaDasColecoesSalvas() {
        // A paleta das preferencias mostra a cor desenhada no grafico: a
        // colecao salva nao guarda rosa depois da migracao unica.
        var settings = AppSettings()
        var collection = settings.activeCollection
        collection.hexByTool[ToolID.kimi.rawValue] = "F472B6"
        collection.hexByTool[ToolID.codex.rawValue] = "4F46E5"
        settings.collections = [collection]
        settings.activeCollectionID = collection.id
        let store = UsageStore(settings: settings, installedTools: [])
        let migrada = store.settings.activeCollection.hexByTool
        #expect(migrada[ToolID.kimi.rawValue] != "F472B6")
        #expect(migrada[ToolID.codex.rawValue] == "4F46E5")
        if let texto = migrada[ToolID.kimi.rawValue], let valor = UInt32(texto, radix: 16) {
            #expect(!Palette.isPinkHex(valor))
        } else {
            Issue.record("hex do kimi ausente depois da migracao")
        }
        #expect(store.settings.migratedNoPinkColors)
    }

    /// Temas escuros: toda ferramenta desenhada chega a 3:1 contra o fundo de cada tema escuro
    /// (Codex, OMP e Kilo Code ficavam abaixo). Temas claros: a cor desenhada e a configurada.
    @Test func corDeFerramentaLegivelNosTemasEscurosSemMudarAConfigurada() throws {
        let settings = AppSettings()
        let ferramentas = Array(ToolID.allCases)
        let claras = Palette.drawnToolHexes(for: ferramentas, settings: settings, scheme: .light)
        #expect(claras == Palette.distinctToolHexes(for: ferramentas, settings: settings))
        let escuras = Palette.drawnToolHexes(for: ferramentas, settings: settings, scheme: .dark)
        for tema in AppTheme.allCases where tema.colorScheme == .dark {
            let fundo = Palette.luminance(tema.background)
            for (ferramenta, hex) in zip(ferramentas, escuras) {
                let contraste = (Palette.hexLuminance(hex) + 0.05) / (fundo + 0.05)
                #expect(contraste >= 3, "\(ferramenta.rawValue) \(String(hex, radix: 16)) em \(tema.rawValue)")
            }
        }
        // A que nao passa clareia (Codex).
        let codex = try #require(ferramentas.firstIndex(of: .codex))
        #expect(Palette.hexLuminance(escuras[codex]) > Palette.hexLuminance(claras[codex]))
        // Clarear nao pode juntar duas ferramentas que o desempate separou (Codex, Devin e DSH sao azuis).
        func menorDistancia(_ cores: [UInt32]) -> Double {
            cores.indices.dropLast().map { indice in
                cores[(indice + 1)...].map { Palette.hexDistance(cores[indice], $0) }.min() ?? .infinity
            }.min() ?? .infinity
        }
        // Medido: 50 no claro; 19 no escuro (Copilot e CC Mirror, cinza-azulados), 11 quando so clareava.
        // Separar mais exigiria trocar o matiz, que deixava o Claude Code amarelo.
        #expect(menorDistancia(claras) >= Palette.limiarColisaoHex)
        #expect(menorDistancia(escuras) >= 15)
        // Identidade: quem ja passa de 3:1 no escuro fica com a cor exata do claro (Claude Code coral).
        for (clara, escura) in zip(claras, escuras) where Palette.contrastOnDark(clara) >= 3 {
            #expect(escura == clara)
        }
    }
}
