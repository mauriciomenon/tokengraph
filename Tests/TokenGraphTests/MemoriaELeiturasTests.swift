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
