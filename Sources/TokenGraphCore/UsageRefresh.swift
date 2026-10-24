import Foundation

struct UsageRefreshIO: Sendable {
    var loadCache: @Sendable () throws -> UsageSnapshot? = { try UsageCache.loadChecked() }
    /// Stamps cobrem as raizes canonicas mais as customizadas: mudanca em
    /// pasta adicionada pelo usuario precisa invalidar o cache.
    var stamps: @Sendable ([ToolID: [URL]]) throws -> UsageCache.StampScan = { custom in
        UsageCache.scanStamps(roots: { tool in
            UsageSources.stampRoots(for: tool, custom: custom[tool] ?? [])
        })
    }
    var save: @Sendable (UsageSnapshot) throws -> Void = { try UsageCache.save($0) }
    var size: @Sendable () -> Int64 = { UsageCache.sizeOnDisk() }
    var history: (@Sendable (UsageSnapshot) throws -> [TokenEvent])?
    var reconciliationHistory: (@Sendable () throws -> [TokenEvent])?
    /// Inode do banco: o cache de respostas do Claude so vale para o mesmo arquivo. Sem ele, nao ha acerto.
    var archiveIdentity: (@Sendable () -> UInt64?)?
    /// Identidade do banco registrada pela ultima gravacao, logo apos o commit e sob o lock.
    var writtenArchiveIdentity: (@Sendable () -> UInt64?)?
    /// O app solta os eventos do snapshot entre recargas (o banco e o historico das telas tem tudo).
    var releasesSnapshotEvents = false
    var archiveWarnings: (@Sendable () throws -> [String])?
    /// Variacoes suspeitas de total apontadas pela auditoria do banco (nao sao falha de leitura).
    var auditAlerts: (@Sendable () throws -> [String])?
    /// Dados das telas lidos antes do snapshot completo (eventos exibidos e estados das
    /// ferramentas): a abertura mostra o historico sem esperar a carga inteira.
    var earlyDisplay: (@Sendable () -> (events: [TokenEvent], statuses: [ToolStatus], savedAt: Date)?)?
    /// O banco tomou este snapshot como o conjunto ativo (a gravacao mais recente)? Sem isso o app
    /// supoe que sim.
    var saveApplied: (@Sendable (UsageSnapshot) -> Bool)?
    var loadHistorical:
        (
            @Sendable (ToolID, UsageSnapshot?, [String: FileStamp], Bool, [URL], [TokenEvent]) ->
                UsageLoadResult
        )?
    /// Raizes extras por ferramenta definidas na janela de ferramentas.
    var customRoots: [ToolID: [URL]] = [:]
    var load:
        @Sendable (ToolID, UsageSnapshot?, [String: FileStamp], Bool, [URL])
            -> UsageLoadResult = {
                UsageLoaders.load($0, previous: $1, stamps: $2, force: $3, customRoots: $4)
            }
    /// Suspensao opcional no inicio de cada passada: deixa o teste colocar uma
    /// recarga "em andamento" de forma deterministica, sem depender de corrida.
    var beforeRun: (@Sendable () async -> Void)?
}

struct RefreshOutcome: Sendable {
    var snapshot: UsageSnapshot
    var fromCache: Bool
    var cacheError: String?
    var auditAlerts: [String] = []
    var cancelled = false
    var persisted = true
    var displayEvents: [TokenEvent]?
    var displayStatuses: [ToolStatus]?
}

enum UsageRefresh {
    /// Ferramentas cujos leitores reconciliam com o historico ja gravado no banco.
    static let reconciledTools: Set<ToolID> = [
        .dsh, .copilot, .opencode, .qwen, .hermes, .zcode, .devin, .minimax, .codewhale
    ]

