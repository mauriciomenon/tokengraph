import Foundation
import Testing
@testable import TokenGraphCore

/// Um valor fora do catalogo (preset aposentado, ferramenta renomeada, tipo de
/// grafico removido) em QUALQUER campo do settings.json cai no padrao daquele
/// campo; o arquivo nao vira "corrompido" e as outras preferencias ficam.
struct PreferenciasTolerantesTests {
    /// Grava um settings valido com painel, linha de exportacao e origem custom,
    /// aplica `mutar` no JSON e recarrega pelo caminho real do app.
    private func carregarComMutacao(
        _ mutar: (inout [String: Any]) -> Void
    ) throws -> (settings: AppSettings, copiasDeCorrupcao: Int) {
        let pasta = FileManager.default.temporaryDirectory
            .appendingPathComponent("tg-settings-tolerante-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: pasta, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: pasta) }
        let arquivo = pasta.appendingPathComponent("settings.json")

        var base = AppSettings()
        base.toolVisibleCount = 9
        base.periodPreset = .last30d
        let painel = ChartPanel(title: "P", kind: .line, tools: [.codex], colorMode: .brand)
        base.panelLayout = PanelLayout(panels: [painel], closedPanels: [], knownAvailableTools: [.codex, .claude])
        base.exportRows = [
            ChartExportRow(kind: .heatmap, preset: .currentMonth),
            ChartExportRow(kind: .line, preset: .last7d)
        ]
        base.customSources = [
            CustomSource(tool: .codex, path: "/a"),
            CustomSource(tool: .claude, path: "/b")
        ]
        let dados = try JSONEncoder().encode(base)
        var json = try #require(try JSONSerialization.jsonObject(with: dados) as? [String: Any])
        mutar(&json)
        try JSONSerialization.data(withJSONObject: json).write(to: arquivo)

        let settings = SettingsStore.load(from: arquivo)
        let copias = try FileManager.default.contentsOfDirectory(atPath: pasta.path)
            .filter { $0.hasPrefix("settings.corrupt-") }.count
        return (settings, copias)
    }

    private func mutarPainel(_ json: inout [String: Any], _ chave: String, _ valor: Any) {
        var layout = json["panelLayout"] as? [String: Any] ?? [:]
        var paineis = layout["panels"] as? [[String: Any]] ?? []
        paineis[0][chave] = valor
        layout["panels"] = paineis
        json["panelLayout"] = layout
    }

    @Test func presetDoPeriodoDesconhecidoNaoResetaPreferencias() throws {
        let (settings, copias) = try carregarComMutacao { $0["periodPreset"] = "preset-aposentado" }
        #expect(copias == 0)
        #expect(settings.toolVisibleCount == 9)
        #expect(settings.periodPreset == .last7d)
    }

    @Test func enumsDoTopoDesconhecidosCaemCadaUmNoSeuPadrao() throws {
        let (settings, copias) = try carregarComMutacao {
            for chave in ["theme", "toolSort", "modelSort", "defaultColorMode", "defaultChartKind"] {
                $0[chave] = "valor-aposentado"
            }
        }
        let padrao = AppSettings()
        #expect(copias == 0)
        #expect(settings.toolVisibleCount == 9)
        #expect(settings.theme == padrao.theme)
        #expect(settings.toolSort == padrao.toolSort)
        #expect(settings.modelSort == padrao.modelSort)
        #expect(settings.defaultColorMode == padrao.defaultColorMode)
        #expect(settings.defaultChartKind == padrao.defaultChartKind)
    }

    @Test func escalaEIntervaloDoPainelDesconhecidosCaemNoPadrao() throws {
        let (settings, copias) = try carregarComMutacao {
            mutarPainel(&$0, "scalePreset", "preset-aposentado")
            mutarPainel(&$0, "bucketInterval", "intervalo-aposentado")
        }
        #expect(copias == 0)
        #expect(settings.toolVisibleCount == 9)
        let painel = try #require(settings.panelLayout?.panels.first)
        #expect(painel.title == "P")
        #expect(painel.scalePreset == .last7d)
        #expect(painel.bucketInterval == nil)
    }

    @Test func ferramentaConhecidaRenomeadaNaoDerrubaOLayout() throws {
        let (settings, copias) = try carregarComMutacao {
            var layout = $0["panelLayout"] as? [String: Any] ?? [:]
            layout["knownAvailableTools"] = ["ferramenta-renomeada", "codex"]
            $0["panelLayout"] = layout
        }
        #expect(copias == 0)
        #expect(settings.panelLayout?.knownAvailableTools == [.codex])
        #expect(settings.panelLayout?.panels.count == 1)
    }

    @Test func linhaDeExportacaoComTipoOuPresetDesconhecidoCaiNoPadrao() throws {
        let (settings, copias) = try carregarComMutacao {
            var linhas = $0["exportRows"] as? [[String: Any]] ?? []
            linhas[0]["kind"] = "grafico-removido"
            linhas[0]["preset"] = "preset-aposentado"
            $0["exportRows"] = linhas
        }
        #expect(copias == 0)
        #expect(settings.toolVisibleCount == 9)
        #expect(settings.exportRows.count == 2)
        #expect(settings.exportRows[0].kind == .line)
        #expect(settings.exportRows[0].preset == .last7d)
        #expect(settings.exportRows[1].kind == .line)
    }

    /// Origem de ferramenta que nao existe mais nao tem como ser lida: sai da
    /// lista, e as outras origens ficam.
    @Test func origemDeFerramentaDesconhecidaSaiSemDerrubarAsOutras() throws {
        let (settings, copias) = try carregarComMutacao {
            var origens = $0["customSources"] as? [[String: Any]] ?? []
            origens[0]["tool"] = "ferramenta-renomeada"
            $0["customSources"] = origens
        }
        #expect(copias == 0)
        #expect(settings.toolVisibleCount == 9)
        #expect(settings.customSources.map(\.path) == ["/b"])
    }
}
