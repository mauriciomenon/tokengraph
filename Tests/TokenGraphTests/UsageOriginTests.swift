import Foundation
import Testing

@testable import TokenGraphCore

/// Origem do uso: classificacao pela evidencia gravada, forma gravada,
/// anotacao do historico sem fontes, filtro da barra lateral e series do grafico.
struct UsageOriginTests {
    private func event(
        _ tool: ToolID, raw: String = "{}", provider: String? = nil, total: Int = 10,
        date: Date = Date(timeIntervalSince1970: 1_791_000_000)
    ) -> TokenEvent {
        var metadata = UsageMetadata()
        metadata.timePrecision = "event"
        metadata.rawUsageJSON = raw
        return TokenEvent(
            date: date, tool: tool, model: "modelo-x", input: total, output: 0, total: total,
            provider: provider, sourceEventID: UUID().uuidString, metadata: metadata)
    }

    @Test func classificaPelaEvidenciaGravada() {
        let cursorAutomation = event(.cursor, raw: #"{"Automation ID":"c628","Cloud Agent ID":"bc-1"}"#)
        let cursorCloud = event(.cursor, raw: #"{"Automation ID":"","Cloud Agent ID":"bc-2"}"#)
        let cursorDireto = event(.cursor, raw: #"{"Automation ID":"","Cloud Agent ID":""}"#)
        let claudeSDK = event(.claude, raw: #"{"recordMetadata":{"entrypoint":"sdk-py"}}"#)
        let claudeCLI = event(.claude, raw: #"{"recordMetadata":{"entrypoint":"cli"}}"#)
        let codexExec = event(
            .codex, raw: #"{"recordMetadata":{"model_provider":"openai","originator":"codex_exec"}}"#)
        let codexTap = event(
            .codex, raw: #"{"recordMetadata":{"model_provider":"claude-tap-openai","originator":"codex-tui"}}"#)
        let ompGateway = event(.omp, provider: "opencodex")
        let ompDevin = event(.omp, provider: "devin")
        let grok = event(.grok, raw: #"{"recordMetadata":{"session_kind":"headless"}}"#)
        let gateway = event(.opencodex)
        #expect(UsageOrigin.classify(cursorAutomation) == UsageOrigin(automation: "Cursor Automation"))
        #expect(UsageOrigin.classify(cursorCloud) == UsageOrigin(automation: "Cursor Cloud Agent"))
        #expect(UsageOrigin.classify(cursorDireto).kind == .direct)
        #expect(UsageOrigin.classify(claudeSDK) == UsageOrigin(automation: "Claude SDK"))
        #expect(UsageOrigin.classify(claudeCLI).kind == .direct)
        #expect(UsageOrigin.classify(codexExec) == UsageOrigin(automation: "Codex exec"))
        #expect(UsageOrigin.classify(codexTap) == UsageOrigin(proxy: "claude-tap"))
        #expect(UsageOrigin.classify(ompGateway) == UsageOrigin(proxy: "OpenCodex"))
        #expect(UsageOrigin.classify(ompDevin).kind == .direct)
        #expect(UsageOrigin.classify(grok) == UsageOrigin(automation: "Grok headless"))
        #expect(UsageOrigin.classify(gateway) == UsageOrigin(proxy: "OpenCodex"))
        let hermes = event(.hermes, raw: #"{"recordMetadata":{"session_source":"oneshot"}}"#)
        let hermesCLI = event(.hermes, raw: #"{"recordMetadata":{"session_source":"cli"}}"#)
        let autopilot = event(.copilot, raw: #"{"recordMetadata":{"client_name":"github/autopilot"}}"#)
        let viaHermes = event(.copilot, raw: #"{"recordMetadata":{"client_name":"hermes-agent"}}"#)
        let copilotCLI = event(.copilot, raw: #"{"recordMetadata":{"client_name":"github/cli"}}"#)
        let claudeBG = event(.claude, raw: #"{"recordMetadata":{"entrypoint":"cli","sessionKind":"bg"}}"#)
        #expect(UsageOrigin.classify(hermes) == UsageOrigin(automation: "Hermes oneshot"))
        #expect(UsageOrigin.classify(hermesCLI).kind == .direct)
        #expect(UsageOrigin.classify(autopilot) == UsageOrigin(automation: "Copilot autopilot"))
        #expect(UsageOrigin.classify(viaHermes) == UsageOrigin(automation: "Copilot via Hermes"))
        #expect(UsageOrigin.classify(copilotCLI).kind == .direct)
        #expect(UsageOrigin.classify(claudeBG) == UsageOrigin(automation: "Claude background"))
        let ambos = event(
            .codex, raw: #"{"recordMetadata":{"model_provider":"claude-tap-openai","originator":"codex_exec"}}"#)
        #expect(UsageOrigin.classify(ambos).kind == .proxyAutomation)
        #expect(UsageOrigin.classify(ambos).detailTitle == "Proxy claude-tap + Automação Codex")
    }

    @Test func cacheSemVersaoDosLeitoresNovosReleSoGrokCCMirrorEQoder() {
        var snapshot = UsageSnapshot(savedAt: Date(), stamps: [:], events: [])
        #expect(UsageCache.canReuseTool(.grok, snapshot: snapshot, stamps: [:], now: Date()))
        snapshot.readerVersions = nil  // cache gravado antes da 0.214
        for tool in [ToolID.grok, .ccMirror, .qcoder] {
            #expect(!UsageCache.canReuseTool(tool, snapshot: snapshot, stamps: [:], now: Date()))
        }
        #expect(UsageCache.canReuseTool(.codex, snapshot: snapshot, stamps: [:], now: Date()))
        #expect(!UsageCache.canReuse(snapshot, stamps: [:]))
    }

    @Test func acumuladoPorModeloSomaDoInicioDoPeriodo() {
        let base = Date(timeIntervalSince1970: 1_791_000_000)
        let points = [
            ModelPoint(date: base.addingTimeInterval(3_600), model: "a", tokens: 5),
            ModelPoint(date: base, model: "a", tokens: 10),
            ModelPoint(date: base, model: "b", tokens: 1),
            ModelPoint(date: base.addingTimeInterval(3_600), model: "b", tokens: 0)
        ]
        let acumulado = Aggregation.cumulativeByModel(points)
        #expect(acumulado.filter { $0.model == "a" }.map(\.tokens) == [10, 15])
        #expect(acumulado.filter { $0.model == "b" }.map(\.tokens) == [1, 1])
    }

    @Test func formaGravadaIdaEVolta() {
        for origin in [UsageOrigin(), UsageOrigin(automation: "Codex exec"), UsageOrigin(proxy: "OpenCodex"),
                       UsageOrigin(proxy: "claude-tap", automation: "Codex exec")] {
            #expect(UsageOrigin(stored: origin.stored) == origin)
        }
        #expect(UsageOrigin.direct.stored == nil)
        #expect(UsageOrigin.proxyName(route: "ccr") == "Claude Code Router")
        #expect(UsageOrigin.proxyName(route: "openrouter") == nil)
    }

    @Test func historicoSemOrigemRecebeAnotacaoSemMudarIdentidade() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("tg-origem-\(UUID())")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { do { try FileManager.default.removeItem(at: root) } catch { Issue.record(error) } }
        let archive = root.appendingPathComponent("usage.sqlite3")
        let backup = root.appendingPathComponent("backup.sqlite3")
        let automacao = event(.cursor, raw: #"{"Automation ID":"c628","Cloud Agent ID":"bc-1"}"#)
        let direto = event(.cursor, raw: #"{"Automation ID":"","Cloud Agent ID":""}"#)
        try UsageArchive.save(UsageSnapshot(savedAt: Date(), stamps: [:], events: [automacao, direto]), at: archive)
        let identity = "SELECT event_key,fingerprint,total_tokens FROM usage_events ORDER BY event_key"
        let before = try SQLite.query(archive, sql: identity)
        // Banco anterior a esta versao: sem a chave e sem o marco do ultimo passe.
        try UsageArchive.withDatabase(archive, writing: true) { database, _ in
            try UsageArchive.execute(database, """
                UPDATE usage_events SET metadata_json=json_remove(metadata_json,'$.usageOrigin');
                DROP TABLE IF EXISTS usage_origin_state;
                """)
        }
        _ = try UsageCache.loadChecked(archiveURL: archive, backupURL: backup, sources: [])
        let origins = try SQLite.query(
            archive, sql: "SELECT usage_origin FROM usage_events WHERE usage_origin IS NOT NULL")
        #expect(origins.count == 1)
        #expect(try SQLite.query(archive, sql: identity) == before)
        let stored = try UsageArchive.events(at: archive).map(\.usageOrigin.kind).sorted { $0.rawValue < $1.rawValue }
        #expect(stored == [.automation, .direct])
    }

    @MainActor @Test func filtroDeOrigemTiraClasseDosGraficosEMantemTotalNaBarraLateral() {
        let store = UsageStore(settings: AppSettings())
        var automacao = event(.cursor, total: 30)
        automacao.metadata?.usageOrigin = UsageOrigin(automation: "Cursor Automation").stored
        let direto = event(.cursor, total: 70)
        store.events = [automacao, direto]
        #expect(store.activeEvents.count == 2)
        store.setOriginEnabled(.automation, enabled: false)
        #expect(store.activeEvents.map(\.total) == [70])
        let range = Date(timeIntervalSince1970: 1_790_000_000)...Date(timeIntervalSince1970: 1_792_000_000)
        #expect(store.originTotals(range: range)[.automation]?.total == 30)
        store.setOriginEnabled(.automation, enabled: true)
        #expect(store.activeEvents.count == 2)
        // Cores pela regra das series de modelo: classes e detalhes com tons distintos entre si.
        let nomes = ["Uso direto", "Automação", "Automação Cursor", "Proxy", "Proxy + automação"]
        #expect(Set(nomes.map(store.originHex)).count == nomes.count)
    }

    @Test func seriesSimplesEDetalhadasSomamOTotal() {
        var codex = event(.codex, total: 5)
        codex.metadata?.usageOrigin = UsageOrigin(automation: "Codex exec").stored
        var claude = event(.claude, total: 7)
        claude.metadata?.usageOrigin = UsageOrigin(automation: "Claude SDK").stored
        var omp = event(.omp, total: 11)
        omp.metadata?.usageOrigin = UsageOrigin(proxy: "OpenCodex").stored
        let direto = event(.piCLI, total: 13)
        let events = [codex, claude, omp, direto]
        let range = Date(timeIntervalSince1970: 1_790_000_000)...Date(timeIntervalSince1970: 1_792_000_000)
        let tools: Set<ToolID> = [.codex, .claude, .omp, .piCLI]
        let simples = Aggregation.originBuckets(
            events: events, range: range, tools: tools, detailed: false, interval: .days1)
        let detalhado = Aggregation.originBuckets(
            events: events, range: range, tools: tools, detailed: true, interval: .days1)
        #expect(Set(simples.map(\.model)) == ["Uso direto", "Automação", "Proxy"])
        #expect(simples.reduce(0) { $0 + $1.tokens } == 36)
        #expect(detalhado.reduce(0) { $0 + $1.tokens } == 36)
        #expect(Aggregation.originLegendOrder(detalhado)
            == ["Uso direto", "Automação Claude", "Automação Codex", "Proxy OpenCodex"])
        #expect(UsageOrigin(automation: "Cursor Cloud Agent").detailTitle == "Automação Cursor")
        #expect(UsageOrigin.kind(ofSeries: "Proxy + automação") == .proxyAutomation)
        #expect(UsageOrigin.kind(ofSeries: "Proxy OpenCodex") == .proxy)
    }

    @Test func leitorNovoDoCCMirrorAposentaLinhaDoLeitorGenerico() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("tg-ccsubst-\(UUID())")
        let projeto = root.appendingPathComponent("zai/config/projects/p")
        try FileManager.default.createDirectory(at: projeto, withIntermediateDirectories: true)
        defer { do { try FileManager.default.removeItem(at: root) } catch { Issue.record(error) } }
        let linha = #"{"type":"assistant","timestamp":"2026-03-10T02:31:16Z","sessionId":"sessao-1","#
            + #""message":{"id":"msg_1","model":"glm-4.7","usage":{"input_tokens":100,"output_tokens":20}}}"#
        try (linha + "\n").write(to: projeto.appendingPathComponent("s.jsonl"), atomically: true, encoding: .utf8)
        let novo = try #require(try ClaudeLoader.load(tool: .ccMirror, roots: [root]).first)
        // Sem `requestId`: o id da mensagem (como na 0.215 a 0.221); a linha do leitor generico (0.214) sai.
        #expect(novo.sourceEventID == "msg_1")
        #expect(novo.metadata?.supersededSourceEventIDs == ["sessao-1:msg_1"])
        let ativosDepois: ([TokenEvent]) throws -> [[String: String]] = { anteriores in
            let archive = root.appendingPathComponent("usage-\(UUID()).sqlite3")
            try UsageArchive.save(UsageSnapshot(savedAt: Date(), stamps: [:], events: anteriores), at: archive)
            try UsageArchive.save(UsageSnapshot(savedAt: Date(), stamps: [:], events: [novo]), at: archive)
            return try SQLite.query(archive, sql: """
                SELECT total_tokens FROM usage_events WHERE superseded_by IS NULL AND active_generation IS NOT NULL
                """)
        }
        // Linha do leitor generico (0.214) e linha da 0.215 a 0.221: as duas viram uma so.
        var generico = novo
        generico.sourceEventID = "sessao-1:msg_1"
        generico.metadata?.supersededSourceEventIDs = nil
        generico.metadata?.timePrecision = "container"
        let intermediario = novo
        for anteriores in [[generico], [intermediario]] {
            let ativos = try ativosDepois(anteriores)
            #expect(ativos.count == 1)
            #expect(ativos.first?["total_tokens"] == "120")
        }
    }

    @Test func resumoDoGrokEntraNoCarimboEResumoInvalidoViraErro() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("tg-grok-\(UUID())")
        let sessoes = root.appendingPathComponent("sessions")
        let sessao = sessoes.appendingPathComponent("proj/abc")
        try FileManager.default.createDirectory(at: sessao, withIntermediateDirectories: true)
        defer { do { try FileManager.default.removeItem(at: root) } catch { Issue.record(error) } }
        let updates = sessao.appendingPathComponent("updates.jsonl")
        try "\n".write(to: updates, atomically: true, encoding: .utf8)
        // Sem resumo: sessao antiga, nada a marcar.
        #expect(try GrokLoader.sessionRecord(beside: updates).isEmpty)
        let resumo = sessao.appendingPathComponent("summary.json")
        try #"{"session_kind":"headless"}"#.write(to: resumo, atomically: true, encoding: .utf8)
        #expect(try GrokLoader.sessionRecord(beside: updates)["session_kind"] as? String == "headless")
        let carimbos = UsageCache.scanStamps(roots: { $0 == .grok ? [sessoes] : [] }).stamps
        let nomes = Set(carimbos.keys.map { URL(fileURLWithPath: $0).lastPathComponent })
        #expect(nomes.contains("summary.json") && nomes.contains("updates.jsonl"), "\(carimbos.keys)")
        try "nao e json".write(to: resumo, atomically: true, encoding: .utf8)
        #expect(throws: (any Error).self) { try GrokLoader.sessionRecord(beside: updates) }
    }

    @Test func mesmoIdDeMensagemEmSessoesDiferentesECopiaDaMesmaResposta() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("tg-ccsessoes-\(UUID())")
        let projeto = root.appendingPathComponent("zai/config/projects/p")
        try FileManager.default.createDirectory(at: projeto, withIntermediateDirectories: true)
        defer { do { try FileManager.default.removeItem(at: root) } catch { Issue.record(error) } }
        func linha(_ sessao: String, _ saida: Int, _ horario: String) -> String {
            #"{"type":"assistant","timestamp":"\#(horario)","sessionId":"\#(sessao)","#
                + #""message":{"id":"msg_1","model":"m","usage":{"input_tokens":100,"output_tokens":\#(saida)}}}"#
        }
        // Como no Claude, a sessao derivada (fork) carrega a copia da resposta: conta uma vez.
        try [linha("s1", 20, "2026-03-10T02:31:16Z"), linha("s2", 20, "2026-03-10T02:31:16Z")]
            .joined(separator: "\n")
            .write(to: projeto.appendingPathComponent("a.jsonl"), atomically: true, encoding: .utf8)
        let eventos = try ClaudeLoader.load(tool: .ccMirror, roots: [root])
        #expect(eventos.count == 1 && eventos.first?.total == 120)
        // So a identidade antiga da PROPRIA linha (com a sessao dela) e substituida; id puro nunca.
        let dentro = ClaudeLoader.clientIdentity(
            tool: .qcoder, messageID: "m", requestID: nil, legacySession: "s")
        #expect(dentro.id == "m" && dentro.superseded == ["s:m"])
        let comPedido = ClaudeLoader.clientIdentity(tool: .qcoder, messageID: "m", requestID: "r", legacySession: "s")
        #expect(comPedido.id == "r:m" && comPedido.superseded == ["s:m"])
        let semSessao = ClaudeLoader.clientIdentity(tool: .qcoder, messageID: "m", requestID: "r", legacySession: nil)
        #expect(semSessao.id == "r:m" && semSessao.superseded.isEmpty)
        let claude = ClaudeLoader.clientIdentity(tool: .claude, messageID: "m", requestID: "r", legacySession: "s")
        #expect(claude.id == "m" && claude.superseded.isEmpty)
    }

    @Test func clientesNoFormatoDoClaudeContamUmaVezPorPedido() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("tg-ccmirror-\(UUID())")
        let projeto = root.appendingPathComponent("zai/config/projects/p")
        try FileManager.default.createDirectory(at: projeto, withIntermediateDirectories: true)
        defer { do { try FileManager.default.removeItem(at: root) } catch { Issue.record(error) } }
        func linha(_ request: String, _ timestamp: String) -> String {
            #"{"type":"assistant","timestamp":"\#(timestamp)","requestId":"\#(request)","sessionId":"s","#
                + #""message":{"id":"msg_1","model":"glm-5.3","usage":{"input_tokens":100,"output_tokens":20}}}"#
        }
        // Dois blocos do mesmo pedido e um segundo pedido que reaproveita o id da mensagem.
        let texto = [linha("req_a", "2026-09-01T12:00:00Z"), linha("req_a", "2026-09-01T12:00:01Z"),
                     linha("req_b", "2026-09-01T12:05:00Z")].joined(separator: "\n") + "\n"
        try texto.write(to: projeto.appendingPathComponent("s.jsonl"), atomically: true, encoding: .utf8)
        for tool in [ToolID.ccMirror, .qcoder] {
            let events = try ClaudeLoader.load(tool: tool, roots: [root])
            #expect(events.count == 2)
            #expect(events.allSatisfy { $0.tool == tool && $0.total == 120 })
        }
    }
}