    static func run(
        previous: UsageSnapshot?, stamps: [String: FileStamp], failedTools: Set<ToolID> = [],
        force: Bool,
        refreshRemote: Bool, retrySave: Bool = false,
        now: Date = Date(), io storage: UsageRefreshIO
    ) -> RefreshOutcome {
        let archive = storage.archiveIdentity?()
        ClaudeResponseCopies.begin(archive: archive)
        let outcome = pass(
            previous: previous, stamps: stamps, failedTools: failedTools, force: force,
            refreshRemote: refreshRemote, retrySave: retrySave, now: now, io: storage, archive: archive)
        // Os leitores deixam pendente o cache do Claude (eventos sem o JSON bruto): so vale depois de
        // uma gravacao aplicada no banco; sem ela (falha, cancelamento, outra instancia) sai. Banco trocado
        // durante a passada tambem invalida o que ja estava confirmado. A gravacao conferiu a identidade
        // dentro da transacao e registrou a resultante sob o mesmo lock (`writtenArchiveIdentity`).
        if outcome.persisted, !outcome.cancelled, outcome.snapshot.matchesArchive,
           let written = storage.writtenArchiveIdentity?() {
            ClaudeResponseCopies.commit(excluding: Set(outcome.snapshot.failedTools), archive: written)
        } else if storage.archiveIdentity?() != archive {
            ClaudeResponseCopies.forgetAll()
        } else {
            ClaudeResponseCopies.discardPending()
        }
        return outcome
    }

    private static func pass(
        previous: UsageSnapshot?, stamps: [String: FileStamp], failedTools: Set<ToolID>, force: Bool,
        refreshRemote: Bool, retrySave: Bool, now: Date, io storage: UsageRefreshIO, archive: UInt64?
    ) -> RefreshOutcome {
        let cancelled = RefreshOutcome(
            snapshot: previous ?? UsageSnapshot(savedAt: now, stamps: [:], events: []),
            fromCache: true, cancelled: true)
        guard !Task.isCancelled else { return cancelled }
        let (prepared, diagnostics) = prepareCache(previous)
        let invalidIndex = !diagnostics.isEmpty
        if invalidIndex { AppLog.refresh.notice("\(diagnostics[0], privacy: .public)") }
        // failedTools da varredura atual: atalho integral so sem falha de carimbo.
        if !force, !refreshRemote, !invalidIndex, failedTools.isEmpty, let cache = prepared, cache.fileRanges != nil,
            UsageCache.canReuse(cache, stamps: stamps) {
            var reused = cache
            if reused.statuses == nil { reused.statuses = UsageStore.makeStatuses(from: reused.events) }
            if retrySave { return persist(reused, fromCache: true, diagnostics: [], storage: storage) }
            return RefreshOutcome(snapshot: reused, fromCache: true)
        }
        // Snapshot com os eventos soltos: alguma ferramenta vai ser relida, entao o snapshot volta do banco
        // (~8 s; o reaproveitamento por ferramenta e o do Codex precisam dos eventos). Sem conseguir, a recarga
        // e cancelada e tenta de novo na proxima: reler as fontes inteiras levaria minutos (Codex ~12 min).
        var cache = prepared
        if let released = prepared, released.eventsReleased {
            guard let reloaded = reloadReleased(storage) else {
                return RefreshOutcome(
                    snapshot: released, fromCache: true,
                    cacheError: "Os dados novos não foram lidos agora: o histórico salvo não abriu. "
                        + "A próxima atualização tenta de novo.",
                    persisted: false)
            }
            cache = reloaded
        }
        let clock = SuspendingClock()
        // O historico para reconciliar custa ~2 s (41 mil eventos com metadata): so e lido
        // quando uma ferramenta que reconcilia com ele vai ser recarregada de fato.
        let history = ReconciliationHistory(read: storage.reconciliationHistory)
        var refresh = RefreshState(
            cache: cache, stamps: stamps, now: now, diagnostics: diagnostics, failedTools: failedTools)
        refresh.events.reserveCapacity(cache?.events.count ?? 0)
        for tool in ToolID.allCases {
            guard !Task.isCancelled else { return cancelled }
            let toolStart = clock.now
            // Pool por ferramenta: a recarga roda num so trecho sincrono, e o lixo do Foundation (JSON dos
            // leitores) so sairia no fim dela, somando o de todas as ferramentas no pico.
            autoreleasepool {
                refresh.load(
                    tool,
                    policy: RefreshPolicy(
                        force: force, refreshRemote: refreshRemote, invalidIndex: invalidIndex),
                    storage: storage, historical: { history.events() })
            }
            if toolStart.duration(to: clock.now) >= .milliseconds(100) {
                AppLog.refresh.notice(
                    "fases: \(tool.rawValue, privacy: .public) \(seconds(since: toolStart, clock: clock), privacy: .public)s")
            }
            // Sem o historico os leitores restantes so produziriam resultado que sera descartado.
            if history.failure != nil { break }
        }
        guard !Task.isCancelled else { return cancelled }
        switch history.failure {
        case .cancelled: return cancelled
        case .failed(let error):
            let message = "Falha ao ler historico para reconciliar fontes: \(error.localizedDescription)"
            AppLog.refresh.error("\(message, privacy: .public)")
            return RefreshOutcome(
                snapshot: previous ?? UsageSnapshot(savedAt: now, stamps: [:], events: []),
                fromCache: true, cacheError: message, persisted: false)
        case nil: break
        }
        history.release()  // ~41 mil eventos com metadata: nao ficam na memoria durante a gravacao
        // Banco trocado durante a leitura (outra instancia, backup restaurado): os acertos do cache do Claude
        // vieram sem o JSON bruto e o banco novo pode nao ter a evidencia. A gravacao confere a identidade
        // dentro da transacao e desiste (cancelada); `run` esquece o cache e a proxima recarga le tudo.
        refresh.expectedArchive = archive
        let finishStart = clock.now
        let outcome = autoreleasepool { refresh.finish(storage: storage) }
        AppLog.refresh.notice(
            "fases: finalizar (reconciliar, gravar, ler telas) \(seconds(since: finishStart, clock: clock), privacy: .public)s")
        return outcome
    }

