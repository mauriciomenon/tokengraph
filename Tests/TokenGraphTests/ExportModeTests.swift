import SwiftUI
import Testing
@testable import TokenGraphCore

/// Export do PNG: o esquema com que o arquivo e RENDERIZADO e o fundo de cada
/// modo. O defeito que estes testes fecham: o `ImageRenderer` nao herda o
/// esquema da janela, entao texto que depende do esquema (`.primary`,
/// `.secondary`, eixos e legendas) saia com a cor do tema CLARO sobre o fundo
/// escuro e o PNG ficava ilegivel em todos os temas escuros.
struct ExportModeTests {
    @Test func exportRenderizaComOEsquemaDoTema() {
        for tema in AppTheme.allCases {
            let claro = ExportCanvas.scheme(theme: tema, current: .light)
            let escuro = ExportCanvas.scheme(theme: tema, current: .dark)
            switch tema.colorScheme {
            case .light:
                #expect(claro == .light)
                #expect(escuro == .light, "tema claro renderizado com esquema escuro")
            case .dark:
                #expect(claro == .dark, "tema escuro exportado com o esquema claro")
                #expect(escuro == .dark)
            case nil:
                // System: segue o esquema em uso no app.
                #expect(claro == .light)
                #expect(escuro == .dark)
            case .some(let outro):
                #expect(claro == outro)
            }
        }
    }

    @Test func fundoSoExisteNoModoComTema() {
        for tema in AppTheme.allCases {
            #expect(ExportCanvas.background(theme: tema, mode: .themed) == tema.background)
            #expect(ExportCanvas.background(theme: tema, mode: .transparent) == nil)
        }
    }

    @Test func modosTemRotuloProprioEOrdemEstavel() {
        #expect(ExportMode.allCases == [.themed, .transparent])
        #expect(ExportMode.themed.title == "Com o tema (padrão)")
        #expect(ExportMode.transparent.title == "Sem o tema (fundo transparente)")
        #expect(ExportMode.themed.rawValue == "themed")
    }

    @Test func larguraDoExportEUmaSo() {
        // O desenho dos paineis no modo export usa a mesma largura da moldura.
        let util = ExportCanvas.width - ExportCanvas.padding * 2
        #expect(util > 0)
        #expect(ExportCanvas.width == 1400)
    }
}
