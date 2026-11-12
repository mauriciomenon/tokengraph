import Foundation
import os
import SQLite3
import Testing
@testable import TokenGraphCore

/// Leitura no proprio banco so em WAL: em outro modo a transacao de leitura travaria a ferramenta.
@Test(arguments: ["WAL", "DELETE"])
func leituraNoLugarSoEmWAL(modo: String) throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("tg-wal-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    defer { do { try FileManager.default.removeItem(at: dir) } catch { Issue.record(error) } }
    let banco = dir.appendingPathComponent("fonte.db")
    var handle: OpaquePointer?
    #expect(sqlite3_open(banco.path, &handle) == SQLITE_OK)
    #expect(sqlite3_exec(handle, "PRAGMA journal_mode=\(modo); CREATE TABLE t(a); INSERT INTO t VALUES(1)", nil, nil, nil)
        == SQLITE_OK)
    defer { sqlite3_close(handle) }
    let lido = try SQLite.withSnapshot(of: banco, onlyWAL: true) { session in
        (try SQLite.query(session, sql: "PRAGMA database_list").first?["file"] ?? "",
         try SQLite.query(session, sql: "SELECT a FROM t").first?["a"])
    }
    #expect(lido.1 == "1")
    let noLugar = URL(fileURLWithPath: lido.0).resolvingSymlinksInPath() == banco.resolvingSymlinksInPath()
    #expect(noLugar == (modo == "WAL"))
}

/// Segunda leva da auditoria de memoria e leituras: trabalho repetido sem dado novo e caches sem teto.
extension RefreshTests {
    @Test @MainActor func janelaNovaNaoRepeteAbertura() async {
        let scans = OSAllocatedUnfairLock(initialState: 0)
        var injectedIO = refreshIO()
        injectedIO.stamps = { _ in
            scans.withLock { $0 += 1 }
            return .empty
        }
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        store.refreshIO = injectedIO
        store.startBackgroundRefresh()
        await store.bootstrapTask?.value
        let first = scans.withLock { $0 }
        #expect(first > 0)
        #expect(store.didBootstrap)
        store.startBackgroundRefresh()
        #expect(store.bootstrapTask == nil)
        // A janela nova cai na recarga automatica, que respeita o intervalo desde a abertura.
        await store.runAutoRefresh()
        #expect(scans.withLock { $0 } == first)
        await store.runAutoRefresh(now: Date().addingTimeInterval(2 * 3600))
        #expect(scans.withLock { $0 } > first)
    }

    @Test @MainActor func aberturaComFalhaNaCargaTentaDeNovo() async {
        enum Falha: Error { case leitura }
        var injectedIO = refreshIO()
        injectedIO.loadCache = { throw Falha.leitura }
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        store.refreshIO = injectedIO
        store.startBackgroundRefresh()
        await store.bootstrapTask?.value
        #expect(!store.didBootstrap)
    }

    @Test @MainActor func acaoComPeriodoAgrupaPreferenciasESaiDoLote() {
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        let from = Date(timeIntervalSince1970: 1_000_000)
        let to = Date(timeIntervalSince1970: 2_000_000)
        store.perform {
            store.preset = .custom
            store.customFrom = from
            store.customTo = to
            store.batchSettings { store.settings.toolVisibleCount = 7 }
            #expect(store.settingsBatchDepth == 1)
        }
        #expect(store.settingsBatchDepth == 0)
        #expect(store.settings.periodPreset == .custom)
        #expect(store.settings.customPeriodFrom == from)
        #expect(store.settings.customPeriodTo == to)
        #expect(store.settings.toolVisibleCount == 7)
    }

    @Test func cacheDoClaudeGuardaEventoSemBrutoComOrigemCalculada() {
        var metadata = UsageMetadata()
        metadata.rawUsageJSON = #"{"recordMetadata":{"entrypoint":"sdk-ts"}}"#
        metadata.sourceUsageJSON = metadata.rawUsageJSON
        metadata.sessionID = "s1"
        let event = TokenEvent(
            date: Date(timeIntervalSince1970: 1_790_000_000), tool: .claude, model: "m",
            input: 10, output: 2, total: 12, sourceEventID: "r:m", metadata: metadata)
        let slim = ClaudeResponseCopies.slim(event)
        #expect(slim.metadata?.rawUsageJSON == nil)
        #expect(slim.metadata?.sourceUsageJSON == nil)
        #expect(slim.metadata?.sessionID == "s1")
        #expect(slim.metadata?.usageOrigin == UsageOrigin.classify(event).stored)
        #expect(slim.metadata?.usageOrigin != nil)
        #expect(UsageOrigin.classify(slim).stored == nil)
    }

