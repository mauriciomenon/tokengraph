import Foundation

extension RefreshState {
    mutating func applyLoadedEvents(
        _ loaded: UsageLoadResult?, oldStatus: ToolStatus?, tool: ToolID, reuse: Bool, storage: UsageRefreshIO
    ) {
        guard var status = loaded?.status ?? oldStatus else { return }
        let offset = events.count
        let roots = storage.customRoots[tool] ?? []
        if reuse || loaded?.inactive == true {
            // Inativa (Cursor sem login) segue o mesmo caminho: preserva sem erro e sem
            // passar por `appendLoaded`, que marcaria a leitura do Cursor como feita agora.
            if loaded?.inactive == true, let oldStatus { status = oldStatus }
            // Stamps ja bateram: reusa eventos e carimbos do cache. Aviso antigo de
            // leitura some; aviso derivado dos dados (soma no limite) permanece.
            preserveEvents(tool, offset: offset)
            preserveStamps(tool, customRoots: roots)
            // A fatia direto: copiar ate 200 mil eventos so para calcular um aviso pesava.
            status.warning = UsageStore.makeStatuses(from: events[offset..<events.count])
                .first { $0.tool == tool }?.warning
            statuses.append(status)
            return
        }
        if let warning = status.warning {
            preserveEvents(tool, offset: offset)
            failed.append(tool.rawValue)
            let restored = events.count > offset
            if restored, let oldStatus { status = oldStatus }
            status.warning = restored ? "Dados anteriores preservados: " + warning : warning
            preserveStamps(tool, customRoots: roots)
            statuses.append(status)
            return
        }
        if let loaded {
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
        if tool == .devin { devinRows = loaded.devinRows }
        if tool == .codex { replayedCodexIDs = Array(Set(replayedCodexIDs).union(loaded.replayedIDs)) }
    }

    mutating func finish(storage: UsageRefreshIO) -> RefreshOutcome {
        // Os eventos passam para o snapshot (dono unico): a gravacao tira o JSON bruto sem copiar o vetor.
        let collected = events
        events = []
        var snapshot = UsageSnapshot(
            savedAt: now, stamps: acceptedStamps, events: consume collected,
            failedTools: failed.sorted(), statuses: statuses,
            fileRanges: indexedCodex ? ranges : nil,
            codexModernFiles: codexModernFiles)
        snapshot.archivedSpans = archivedSpans
        snapshot.expectedArchive = expectedArchive
        // Fallback: Devin fora do preserve/append nesta passagem mantem o indice do cache
        // (mesmo contrato do descritor no disco para reusableCache).
        snapshot.devinRows = devinRows ?? cache?.devinRows
        snapshot.replayedCodexIDs = replayedCodexIDs
        if !snapshot.hasValidFileRanges {
            snapshot.fileRanges = nil
            diagnostics.append(
                "Indice produzido pelo carregador invalido; reutilizacao por arquivo desativada.")
        }
        return UsageRefresh.persist(snapshot, fromCache: false, diagnostics: diagnostics, storage: storage)
    }
}