    /// Leitura unica e sob demanda do historico das ferramentas que reconciliam. Falha
    /// nao interrompe a passada no meio: fica registrada e a recarga inteira devolve o
    /// cache anterior sem gravar (os leitores recebem lista vazia ate la).
    private final class ReconciliationHistory {
        enum Failure { case cancelled, failed(Error) }
        private let read: (@Sendable () throws -> [TokenEvent])?
        private var loaded: [TokenEvent]?
        private(set) var failure: Failure?

        init(read: (@Sendable () throws -> [TokenEvent])?) { self.read = read }

        func release() { loaded = nil }

        func events() -> [TokenEvent] {
            if let loaded { return loaded }
            guard failure == nil else { return [] }
            let start = SuspendingClock.now
            do {
                loaded = try read?() ?? []
                AppLog.refresh.notice("fases: historico para reconciliar \(start.duration(to: .now), privacy: .public)")
                return loaded ?? []
            } catch is CancellationError {
                failure = .cancelled
            } catch {
                failure = .failed(error)
            }
            return []
        }
    }

    private static func seconds(since start: SuspendingClock.Instant, clock: SuspendingClock) -> String {
        let parts = start.duration(to: clock.now).components
        return String(format: "%.1f", Double(parts.seconds) + Double(parts.attoseconds) / 1e18)
    }

