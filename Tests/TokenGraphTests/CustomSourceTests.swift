import Foundation
import Testing
@testable import TokenGraphCore

struct CustomSourceTests {
    @Test func pastaComArquivoReconhecidoEhOrigemValida() throws {
        try fixture { root in
            let usage = root.appendingPathComponent("usage/events.jsonl")
            try FileManager.default.createDirectory(
                at: usage.deletingLastPathComponent(), withIntermediateDirectories: true)
            try #"{"input_tokens":10,"output_tokens":2}"#.write(to: usage, atomically: true, encoding: .utf8)

            let result = SourceScanner.validate(root.path, tool: .omp)
            #expect(result.isValid)
            #expect(result.usageFileCount == 1)
            #expect(result.problem == nil)
        }
    }

    @Test func caminhoInexistenteESemArquivoDeUsoFalham() throws {
        let missing = SourceScanner.validate("/caminho/que/nao/existe", tool: .omp)
        #expect(!missing.isValid)
        #expect(missing.problem == "Caminho nao encontrado.")

        try fixture { root in
            try FileManager.default.createDirectory(
                at: root.appendingPathComponent("vazia"), withIntermediateDirectories: true)
            let empty = SourceScanner.validate(root.appendingPathComponent("vazia").path, tool: .omp)
            #expect(!empty.isValid)
            #expect(empty.problem?.contains("Nenhum arquivo de uso") == true)
        }
    }

