import Foundation
import Testing
@testable import TokenGraphCore

struct UsageDeepScanTests {
    /// Home de teste em pasta temporaria; caminhos comparados por sufixo (/private no macOS).
    private struct Home {
        let url: URL

        init() throws {
            url = FileManager.default.temporaryDirectory
                .appendingPathComponent("tokengraph-deepscan-\(UUID().uuidString)/home", isDirectory: true)
                .resolvingSymlinksInPath()
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        }

        func dir(_ path: String) throws {
            try FileManager.default.createDirectory(
                at: url.appendingPathComponent(path, isDirectory: true), withIntermediateDirectories: true)
        }

        func file(_ path: String) throws {
            let file = url.appendingPathComponent(path)
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data("{}".utf8).write(to: file)
        }

        func remove() { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
    }

    @Test func varreduraEncontraAssinaturasConhecidasEDesconhecidas() throws {
        let home = try Home()
        defer { home.remove() }
        // Conhecidas: banco do mimo no XDG, ledger do dsh na home, registro do
        // qwen; desconhecida: spend-ledger em App Support.
        try home.file(".local/share/mimocode/mimocode.db")
        try home.dir(".dsh/dsh-usage")
        try home.file(".qwen/usage_record.jsonl")
        try home.file("Library/Application Support/Coisa/spend-ledger-owner.sqlite")
        // Profundidade maior que o limite da home nao e alcancada.
        try home.file(".muito/profundo/nao/alcanca/usage.db")
        let progress = try UsageDeepScan.scan(home: home.url)
        let findings = progress.findings
        let paths = Set(findings.map(\.path))
        #expect(progress.isComplete)
        #expect(paths.contains { $0.hasSuffix(".local/share/mimocode/mimocode.db") })
        #expect(findings.first { $0.path.hasSuffix("mimocode.db") }?.tool == .mimo)
        #expect(findings.first { $0.path.hasSuffix("dsh-usage") }?.tool == .dsh)
        #expect(findings.first { $0.path.hasSuffix("usage_record.jsonl") }?.tool == .qwen)
        #expect(findings.first { $0.path.hasSuffix("spend-ledger-owner.sqlite") }?.tool == nil)
        #expect(!paths.contains { $0.contains("nao/alcanca") })
        // Achado da XDG aparece uma vez (a base home nao entra em .local/share).
        #expect(findings.filter { $0.path.hasSuffix("mimocode.db") }.count == 1)
    }

    /// Progresso salvo com a lista de bases noutra ordem: retoma na mesma pasta pelo caminho, nao pelo indice.
    @Test func retomadaSegueOCaminhoDaBaseENaoOIndice() throws {
        let home = try Home()
        defer { home.remove() }
        try home.file(".local/share/mimocode/mimocode.db")
        try home.file(".qwen/usage_record.jsonl")
        var salvo = UsageDeepScan.Progress(startedAt: Date())
        salvo.base = 0  // indice da base home, mas o caminho salvo e o da XDG
        salvo.basePath = home.url.appendingPathComponent(".local/share").path
        let progress = try UsageDeepScan.scan(home: home.url, continuing: salvo)
        let paths = progress.findings.map(\.path)
        #expect(progress.isComplete)
        #expect(paths.contains { $0.hasSuffix("mimocode.db") })
        // A base home (indice 0) ficou para tras: a retomada nao voltou a ela.
        #expect(!paths.contains { $0.hasSuffix("usage_record.jsonl") })
    }

    /// Base salva que nao existe mais: recomeca daquela posicao, sem o ponto de retomada da pasta antiga.
    @Test func retomadaComBaseQueSumiuRecomecaNaPosicao() throws {
        let home = try Home()
        defer { home.remove() }
        try home.file(".local/share/mimocode/mimocode.db")
        var salvo = UsageDeepScan.Progress(startedAt: Date())
        salvo.base = 2  // posicao da base de dados XDG
        salvo.basePath = home.url.appendingPathComponent("pasta-que-sumiu").path
        salvo.resumeAt = "zzz"  // retomada da pasta antiga pularia tudo antes de "zzz"
        let progress = try UsageDeepScan.scan(home: home.url, continuing: salvo)
        #expect(progress.isComplete)
        #expect(progress.findings.contains { $0.path.hasSuffix("mimocode.db") })
    }

    @Test func varreduraEmHomeVaziaNaoAchaNada() throws {
        let home = try Home()
        defer { home.remove() }
        let progress = try UsageDeepScan.scan(home: home.url)
        #expect(progress.findings.isEmpty)
        #expect(progress.isComplete)
    }

