import Foundation

/// Sessoes `~/.codewhale/sessions/<uuid>.json` (JSON unico, nao JSONL).
/// A fonte so informa `total_tokens` (sem IN/OUT); um evento por sessao com uso.
enum CodeWhaleLoader {
    /// 1: leitor dedicado; o generico ExtraJSONL nao lia este formato.
    static let readerVersion = 1

    static let ignoredFiles: Set<String> = ["session_boot_owners.json"]
    /// Arquivos acima disso nao entram (evita Data(contentsOf:) em FIFO/gigante).
    static let maxFileBytes = 64 * 1024 * 1024
    /// Acima disso estoura somas a jusante; recusa o arquivo.
    static let maxTotalTokens = 10_000_000_000_000
    /// Data no futuro alem de agora + 1 dia e erro do arquivo.
    static let maxFutureSkew: TimeInterval = 24 * 60 * 60

    static func load(
        roots: [URL] = UsageSources.stampRoots(for: .codewhale),
        historicalEvents: [TokenEvent] = [],
        now: Date = Date()
    ) throws -> (events: [TokenEvent], detail: String?) {
        var events: [TokenEvent] = []
        var byID: [String: TokenEvent] = [:]
        for root in roots {
            try Task.checkCancellation()
            for file in try sessionFiles(in: root) {
                try Task.checkCancellation()
                guard let event = try loadSessionEvent(from: file, now: now) else { continue }
                guard let id = event.sourceEventID else {
                    events.append(event)
                    continue
                }
                if let previous = byID[id] {
                    let chosen = preferHigherTotal(event, previous)
                    if chosen.metadata?.sourcePath != previous.metadata?.sourcePath {
                        AppLog.loader.notice(
                            """
                            CodeWhale: id \(id, privacy: .public) em raizes distintas; \
                            ficou TOTAL \(chosen.total, privacy: .public) \
                            (\(previous.metadata?.sourcePath ?? "?", privacy: .public) vs \
                            \(event.metadata?.sourcePath ?? "?", privacy: .public))
                            """
                        )
                    }
                    byID[id] = chosen
                } else {
                    byID[id] = event
                }
            }
        }
        reconcileHistorical(&byID, historicalEvents: historicalEvents)
        events.append(contentsOf: byID.values)
        events.sort {
            $0.date != $1.date
                ? $0.date < $1.date
                : ($0.sourceEventID ?? "") < ($1.sourceEventID ?? "")
        }
        let detail: String?
        if events.isEmpty {
            detail =
                ToolID.codewhale.isPresentOnDisk
                ? "Uso nao medido na fonte local; nao equivale a consumo zero."
                : nil
        } else {
            detail = "Totais por sessao CodeWhale (TOTAL informado pela fonte, sem IN/OUT)."
        }
        return (events, detail)
    }

    /// So JSON na raiz da pasta de sessoes; subpastas e boot owners ficam de fora.
    static func isSessionFile(_ file: URL, in root: URL) -> Bool {
        UsageSources.accepts(file, tool: .codewhale, in: root)
    }

    /// Nome sem extensao e UUID canonico (`UUID(uuidString:)`).
    static func isSessionFileName(_ name: String) -> Bool {
        let base = (name as NSString).deletingPathExtension
        guard name.lowercased().hasSuffix(".json"), !base.isEmpty else { return false }
        guard !ignoredFiles.contains(name) else { return false }
        return UUID(uuidString: base) != nil
    }

    private static func sessionFiles(in root: URL) throws -> [URL] {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: root.path, isDirectory: &isDirectory) else {
            return []
        }
        if !isDirectory.boolValue {
            // Raiz personalizada apontando direto para um .json de sessao.
            return isSessionFile(root, in: root) ? [root] : []
        }
        return try FileManager.default.contentsOfDirectory(
            at: root, includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey],
            options: [.skipsHiddenFiles]
        )
        .filter { isSessionFile($0, in: root) }
        .sorted { $0.path < $1.path }
    }

    /// Uma tentativa; se falhar, segunda; persistindo, FileError (status.warning / failedTools).
    private static func loadSessionEvent(from file: URL, now: Date) throws -> TokenEvent? {
        do {
            return try event(from: file, now: now)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            do {
                return try event(from: file, now: now)
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                throw ExtraJSONLLoader.FileError(file: file, underlying: error)
            }
        }
    }

    private static func event(from file: URL, now: Date) throws -> TokenEvent? {
        let values = try file.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
        guard values.isRegularFile == true else {
            throw LoaderError.message("CodeWhale: nao e arquivo regular.")
        }
        if let size = values.fileSize, size > maxFileBytes {
            throw LoaderError.message("CodeWhale: arquivo acima de 64 MB.")
        }
        let data = try Data(contentsOf: file)
        guard let object = JSONValue.parse(data).flatMap(JSONValue.object),
            let meta = JSONValue.object(object["metadata"])
        else {
            throw LoaderError.message("JSON de sessao ilegivel.")
        }
        let total = JSONValue.int(meta["total_tokens"]) ?? 0
        guard total > 0 else { return nil }
        guard total <= maxTotalTokens else {
            throw LoaderError.message("CodeWhale: total_tokens acima do limite.")
        }
        guard let id = JSONValue.string(meta["id"]), !id.isEmpty else {
            throw LoaderError.message("Sessao sem id.")
        }
        guard
            let date = JSONValue.date(meta["updated_at"]) ?? JSONValue.date(meta["created_at"])
        else {
            throw LoaderError.message("Sessao sem data.")
        }
        guard date <= now.addingTimeInterval(maxFutureSkew) else {
            throw LoaderError.message("CodeWhale: data no futuro alem de 1 dia.")
        }
        let model = JSONValue.string(meta["model"]) ?? ""
        let provider = JSONValue.string(meta["model_provider"])
        var metadata = UsageMetadata()
        metadata.sessionID = id
        metadata.sourcePath = file.path
        if let cost = JSONValue.object(meta["cost"]) {
            let usd = cost["session_cost_usd"]
            if let text = JSONValue.string(usd) ?? (usd as? NSNumber)?.stringValue {
                metadata.cost = text
                metadata.currency = "USD"
            }
        }
        return TokenEvent(
            date: date, tool: .codewhale, model: model, input: 0, output: 0, cache: 0, total: total,
            provider: provider, sourceEventID: id, metadata: metadata)
    }

    /// Mesmo sourceEventID: maior TOTAL; empate pela data mais nova.
    private static func preferHigherTotal(_ left: TokenEvent, _ right: TokenEvent) -> TokenEvent {
        if left.total != right.total { return left.total > right.total ? left : right }
        return left.date >= right.date ? left : right
    }

    /// Historico com TOTAL maior que a fonte atual nao pode ser reduzido no upsert.
    private static func reconcileHistorical(
        _ byID: inout [String: TokenEvent], historicalEvents: [TokenEvent]
    ) {
        for historical in historicalEvents where historical.tool == .codewhale {
            guard let id = historical.sourceEventID else { continue }
            guard let current = byID[id] else { continue }
            if historical.total > current.total {
                AppLog.loader.notice(
                    """
                    CodeWhale: historico com TOTAL maior preservado para \
                    \(id, privacy: .public) (\(historical.total, privacy: .public) > \
                    \(current.total, privacy: .public)); \
                    fonte \(current.metadata?.sourcePath ?? "?", privacy: .public)
                    """
                )
                byID[id] = historical
            }
        }
    }
}