    @Test func tilExpandeParaAPastaInicial() {
        #expect(SourceScanner.expand("~") == SourceScanner.homeDirectory.path)
        #expect(SourceScanner.expand("~/Downloads") == SourceScanner.homeDirectory
            .appendingPathComponent("Downloads").path)
        #expect(SourceScanner.expand("  ") == "")
    }

    /// Pasta do usuario, Library e raiz sao amplas demais para origem (a varredura de cada recarga as
    /// percorreria inteiras); a pasta de uma ferramenta passa.
    @Test func origemAmplaDemaisERecusada() {
        let home = URL(fileURLWithPath: "/Users/alguem")
        #expect(SourceScanner.isTooBroad("/Users/alguem", home: home))
        #expect(SourceScanner.isTooBroad("/Users/alguem/", home: home))
        #expect(SourceScanner.isTooBroad("/Users/alguem/Library", home: home))
        #expect(SourceScanner.isTooBroad("/", home: home))
        #expect(!SourceScanner.isTooBroad("/Users/alguem/.ferramenta", home: home))
        // Raizes de sistema tambem; Documentos e Downloads podem (o macOS pede permissao uma vez).
        #expect(!SourceScanner.isTooBroad("/Users/alguem/Documents", home: home))
        #expect(!SourceScanner.isTooBroad("/Users/alguem/Downloads", home: home))
        #expect(SourceScanner.isTooBroad("/usr", home: home))
        // Destinos reais de links do sistema e o volume de dados do macOS tambem.
        #expect(SourceScanner.isTooBroad("/private/tmp", home: home))
        #expect(SourceScanner.isTooBroad("/System/Volumes/Data/Users/alguem", home: home))
        #expect(SourceScanner.isTooBroad("/System/Volumes/Data", home: home))
        #expect(!SourceScanner.isTooBroad("/Users/alguem/Documents/projeto/.ferramenta", home: home))
        let real = SourceScanner.validate("~", tool: .codex)
        #expect(real.problem?.contains("ampla demais") == true)
        #expect(!real.isValid)
    }

    /// Pasta que nao cabe no prazo da validacao e recusada com explicacao, sem varrer sem fim.
    @Test func validacaoComPrazoVencidoRecusaSemTravar() throws {
        try fixture { root in
            try "{}".write(to: root.appendingPathComponent("events.jsonl"), atomically: true, encoding: .utf8)
            let semPrazo = try SourceScanner.usageFileCount(
                in: root, tool: .qcoder, isDirectory: true, limit: 500, time: .zero)
            #expect(semPrazo == nil)
            let comPrazo = try SourceScanner.usageFileCount(in: root, tool: .qcoder, isDirectory: true, limit: 500)
            #expect(comPrazo == 1)
        }
    }

    @Test func origensAdicionaisChegamAosLoadersEDeteccao() throws {
        try fixture { root in
            let file = root.appendingPathComponent("events.jsonl")
            try #"{"input_tokens":7,"output_tokens":3,"timestamp":1789481219}"#
                .write(to: file, atomically: true, encoding: .utf8)

            let loaded = UsageLoaders.load(.qcoder, customRoots: [root])
            #expect(loaded.events.count == 1)
            #expect(loaded.events.first?.total == 10)

            let roots = ToolDetection.dataRoots(custom: [.omp: [root]])
            #expect(roots[.omp]?.contains(root) == true)
        }
    }

    @Test @MainActor func fontesSalvasViramRaizesERevalidamDeteccao() {
        var settings = AppSettings()
        settings.customSources = [CustomSource(tool: .omp, path: "~/Downloads")]
        let store = UsageStore(settings: settings, installedTools: [])
        let expected = URL(fileURLWithPath: SourceScanner.expand("~/Downloads"))
        #expect(store.customRootsByTool[.omp]?.contains(expected) == true)

        store.settings.customSources.append(CustomSource(tool: .gemini, path: "~/.gemini/tmp"))
        #expect(store.pendingDetectionRefresh)
        #expect(store.customRootsByTool[.gemini]?.isEmpty == false)
    }

    @Test func raizesCustomizadasAcompanhamStampsECarga() throws {
        let box = RootsBox()
        let root = URL(fileURLWithPath: "/tmp/fonte-custom")
        var refreshIO = UsageRefreshIO(loadCache: { nil }, save: { _ in }, size: { 0 })
        refreshIO.customRoots = [.omp: [root]]
        refreshIO.stamps = { custom in
            box.stamps = custom
            return .empty
        }
        refreshIO.load = { tool, _, _, _, custom in
            box.loadByTool[tool] = custom
            return UsageLoadResult(events: [], status: ToolStatus(tool: tool, available: false, eventCount: 0))
        }
        _ = UsageRefresh.run(previous: nil, stamps: try refreshIO.stamps(refreshIO.customRoots).stamps, force: false,
                             refreshRemote: false, io: refreshIO)
        #expect(box.stamps[.omp] == [root])
        #expect(box.loadByTool[.omp] == [root])
        #expect(box.loadByTool[.claude] == [])
    }

    @Test @MainActor func sidebarSomenteInstaladasComConsumo() {
        let store = UsageStore(settings: AppSettings(), installedTools: [.claude, .agy, .ccswitch])
        store.events = [
            TokenEvent(date: store.range.lowerBound, tool: .claude, input: 3, output: 1, total: 4),
            TokenEvent(date: store.range.lowerBound, tool: .zcode, input: 5, output: 1, total: 6)
        ]
        let sidebar = store.sidebarTools(range: store.range)
        #expect(sidebar == [.claude], "sem consumo no periodo nao aparece no menu da esquerda")
        #expect(!sidebar.contains(.zcode), "historico sem programa instalado fica fora da sidebar")
    }

    @Test func tipoDeGraficoPorModeloExisteNoConjuntoPadrao() {
        #expect(ChartKind.allCases.contains(.stackedModels))
        #expect(ChartKind.stackedModels.title == "Empilhamento por modelo")
        #expect(ChartPanel.defaultLayout(available: []).contains { $0.kind == .stackedModels })
    }

    @Test @MainActor func acumuladoDensoEhMemoizado() {
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        store.events = [TokenEvent(date: store.range.lowerBound.addingTimeInterval(60), tool: .claude,
                                   input: 10, output: 5, total: 15)]
        let tools: Set<ToolID> = [.claude]
        let first = store.denseCumulative(range: store.range, tools: tools)
        let cached = store.memo.values.compactMap { $0 as? [(date: Date, tokens: Int)] }.first
        #expect(cached?.count == first.count)
        let versao = store.dataVersion
        store.events = []
        #expect(store.memo.isEmpty)
        #expect(store.dataVersion != versao)
    }

    @Test @MainActor func layoutPersisteCadaEdicaoAntesDeRetornar() throws {
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        store.addPanel(kind: .line)
        let id = try #require(store.panels.last?.id)
        store.editPanel(id, keyPath: \.title, value: "Digitado")
        store.editPanel(id, keyPath: \.title, value: "Digitado mais")
        #expect(store.settings.panelLayout?.panels.first { $0.id == id }?.title == "Digitado mais")
        #expect(!store.panelLayoutDirty)
        store.flushPanelLayout()
        #expect(!store.panelLayoutDirty)
        #expect(store.settings.panelLayout?.panels.first { $0.id == id }?.title == "Digitado mais")
        store.flushPanelLayout()
        #expect(!store.panelLayoutDirty)
    }

    private final class RootsBox: @unchecked Sendable {
        var stamps: [ToolID: [URL]] = [:]
        var loadByTool: [ToolID: [URL]] = [:]
    }

    private func fixture(_ body: (URL) throws -> Void) throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(
            "tokengrafos-source-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer {
            do { try FileManager.default.removeItem(at: root) } catch {
                Issue.record("Falha ao remover fixture de origem")
            }
        }
        try body(root)
    }
}