    private static func reloadReleased(_ storage: UsageRefreshIO) -> UsageSnapshot? {
        do {
            let start = SuspendingClock.now
            let loaded = try storage.loadCache()
            AppLog.refresh.notice("snapshot relido do banco em \(start.duration(to: .now), privacy: .public)")
            return prepareCache(loaded).0
        } catch {
            AppLog.refresh.error("snapshot nao relido; recarga adiada: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    private static func prepareCache(_ previous: UsageSnapshot?) -> (UsageSnapshot?, [String]) {
        var cache = previous
        var diagnostics: [String] = []
        if let previous, previous.version != UsageSnapshot.currentVersion {
            cache?.fileRanges = nil
        }
        if let previous, !previous.hasValidFileRanges {
            cache?.fileRanges = nil
            diagnostics.append("Indice de arquivos do cache invalido; Codex sera relido.")
        }
        return (cache, diagnostics)
    }

    /// `consuming`: quem chama entrega o snapshot e o vetor de eventos fica com dono unico, entao tirar o
    /// JSON bruto abaixo nao copia as centenas de milhares de eventos.
    static func persist(
        _ snapshot: consuming UsageSnapshot, fromCache: Bool, diagnostics: [String], storage: UsageRefreshIO
    ) -> RefreshOutcome {
        // Snapshot com os eventos soltos nunca e gravado: o banco ficaria sem o conjunto ativo.
        guard !Task.isCancelled, !snapshot.eventsReleased else {
            return RefreshOutcome(snapshot: snapshot, fromCache: true, cancelled: true, persisted: false)
        }
        var diagnostics = diagnostics
        var persisted = true
        do { try storage.save(snapshot) } catch is CancellationError {
            return RefreshOutcome(snapshot: snapshot, fromCache: true, cancelled: true, persisted: false)
        } catch let error as UsageCache.BackupFailure {
            AppLog.cache.error("\(error.localizedDescription, privacy: .public)")
            diagnostics.append(error.localizedDescription)
        } catch {
            persisted = false
            AppLog.cache.error("falha ao gravar cache: \(error.localizedDescription, privacy: .public)")
            diagnostics.append("Falha ao gravar cache: \(error.localizedDescription)")
        }
        // Gravado: o JSON bruto ja esta no banco e sai da memoria. Sem gravar, o
        // snapshot fica completo para a proxima tentativa nao perder evidencia.
        // Gravacao que o banco nao tomou como a mais recente (relogio voltou, outra instancia) nao
        // aposentou as copias do Codex nem virou o conjunto ativo: o snapshot guarda os ids e a
        // evidencia ate uma gravacao valer de fato.
        let applied = persisted && (storage.saveApplied?(snapshot) ?? true)
        var kept = consume snapshot
        kept.archivedSpans = []
        kept.expectedArchive = nil  // a nova tentativa de gravar vale para o banco que estiver no lugar
        if persisted { kept.replayedCodexIDs = [] }  // pendentes ficam no proprio banco (`usage_replayed_ids`)
        kept.matchesArchive = applied
        if applied {
            // So os eventos com bruto sao tocados para escrita (os reaproveitados ja vem sem ele).
            for index in kept.events.indices where kept.events[index].hasRawEvidence {
                kept.events[index].dropRawEvidence()
            }
        }
        return RefreshOutcome(
            snapshot: kept, fromCache: fromCache,
            cacheError: diagnostics.isEmpty ? nil : diagnostics.joined(separator: "\n"),
            persisted: persisted
        )
    }
}
struct RefreshPolicy {
    let force: Bool
    let refreshRemote: Bool
    let invalidIndex: Bool
}

struct RefreshState {
    let cache: UsageSnapshot?
    let stamps: [String: FileStamp]
    let now: Date
    /// Ferramentas cujo passe de stamps falhou (pasta ilegivel): os dados delas
    /// sao preservados e a recarga das outras segue normalmente.
    var failedTools: Set<ToolID> = []
    var diagnostics: [String]
    var spans: [ToolID: [Range<Int>]]
    var oldStatuses: [ToolStatus]
    var events: [TokenEvent] = []
    var statuses: [ToolStatus] = []
    var ranges: [String: Range<Int>] = [:]
    var codexModernFiles: Set<String> = []
    var indexedCodex = false
    var failed: [String] = []
    /// Trechos copiados intactos de um cache igual ao banco (gravacao incremental).
    var archivedSpans: [UsageSnapshot.ArchivedSpan] = []
    var expectedArchive: UInt64?
    /// Assinaturas por linha do Devin: do cache quando ele nao recarrega, do carregador quando recarrega.
    var devinRows: [String: String]?
    var replayedCodexIDs: [String] = []
    var acceptedStamps: [String: FileStamp]

    init(
        cache: UsageSnapshot?, stamps: [String: FileStamp], now: Date, diagnostics: [String],
        failedTools: Set<ToolID> = []
    ) {
        self.cache = cache
        self.stamps = stamps
        self.now = now
        self.diagnostics = diagnostics
        self.failedTools = failedTools
        self.oldStatuses = cache?.statuses ?? UsageStore.makeStatuses(from: cache?.events ?? [])
        // Ids de copia do pai ainda nao aposentados no banco continuam pendentes.
        self.replayedCodexIDs = cache?.replayedCodexIDs ?? []
        self.acceptedStamps = stamps
        // Apenas intervalos: nao duplicar os eventos em vetores por ferramenta.
        var spans: [ToolID: [Range<Int>]] = [:]
        if let cache {
            var start = 0
            while start < cache.events.count {
                let tool = cache.events[start].tool
                var end = start + 1
                while end < cache.events.count, cache.events[end].tool == tool { end += 1 }
                spans[tool, default: []].append(start..<end)
                start = end
            }
        }
        self.spans = spans
    }

    mutating func load(
        _ tool: ToolID, policy: RefreshPolicy, storage: UsageRefreshIO, historical: () -> [TokenEvent]
    ) {
        let force = policy.force
        let refreshRemote = policy.refreshRemote
        let invalidIndex = policy.invalidIndex
        let oldStatus = oldStatuses.first { $0.tool == tool }
        // Cursor: sem pedido de dados remotos (Atualizar dados, Reler todas as
        // fontes) os eventos do Cursor sao preservados: recarga forcada local
        // (Procurar ferramentas, origem adicionada ou removida) e a atualizacao
        // automatica nao vao a rede. So o primeiro carregamento (sem cache) busca sozinho.
        if tool == .cursor, !refreshRemote, cache != nil {
            let status = oldStatus ?? ToolStatus(tool: tool, available: true, eventCount: 0)
            preserveEvents(tool, offset: events.count)
            preserveStamps(tool, customRoots: storage.customRoots[tool] ?? [])
            statuses.append(status)
            return
        }
        if failedTools.contains(tool) {
            var status = oldStatus ?? ToolStatus(tool: tool, available: false, eventCount: 0)
            preserveEvents(tool, offset: events.count)
            failed.append(tool.rawValue)
            preserveStamps(tool, customRoots: storage.customRoots[tool] ?? [])
            status.warning = "Origem com falha no passe de arquivos: dados anteriores preservados."
            statuses.append(status)
            return
        }
        let toolForce =
            force || (tool == .cursor && refreshRemote)
            || (tool == .codex
                && (invalidIndex || cache?.fileRanges == nil
                    || cache?.failedTools.contains(ToolID.codex.rawValue) == true
                    || cache?.codexReaderVersion != CodexLoader.readerVersion))
        let reuse =
            !toolForce
            && cache.map {
                UsageCache.canReuseTool(
                    tool, snapshot: $0, stamps: stamps, now: now, customRoots: storage.customRoots[tool] ?? []
                )
            } == true && oldStatus != nil
        let loaded: UsageLoadResult?
        if reuse {
            loaded = nil
        } else if let loader = storage.loadHistorical {
            loaded = loader(tool, cache, stamps, toolForce, storage.customRoots[tool] ?? [], UsageRefresh.reconciledTools.contains(tool) ? historical() : [])
        } else {
            loaded = storage.load(tool, cache, stamps, toolForce, storage.customRoots[tool] ?? [])
        }
        applyLoadedEvents(loaded, oldStatus: oldStatus, tool: tool, reuse: reuse, storage: storage)
    }
}
