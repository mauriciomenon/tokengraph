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
    static let reconciledTools: Set<ToolID> = [.dsh, .copilot, .opencode, .qwen, .hermes, .zcode, .devin, .minimax]

    static func run(
        previous: UsageSnapshot?, stamps: [String: FileStamp], failedTools: Set<ToolID> = [],
        force: Bool,
        refreshRemote: Bool, retrySave: Bool = false,
        now: Date = Date(), io storage: UsageRefreshIO
    ) -> RefreshOutcome {
        let cancelled = RefreshOutcome(
            snapshot: previous ?? UsageSnapshot(savedAt: now, stamps: [:], events: []),
            fromCache: true, cancelled: true)
        guard !Task.isCancelled else { return cancelled }
        let (cache, diagnostics) = prepareCache(previous)
        let invalidIndex = !diagnostics.isEmpty
        if invalidIndex { AppLog.refresh.notice("\(diagnostics[0], privacy: .public)") }
        if !force, !refreshRemote, !invalidIndex, let cache, cache.fileRanges != nil,
            UsageCache.canReuse(cache, stamps: stamps) {
            var reused = cache
            if reused.statuses == nil { reused.statuses = UsageStore.makeStatuses(from: reused.events) }
            if retrySave { return persist(reused, fromCache: true, diagnostics: [], storage: storage) }
            return RefreshOutcome(snapshot: reused, fromCache: true)
        }
        let clock = ContinuousClock()
        // O historico para reconciliar custa ~2 s (41 mil eventos com metadata): so e lido
        // quando uma ferramenta que reconcilia com ele vai ser recarregada de fato.
        let history = ReconciliationHistory(read: storage.reconciliationHistory)
        var refresh = RefreshState(
            cache: cache, stamps: stamps, now: now, diagnostics: diagnostics, failedTools: failedTools)
        refresh.events.reserveCapacity(cache?.events.count ?? 0)
        for tool in ToolID.allCases {
            guard !Task.isCancelled else { return cancelled }
            let toolStart = clock.now
            refresh.load(
                tool,
                policy: RefreshPolicy(
                    force: force, refreshRemote: refreshRemote, invalidIndex: invalidIndex),
                storage: storage, historical: { history.events() })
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
        let finishStart = clock.now
        let outcome = refresh.finish(storage: storage)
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
            let start = ContinuousClock.now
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

    private static func seconds(since start: ContinuousClock.Instant, clock: ContinuousClock) -> String {
        let parts = start.duration(to: clock.now).components
        return String(format: "%.1f", Double(parts.seconds) + Double(parts.attoseconds) / 1e18)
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

    fileprivate static func persist(
        _ snapshot: UsageSnapshot, fromCache: Bool, diagnostics: [String], storage: UsageRefreshIO
    ) -> RefreshOutcome {
        guard !Task.isCancelled else {
            return RefreshOutcome(snapshot: snapshot, fromCache: true, cancelled: true)
        }
        var diagnostics = diagnostics
        var persisted = true
        do { try storage.save(snapshot) } catch is CancellationError {
            return RefreshOutcome(snapshot: snapshot, fromCache: true, cancelled: true)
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
        var kept = snapshot
        kept.archivedSpans = []
        if persisted { kept.replayedCodexIDs = [] }  // pendentes ficam no proprio banco (`usage_replayed_ids`)
        kept.matchesArchive = applied
        if applied {
            for index in kept.events.indices { kept.events[index].dropRawEvidence() }
        }
        return RefreshOutcome(
            snapshot: kept, fromCache: fromCache,
            cacheError: diagnostics.isEmpty ? nil : diagnostics.joined(separator: "\n"),
            persisted: persisted
        )
    }
}
private struct RefreshPolicy {
    let force: Bool
    let refreshRemote: Bool
    let invalidIndex: Bool
}

private struct RefreshState {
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
    var cursorSavedAt: Date?
    /// Trechos copiados intactos de um cache igual ao banco (gravacao incremental).
    var archivedSpans: [UsageSnapshot.ArchivedSpan] = []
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
        self.cursorSavedAt = cache?.cursorSavedAt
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
        // Cursor na recarga de fundo: o cache da ferramenta vence em 300 s e o
        // piso do timer e 10 min, entao o caminho leve SEMPRE caia no export
        // remoto, contra o contrato escrito ("recarga de fundo sem Cursor
        // remoto"). Sem pedido explicito do usuario (nem force, nem refreshRemote)
        // e com cache em maos, os eventos do Cursor sao preservados; o primeiro
        // carregamento (sem cache) continua buscando normalmente.
        if tool == .cursor, !force, !refreshRemote, cache != nil {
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

    mutating func applyLoadedEvents(
        _ loaded: UsageLoadResult?, oldStatus: ToolStatus?, tool: ToolID, reuse: Bool, storage: UsageRefreshIO
    ) {
        guard var status = loaded?.status ?? oldStatus else { return }
        let preserve = reuse || status.warning != nil
        let offset = events.count
        if preserve {
            preserveEvents(tool, offset: offset)
            if let warning = status.warning {
                failed.append(tool.rawValue)
                let restored = events.count > offset
                if restored, let oldStatus { status = oldStatus }
                status.warning = restored ? "Dados anteriores preservados: " + warning : warning
                preserveStamps(tool, customRoots: storage.customRoots[tool] ?? [])
            }
        } else if let loaded {
            appendLoaded(loaded, tool: tool, offset: offset)
        }
        statuses.append(status)
    }

    mutating func preserveEvents(_ tool: ToolID, offset: Int) {
        if tool == .devin { devinRows = cache?.devinRows }
        if let cache {
            for span in spans[tool] ?? [] {
                if cache.matchesArchive {
                    archivedSpans.append(.init(archived: span, current: events.count..<(events.count + span.count)))
                }
                events.append(contentsOf: cache.events[span])
            }
            if tool == .codex, let oldRanges = cache.fileRanges {
                indexedCodex = true
                codexModernFiles = cache.codexModernFiles ?? []
                for (path, range) in oldRanges {
                    let before = (spans[tool] ?? []).reduce(0) {
                        $0 + max(0, min($1.upperBound, range.lowerBound) - $1.lowerBound)
                    }
                    ranges[path] = (offset + before)..<(offset + before + range.count)
                }
            }
        }
    }

    mutating func preserveStamps(_ tool: ToolID, customRoots: [URL] = []) {
        // Stamps devem descrever os dados preservados, nao a tentativa falha.
        let roots = UsageSources.stampRoots(for: tool, custom: customRoots).map(\.path)
        let belongs: (String) -> Bool = { path in
            roots.contains { path == $0 || path.hasPrefix($0 + "/") }
        }
        acceptedStamps = acceptedStamps.filter { !belongs($0.key) }
        for (path, stamp) in cache?.stamps ?? [:] where belongs(path) { acceptedStamps[path] = stamp }
    }

    mutating func appendLoaded(_ loaded: UsageLoadResult, tool: ToolID, offset: Int) {
        // O carregador so reaproveita do proprio cache que recebeu (`cache`).
        if cache?.matchesArchive == true {
            for span in loaded.archivedSpans {
                archivedSpans.append(.init(
                    archived: span.archived,
                    current: (offset + span.current.lowerBound)..<(offset + span.current.upperBound)))
            }
        }
        events.append(contentsOf: loaded.events)
        if tool == .codex {
            codexModernFiles = loaded.codexModernFiles
            indexedCodex = loaded.fileRanges.values.allSatisfy {
                $0.lowerBound >= 0 && $0.upperBound <= loaded.events.count
            }
            if indexedCodex {
                for (path, range) in loaded.fileRanges {
                    ranges[path] = (offset + range.lowerBound)..<(offset + range.upperBound)
                }
            } else {
                diagnostics.append(
                    "Indice produzido pelo carregador fora dos limites; reutilizacao por arquivo desativada.")
            }
        }
        if tool == .cursor { cursorSavedAt = now }
        if tool == .devin { devinRows = loaded.devinRows }
        if tool == .codex { replayedCodexIDs = Array(Set(replayedCodexIDs).union(loaded.replayedIDs)) }
    }

    mutating func finish(storage: UsageRefreshIO) -> RefreshOutcome {
        var snapshot = UsageSnapshot(
            savedAt: now, stamps: acceptedStamps, events: events,
            failedTools: failed.sorted(), statuses: statuses, cursorSavedAt: cursorSavedAt,
            fileRanges: indexedCodex ? ranges : nil,
            codexModernFiles: codexModernFiles)
        snapshot.archivedSpans = archivedSpans
        snapshot.devinRows = devinRows
        snapshot.replayedCodexIDs = replayedCodexIDs
        if !snapshot.hasValidFileRanges {
            snapshot.fileRanges = nil
            diagnostics.append(
                "Indice produzido pelo carregador invalido; reutilizacao por arquivo desativada.")
        }
        return UsageRefresh.persist(snapshot, fromCache: false, diagnostics: diagnostics, storage: storage)
    }
}
