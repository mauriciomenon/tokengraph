import Foundation
import Testing
@testable import TokenGraphCore

/// Sonda opt-in (TG_LOADER_BASELINE=<ferramenta>): grava a saida do carregador
/// real em .build/baseline-<ferramenta>.json na primeira execucao e, nas
/// seguintes, exige saida identica evento a evento. Prova que uma otimizacao
/// do carregador nao mudou nada nos dados reais.
/// Sonda opt-in (TG_DEVIN_INCREMENTAL=1): no banco real do Devin, a leitura
/// incremental (com o cache da completa) tem de dar o mesmo resultado, mais rapido.
/// O Devin grava enquanto a sonda roda: para comparar sem corrida, TG_DEVIN_DB aponta para uma copia
/// consistente (`sqlite3 sessions.db ".backup copia.db"`).
@Test(.enabled(if: ProcessInfo.processInfo.environment["TG_DEVIN_INCREMENTAL"] == "1"))
func realDevinIncremental() throws {
    let historical = try UsageArchive.events(
        at: AppPaths.archiveFile, tools: UsageRefresh.reconciledTools)
    let database = ProcessInfo.processInfo.environment["TG_DEVIN_DB"].map { URL(fileURLWithPath: $0) }
        ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".local/share/devin/cli/sessions.db")
    var clock = ContinuousClock.now
    let full = try DevinLoader.loadIncremental(database: database, historicalEvents: historical, previous: nil)
    let fullTime = ContinuousClock.now - clock
    func slim(_ events: [TokenEvent]) -> [TokenEvent] {
        events.map { event in
            var copy = event
            copy.dropRawEvidence()
            return copy
        }
    }
    var cache = UsageSnapshot(savedAt: Date(), stamps: [:], events: slim(full.events))
    cache.devinRows = full.rows
    clock = ContinuousClock.now
    let fast = try DevinLoader.loadIncremental(database: database, historicalEvents: historical, previous: cache)
    let fastTime = ContinuousClock.now - clock
    let same = slim(fast.events) == slim(full.events) && fast.detail == full.detail
        && DevinLoader.withoutMarks(fast.rows) == DevinLoader.withoutMarks(full.rows)
    let marks = DevinLoader.SourceState(full.rows)
        .map { "sessoes=\($0.sessions.count) maxRow=\($0.maxRowID)" } ?? "sem marcas"
    // O caminho incremental preserva a hora da leitura completa; a leitura completa a renova.
    let usouDelta = DevinLoader.SourceState(fast.rows)?.fullAt == DevinLoader.SourceState(full.rows)?.fullAt
    print(
        "DEVININC|completo=\(fullTime)|incremental=\(fastTime)|eventos=\(full.events.count)"
            + "|linhas=\(full.rows.count)|\(marks)|usouDelta=\(usouDelta)|identico=\(same)")
    #expect(same)
}

/// Sonda opt-in (TG_AGY_MODELS=1): modelos que o leitor do Agy produz nos transcripts reais e as identidades
/// (fingerprints) das linhas antigas com modelo errado que ele manda aposentar, gravadas em
/// .build/agy_fingerprints.txt para conferir contra o banco.
@Test(.enabled(if: ProcessInfo.processInfo.environment["TG_AGY_MODELS"] == "1"))
func realAgyModels() throws {
    let loaded = try AntigravityCLILoader.load()
    var porModelo: [String: Int] = [:]
    for event in loaded.events { porModelo[event.model, default: 0] += 1 }
    let aposentar = loaded.events.flatMap { $0.metadata?.supersededLegacyFingerprints ?? [] }
    print("AGYMODELOS|eventos=\(loaded.events.count)|aposentar=\(aposentar.count)|modelos=\(porModelo)")
    let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().appendingPathComponent(".build/agy_fingerprints.txt")
    try aposentar.joined(separator: "\n").write(to: file, atomically: true, encoding: .utf8)
}

/// Sonda opt-in (TG_CODEX_REPLAY=1): relê o Codex real e compara com o banco: quanto
/// a copia do historico do pai inflava, e se sobra evento enorme.
@Test(.enabled(if: ProcessInfo.processInfo.environment["TG_CODEX_REPLAY"] == "1"))
func realCodexReplay() throws {
    let start = ContinuousClock.now
    let loaded = try CodexLoader.load(previous: nil, stamps: [:], force: true, roots: ToolID.codex.sessionRoots)
    let total = loaded.events.reduce(0) { $0 + $1.total }
    let biggest = loaded.events.map(\.total).max() ?? 0
    let over2M = loaded.events.filter { $0.total > 2_000_000 }
    print("CODEXREPLAY|tempo=\(ContinuousClock.now - start)|eventos=\(loaded.events.count)|total=\(total)|maior=\(biggest)|acima2M=\(over2M.count)|descartados=\(loaded.replayedIDs.count)")
    for event in over2M.prefix(5) {
        print("CODEXREPLAY|grande|\(event.total)|\(event.sourceEventID ?? "-")|\(event.metadata?.sourcePath ?? "-")")
    }
    fflush(stdout)
}

@Test(.enabled(if: ProcessInfo.processInfo.environment["TG_LOADER_BASELINE"] != nil))
func realLoaderBaseline() throws {
    let name = try #require(ProcessInfo.processInfo.environment["TG_LOADER_BASELINE"])
    let tool = try #require(ToolID(rawValue: name))
    let historical = try UsageArchive.events(
        at: AppPaths.archiveFile, tools: UsageRefresh.reconciledTools)
    let start = ContinuousClock.now
    let result = UsageLoaders.load(tool, historicalEvents: historical)
    print("BASELINE|\(name)|\(ContinuousClock.now - start)|\(result.events.count) eventos|aviso=\(result.status.warning ?? "-")")
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    let current = try encoder.encode(result.events)
    let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().appendingPathComponent(".build/baseline-\(name).json")
    if FileManager.default.fileExists(atPath: file.path) {
        let saved = try Data(contentsOf: file)
        let same = saved == current
        print("BASELINE|identico=\(same)")
        #expect(same)
    } else {
        try current.write(to: file)
        print("BASELINE|referencia gravada em \(file.path)")
    }
}