    @Test func cacheDoClaudeSoConfirmaFerramentaAceita() {
        let event = TokenEvent(date: Date(timeIntervalSince1970: 1), tool: .claude, input: 1, output: 1, total: 2)
        let entry: ClaudeResponseCopies.Entry = (ClaudeResponseCopies.Signature([]), event)
        var state = ClaudeResponseCopies.State()
        state.committed = ["claude|velha": entry, "qcoder|q": entry]
        state.pending = ["claude": ["claude|nova": entry], "ccmirror": ["ccmirror|m": entry]]
        // ccmirror falhou: os eventos novos dele foram descartados e nao podem virar acerto.
        state.commit(excluding: ["ccmirror"], archive: 7)
        #expect(Set(state.committed.keys) == ["claude|nova", "qcoder|q"])
        #expect(state.pending.isEmpty)
        // Mesmo banco: sobras pendentes saem, acertos ficam.
        state.pending = ["claude": ["claude|sobra": entry]]
        state.begin(archive: 7)
        #expect(state.pending.isEmpty)
        #expect(state.committed.count == 2)
        // Banco trocado (inode novo) ou sumido: nenhum acerto sobrevive.
        state.begin(archive: 8)
        #expect(state.committed.isEmpty)
        state.committed = ["claude|x": entry]
        state.begin(archive: nil)
        #expect(state.committed.isEmpty)
    }

    /// Procura de fontes: roda sozinha na primeira abertura, grava o progresso, retoma a incompleta,
    /// respeita o intervalo depois de completa e mostra o aviso so na primeira procura.
    @Test @MainActor func procuraDeFontesRetomaGravaERespeitaIntervalo() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("tg-procura-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("procura.json")
        let passes = OSAllocatedUnfairLock(initialState: 0)
        // Duas passadas para completar: a primeira para no meio, a segunda termina.
        typealias Scan = @Sendable (UsageDeepScan.Progress?, UsageDeepScan.Limits) throws -> UsageDeepScan.Progress
        let scan: Scan = { previous, _ in
            let pass = passes.withLock { $0 += 1; return $0 }
            var next = previous.flatMap { $0.isComplete ? nil : $0 } ?? UsageDeepScan.Progress(startedAt: Date())
            if previous?.isComplete == true { next.previousFinishedAt = previous?.finishedAt }
            next.findings.append(.init(path: "/fonte/\(pass)", tool: .codex))
            if pass % 2 == 0 { next.finishedAt = Date() }
            return next
        }
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        store.discoveryURL = url
        store.discoveryScan = scan
        await store.startDiscoveryIfDue()
        #expect(store.isDeepScanning)
        #expect(store.showsDiscoveryCard)
        await store.discoveryTask?.value
        #expect(passes.withLock { $0 } == 2)
        #expect(store.discovery?.isComplete == true)
        #expect(store.deepScanFindings.count == 2)
        #expect(!store.showsDiscoveryCard)
        // Gravada: outra abertura le o progresso e, completa e recente, nao procura de novo.
        UsageStore.waitForDiscoveryWrites()
        let reopened = UsageStore(settings: AppSettings(), installedTools: [])
        reopened.discoveryURL = url
        reopened.discoveryScan = scan
        await reopened.startDiscoveryIfDue()
        #expect(reopened.discoveryTask == nil)
        #expect(reopened.deepScanFindings.count == 2)
        // Vencido o intervalo, procura de novo sem o aviso da primeira vez.
        await reopened.startDiscoveryIfDue(now: Date().addingTimeInterval(UsageStore.discoveryInterval + 60))
        #expect(!reopened.showsDiscoveryCard)
        await reopened.discoveryTask?.value
        #expect(passes.withLock { $0 } == 4)
    }

    /// Erro numa passada nao encerra a procura: conta a falha, espera e tenta de novo; o sucesso zera.
    @Test @MainActor func erroNaPassadaTentaDeNovoComEspera() async {
        let calls = OSAllocatedUnfairLock(initialState: 0)
        struct Falha: Error {}
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        store.discoveryRetryScale = 0.0001
        store.discoveryScan = { previous, _ in
            let call = calls.withLock { $0 += 1; return $0 }
            if call == 1 { throw Falha() }
            var next = previous ?? UsageDeepScan.Progress(startedAt: Date())
            next.finishedAt = Date()
            return next
        }
        store.runDiscovery(limits: .automatic)
        await store.discoveryTask?.value
        #expect(calls.withLock { $0 } == 2)
        #expect(store.discovery?.isComplete == true)
        #expect(store.discovery?.failures == 0)
        #expect(store.discovery?.nextAttemptAt == nil)
    }

    /// Pedido do usuario durante a espera de 1 minuto: a espera acaba e a procura roda na hora; a tarefa
    /// substituida nao mexe no estado da nova.
    @Test @MainActor func pedidoDuranteAEsperaProcuraNaHora() async throws {
        let calls = OSAllocatedUnfairLock(initialState: 0)
        struct Falha: Error {}
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        store.discoveryScan = { previous, _ in
            let call = calls.withLock { $0 += 1; return $0 }
            if call == 1 { throw Falha() }
            var next = previous ?? UsageDeepScan.Progress(startedAt: Date())
            next.finishedAt = Date()
            return next
        }
        store.runDiscovery(limits: .automatic)
        for _ in 0..<100 where !store.discoveryWaiting { try await Task.sleep(for: .milliseconds(10)) }
        #expect(store.discoveryWaiting)
        #expect(!store.isDeepScanning)
        let clock = ContinuousClock.now
        store.runDiscovery()
        await store.discoveryTask?.value
        #expect(ContinuousClock.now - clock < .seconds(5))
        #expect(store.discovery?.isComplete == true)
        #expect(!store.discoveryWaiting && !store.isDeepScanning && store.discoveryTask == nil)
    }