    /// Pastas protegidas do macOS (pediriam permissao), link simbolico e pacote ficam de fora.
    @Test func documentosEntramLinkEPacoteNao() throws {
        let home = try Home()
        defer { home.remove() }
        try home.file("Documents/proj/usage.db")
        try home.file("Downloads/state.db")
        try home.file("Ferramenta.app/Contents/usage.db")
        try home.file(".fora/sessions.db")
        try FileManager.default.createSymbolicLink(
            at: home.url.appendingPathComponent(".atalho"),
            withDestinationURL: home.url.appendingPathComponent(".fora"))
        // Link circular: nunca seguido, a varredura termina.
        try FileManager.default.createSymbolicLink(
            at: home.url.appendingPathComponent(".fora/volta"), withDestinationURL: home.url)
        let paths = try UsageDeepScan.scan(home: home.url).findings.map(\.path)
        // Documentos e Downloads entram (o macOS pede permissao uma vez; negada, ficam como ilegiveis).
        #expect(paths.contains { $0.hasSuffix("Documents/proj/usage.db") })
        #expect(paths.contains { $0.hasSuffix("Downloads/state.db") })
        #expect(!paths.contains { $0.contains("Ferramenta.app") })
        #expect(!paths.contains { $0.contains("/.atalho/") || $0.contains("/volta/") })
        #expect(paths.contains { $0.hasSuffix(".fora/sessions.db") })
    }

    /// Pasta de primeiro nivel enorme e cortada pelo teto proprio; as seguintes ainda sao vistas.
    @Test func pastaEnormeNaoPrendeABusca() throws {
        let home = try Home()
        defer { home.remove() }
        for index in 0..<40 { try home.file(".a-grande/item\(index).txt") }
        try home.file(".b-depois/state.db")
        var limits = UsageDeepScan.Limits.manual
        limits.maxEntriesPerTopLevel = 10
        let progress = try UsageDeepScan.scan(home: home.url, limits: limits)
        #expect(progress.isComplete)
        #expect(progress.truncated.contains { $0.hasSuffix(".a-grande") })
        #expect(progress.findings.contains { $0.path.hasSuffix(".b-depois/state.db") })
    }

    /// Orcamento estourado: a passada para, diz onde continuar e a seguinte termina o trabalho sem repetir
    /// achados; procura completa seguinte comeca do zero lembrando que ja houve uma.
    @Test func passadaLimitadaRetomaDeOndeParou() throws {
        let home = try Home()
        defer { home.remove() }
        for index in 0..<6 { try home.file(".ferramenta\(index)/state.db") }
        var limits = UsageDeepScan.Limits.manual
        limits.maxEntries = 5
        var progress = try UsageDeepScan.scan(home: home.url, limits: limits)
        #expect(!progress.isComplete)
        var passes = 1
        while !progress.isComplete, passes < 20 {
            progress = try UsageDeepScan.scan(home: home.url, continuing: progress, limits: limits)
            passes += 1
        }
        #expect(progress.isComplete)
        #expect(progress.findings.count == 6)
        #expect(progress.previousFinishedAt == nil)
        let next = try UsageDeepScan.scan(home: home.url, continuing: progress)
        #expect(next.previousFinishedAt == progress.finishedAt)
        #expect(next.findings.count == 6)
    }

    /// Pasta que nenhuma passada consegue terminar (prazo sempre vencido) fica cortada e a procura avanca:
    /// sempre termina, em vez de recomecar a mesma pasta para sempre.
    @Test func pastaLentaNaoPrendeARetomada() throws {
        let home = try Home()
        defer { home.remove() }
        for index in 1...3 { try home.file(".x\(index)/arquivo.txt") }
        var limits = UsageDeepScan.Limits.manual
        limits.duration = .zero
        var progress = try UsageDeepScan.scan(home: home.url, limits: limits)
        var passes = 1
        while !progress.isComplete, passes < 20 {
            progress = try UsageDeepScan.scan(home: home.url, continuing: progress, limits: limits)
            passes += 1
        }
        #expect(progress.isComplete)
        #expect(progress.truncated.filter { $0.contains("/.x") }.count == 3)
    }