    /// Parar interrompe a procura sem perder o que ja foi gravado; ocultar o aviso persiste.
    @Test @MainActor func pararEOcultarAProcura() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("tg-procura-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("procura.json")
        let gate = DispatchSemaphore(value: 0)
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        store.discoveryURL = url
        store.discoveryScan = { previous, _ in
            // Primeira passada grava progresso; a segunda espera ate ser cancelada.
            if previous != nil {
                _ = gate.wait(timeout: .now() + 5)
                try Task.checkCancellation()
            }
            var next = previous ?? UsageDeepScan.Progress(startedAt: Date())
            next.findings.append(.init(path: "/fonte/\(next.findings.count)", tool: nil))
            return next
        }
        store.runDiscovery(limits: .automatic)
        store.dismissDiscoveryCard()
        #expect(!store.showsDiscoveryCard)
        try await Task.sleep(for: .milliseconds(200))
        store.stopDiscovery()
        gate.signal()
        await store.discoveryTask?.value
        #expect(!store.isDeepScanning)
        UsageStore.waitForDiscoveryWrites()
        let saved = UsageStore.readDiscovery(url)
        // O aviso de edicao manual vai no topo e nao atrapalha a leitura.
        #expect(try String(decoding: Data(contentsOf: url), as: UTF8.self).hasPrefix("{\"_aviso\":"))
        #expect(saved?.findings.count == 1)
        #expect(saved?.isComplete == false)
        #expect(saved?.cardDismissed == true)
    }

    /// Snapshot solto: so com estados e igual ao banco; o indice do Codex nao vira "invalido" por isso.
    @Test func snapshotSoltaEventosSoQuandoPode() {
        var snapshot = UsageSnapshot(savedAt: Date(), stamps: [:], events: [event(.codex)])
        snapshot.fileRanges = ["/a.jsonl": 0..<1]
        snapshot.releaseEvents()
        #expect(!snapshot.eventsReleased)  // sem estados e sem corresponder ao banco
        snapshot.statuses = []
        snapshot.matchesArchive = true
        snapshot.releaseEvents()
        #expect(snapshot.eventsReleased && snapshot.events.isEmpty)
        #expect(snapshot.hasValidFileRanges)
    }

    /// Recarga que precisa reler alguma ferramenta rele o snapshot do banco antes; se a releitura falhar, a
    /// recarga e cancelada (nada de reler todas as fontes nem gravar snapshot vazio).
    @Test func snapshotSoltoVoltaDoBancoOuARecargaEsperar() {
        var released = UsageSnapshot(savedAt: Date(), stamps: [:], events: [event(.claude)])
        released.statuses = []
        released.matchesArchive = true
        released.releaseEvents()
        let loads = OSAllocatedUnfairLock(initialState: 0)
        let saves = OSAllocatedUnfairLock(initialState: 0)
        var io = refreshIO()
        io.save = { _ in saves.withLock { $0 += 1 } }
        io.loadCache = {
            loads.withLock { $0 += 1 }
            var full = UsageSnapshot(savedAt: Date(), stamps: [:], events: [self.event(.claude)])
            full.matchesArchive = true
            return full
        }
        let outcome = UsageRefresh.run(previous: released, stamps: [:], force: true, refreshRemote: false, io: io)
        #expect(loads.withLock { $0 } == 1)
        #expect(!outcome.cancelled && outcome.persisted)
        #expect(saves.withLock { $0 } == 1)
        struct Falha: Error {}
        io.loadCache = { throw Falha() }
        let falhou = UsageRefresh.run(previous: released, stamps: [:], force: true, refreshRemote: false, io: io)
        #expect(!falhou.persisted && falhou.cacheError != nil)
        #expect(saves.withLock { $0 } == 1)
        // Gravacao direta de snapshot solto e recusada.
        let direta = UsageRefresh.persist(released, fromCache: true, diagnostics: [], storage: io)
        #expect(direta.cancelled && !direta.persisted)
        #expect(saves.withLock { $0 } == 1)
    }

    @Test @MainActor func cacheDeAgregacaoTemTetoEConservaFiltros() {
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        _ = store.memoized("activeEvents") { [TokenEvent]() }
        for index in 0..<(UsageStore.memoLimit * 2) {
            _ = store.memoized("export|\(index)") { index }
        }
        #expect(store.memo.count <= UsageStore.memoLimit)
        #expect(store.memo["activeEvents"] != nil)
        #expect(store.memoized("export|0") { -1 } == -1)
    }
}