    /// procura.json de versao anterior (sem os campos novos, com retomada numerica) e lido sem perder os achados.
    @Test func progressoAntigoELido() throws {
        let antigo = #"""
            {"startedAt":800000000,"findings":[{"path":"/x/state.db","tool":"hermes"}],"base":2,"resumeAt":3,
             "truncated":[],"visited":10,"cardDismissed":true}
            """#
        let progress = try JSONDecoder().decode(UsageDeepScan.Progress.self, from: Data(antigo.utf8))
        #expect(progress.findings.count == 1)
        #expect(progress.base == 2)
        #expect(progress.resumeAt == nil)
        #expect(progress.cardDismissed)
        #expect(progress.attempt == 0 && progress.failures == 0)
    }

    /// Espera entre tentativas depois de erro: 1, 2, 4, 8 minutos... ate 24 h.
    @Test func esperaExponencialComTeto() {
        #expect(UsageDeepScan.retryDelay(failures: 1) == 60)
        #expect(UsageDeepScan.retryDelay(failures: 2) == 120)
        #expect(UsageDeepScan.retryDelay(failures: 4) == 480)
        #expect(UsageDeepScan.retryDelay(failures: 30) == 86_400)
    }

    /// Pasta que nao cabe numa passada nao e cortada de cara: a seguinte tenta com o dobro do orcamento e
    /// termina, sem marcar a pasta como vista em parte.
    @Test func pastaLentaGanhaOrcamentoDobradoAntesDeCortar() throws {
        let home = try Home()
        defer { home.remove() }
        for index in 0..<10 { try home.file(".grande/a\(index).txt") }
        try home.file(".grande/state.db")
        var limits = UsageDeepScan.Limits.manual
        limits.maxEntries = 4
        var progress = try UsageDeepScan.scan(home: home.url, limits: limits)
        var passes = 1
        while !progress.isComplete, passes < 10 {
            progress = try UsageDeepScan.scan(home: home.url, continuing: progress, limits: limits)
            passes += 1
        }
        #expect(progress.isComplete)
        #expect(progress.truncated.isEmpty)
        #expect(progress.findings.contains { $0.path.hasSuffix(".grande/state.db") })
        #expect(progress.attempt == 0)
    }

    /// Base que e link (ex.: ~/.config apontando para outro volume) nao e percorrida: a procura nao sai da home.
    @Test func baseQueELinkFicaDeFora() throws {
        let home = try Home()
        defer { home.remove() }
        let fora = home.url.deletingLastPathComponent().appendingPathComponent("fora-da-home")
        try FileManager.default.createDirectory(at: fora, withIntermediateDirectories: true)
        try Data("{}".utf8).write(to: fora.appendingPathComponent("state.db"))
        try FileManager.default.createSymbolicLink(
            at: home.url.appendingPathComponent(".config"), withDestinationURL: fora)
        let progress = try UsageDeepScan.scan(home: home.url)
        #expect(progress.findings.isEmpty)
        #expect(progress.isComplete)
    }

    /// Pasta sem permissao de leitura e registrada como ilegivel (nao como vista e vazia).
    @Test func pastaIlegivelERegistrada() throws {
        let home = try Home()
        defer {
            try? FileManager.default.setAttributes(
                [.posixPermissions: 0o755], ofItemAtPath: home.url.appendingPathComponent(".fechada").path)
            home.remove()
        }
        try home.file(".fechada/state.db")
        try FileManager.default.setAttributes(
            [.posixPermissions: 0], ofItemAtPath: home.url.appendingPathComponent(".fechada").path)
        let progress = try UsageDeepScan.scan(home: home.url)
        #expect(progress.unreadable.contains { $0.hasSuffix(".fechada") })
        #expect(progress.findings.isEmpty)
    }

    /// Sonda opt-in (TG_DISCOVERY_PROBE=1): procura no home real, em passadas automaticas, ate completar.
    /// So nomes de arquivos; imprime tempo, entradas, achados e pastas cortadas.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["TG_DISCOVERY_PROBE"] == "1"))
    func sondaProcuraNoHomeReal() throws {
        var progress: UsageDeepScan.Progress?
        let start = ContinuousClock.now
        var passes = 0
        repeat {
            let passStart = ContinuousClock.now
            progress = try UsageDeepScan.scan(continuing: progress)
            passes += 1
            print("PROCURA|passada \(passes)|\(ContinuousClock.now - passStart)|base \(progress!.base)"
                + "|entradas \(progress!.visited)|achados \(progress!.findings.count)")
        } while !(progress?.isComplete ?? true) && passes < 30
        print("PROCURA|total \(ContinuousClock.now - start)|completa \(progress!.isComplete)")
        for path in progress!.truncated { print("PROCURA|cortada|\(path)") }
        for finding in progress!.findings { print("PROCURA|achado|\(finding.tool?.rawValue ?? "-")|\(finding.path)") }
    }

    /// Pastas por variavel de ambiente: so caminho absoluto e nao vazio; o resto cai no padrao.
    @Test func variavelDeAmbienteSoValeComCaminhoAbsoluto() {
        let env = ["CODEX_HOME": "/opt/codex", "VAZIA": "  ", "RELATIVA": "codex", "XDG_DATA_HOME": "/dados/"]
        #expect(ToolID.environmentDirectory("CODEX_HOME", environment: env)?.path == "/opt/codex")
        #expect(ToolID.environmentDirectory("XDG_DATA_HOME", environment: env)?.path == "/dados")
        #expect(ToolID.environmentDirectory("VAZIA", environment: env) == nil)
        #expect(ToolID.environmentDirectory("RELATIVA", environment: env) == nil)
        #expect(ToolID.environmentDirectory("AUSENTE", environment: env) == nil)
        // Sem CODEX_HOME no ambiente dos testes, as raizes do Codex sao as padrao, sem repeticao.
        if ToolID.processEnvironment["CODEX_HOME"] == nil {
            #expect(ToolID.codex.sessionRoots.map(\.lastPathComponent) == ["sessions", "archived_sessions"])
        }
    }

    /// Prazo vencido: para sem visitar nada e sem achar que terminou.
    @Test func prazoVencidoParaSemTerminar() throws {
        let home = try Home()
        defer { home.remove() }
        try home.file(".x/state.db")
        var limits = UsageDeepScan.Limits.manual
        limits.duration = .zero
        let progress = try UsageDeepScan.scan(home: home.url, limits: limits)
        #expect(!progress.isComplete)
        #expect(progress.findings.isEmpty)
    }
}
