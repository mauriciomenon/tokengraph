import Foundation

enum MiniMaxLoader {
    private struct MessageCopy {
        var event: TokenEvent
        var paths: Set<String>
    }

    static func load(
        roots: [URL] = UsageSources.stampRoots(for: .minimax), historicalEvents: [TokenEvent] = []
    ) throws -> (events: [TokenEvent], detail: String?) {
        var messages: [String: MessageCopy] = [:]
        var generic: [TokenEvent] = []
        var undated = 0
        for file in try files(roots: roots) {
            if let session = sessionDirectory(file) {
                try collectMessages(file: file, session: session, into: &messages, generic: &generic,
                                    onUndated: { undated += 1 })
            } else {
                try ExtraJSONLLoader.collect(file: file, tool: .minimax, into: &generic,
                                            onUndated: { undated += 1 })
            }
        }
        try reconcileHistoricalCopies(&messages, historicalEvents: historicalEvents)
        let identified = messages.values.map(\.event).sorted {
            $0.date != $1.date ? $0.date < $1.date : ($0.sourceEventID ?? "") < ($1.sourceEventID ?? "")
        }
        let events = identified + (try ExtraJSONLLoader.uniqueEvents(generic))
        var detail = "Mensagens identificadas contam uma vez, incluindo snapshots exclusivos; "
            + "fontes genericas preservadas."
        if undated > 0 { detail += " Registros com tokens sem data confiavel: \(undated)." }
        if events.isEmpty {
            detail += " Uso nao medido na fonte local; nao equivale a consumo zero."
        }
        return (events, detail)
    }

    private static func files(roots: [URL]) throws -> [URL] {
        var files: Set<URL> = []
        for root in roots {
            var directory: ObjCBool = false
            guard FileManager.default.fileExists(atPath: root.path, isDirectory: &directory) else { continue }
            let candidates = directory.boolValue
                ? try FileWalker.filesChecked(in: root, extensions: UsageSources.extensions(for: .minimax),
                                              excludingDirectories: UsageSources.excludedDirectories(for: .minimax))
                : [root]
            for file in candidates where UsageSources.accepts(file, tool: .minimax, in: root) {
                files.insert(file.resolvingSymlinksInPath())
            }
        }
        return files.sorted { $0.path < $1.path }
    }

    private static func sessionDirectory(_ file: URL) -> URL? {
        guard file.pathExtension == "jsonl" else { return nil }
        let parent = file.deletingLastPathComponent()
        let session: URL
        if file.lastPathComponent == "messages.jsonl" {
            session = parent
        } else if parent.lastPathComponent == "snapshots", file.lastPathComponent.hasPrefix("g") {
            session = parent.deletingLastPathComponent()
        } else { return nil }
        guard session.lastPathComponent.contains("-session_") else { return nil }
        return session
    }

    private static func collectMessages(
        file: URL, session: URL, into messages: inout [String: MessageCopy], generic: inout [TokenEvent],
        onUndated: (() -> Void)?
    ) throws {
        do {
            var sessions = SessionTracker(fileKey: file.path)
            try FileWalker.forEachJSONL(in: file) { line in
                let value = try JSONSerialization.jsonObject(with: Data(line.utf8))
                let object = JSONValue.object(value)
                let context = object.map { sessions.context(for: $0) } ?? SessionContext()
                let outerModel = object.flatMap(TokenExtractor.directModel)
                if let object,
                   let id = JSONValue.string(object["message_id"]),
                   let message = JSONValue.object(object["message"]),
                   var event = try TokenExtractor.checkedEvent(tool: .minimax, object: message,
                       fallbackDate: TokenExtractor.date(from: object), fallbackModel: outerModel ?? context.model,
                       fallbackProvider: TokenExtractor.directProvider(from: object) ?? context.provider,
                       fallbackModelFallback: TokenExtractor.directModelFallback(from: object) ?? context.fallback,
                       fallbackQualified: outerModel ?? context.qualified,
                       fallbackModelOrigin: outerModel == nil ? context.modelOrigin : "declared",
                       onUndated: onUndated) {
                    event.sourceEventID = "\(session.path):message:\(id)"
                    event.metadata?.sessionID = session.path
                    event.metadata?.sourcePath = file.path
                    if let turn = JSONValue.string(object["turn_id"]) { event.metadata?.turnID = turn }
                    if let request = JSONValue.string(message["responseId"]) { event.metadata?.requestID = request }
                    try merge(event, into: &messages)
                } else {
                    var events = try ExtraJSONLLoader.checkedEventsFromValue(
                        value, tool: .minimax, context: context, onUndated: onUndated)
                    for index in events.indices { events[index].metadata?.sourcePath = file.path }
                    generic.append(contentsOf: events)
                }
            }
        } catch { throw ExtraJSONLLoader.FileError(file: file, underlying: error) }
    }

    private static func merge(_ event: TokenEvent, into messages: inout [String: MessageCopy]) throws {
        guard let id = event.sourceEventID, let path = event.metadata?.sourcePath else { return }
        guard var previous = messages[id] else {
            messages[id] = MessageCopy(event: event, paths: [path])
            return
        }
        guard try UsageIdentity.fingerprint(event) == UsageIdentity.fingerprint(previous.event),
              event.provider == nil || previous.event.provider == nil
                || event.provider == previous.event.provider else {
            throw LoaderError.message("MiniMax: consumo divergente para a mesma mensagem; importacao interrompida.")
        }
        previous.paths.insert(path)
        var chosen = URL(fileURLWithPath: path).lastPathComponent == "messages.jsonl" ? event : previous.event
        let other = URL(fileURLWithPath: path).lastPathComponent == "messages.jsonl" ? previous.event : event
        chosen.metadata = try UsageMetadataCapture.preservingMetadata(other.metadata, current: chosen.metadata)
        chosen.provider = chosen.provider ?? other.provider
        chosen.qualifiedModel = chosen.qualifiedModel ?? other.qualifiedModel
        chosen.modelFallback = chosen.modelFallback ?? other.modelFallback
        previous.event = chosen
        messages[id] = previous
    }

    private static func reconcileHistoricalCopies(
        _ messages: inout [String: MessageCopy], historicalEvents: [TokenEvent]
    ) throws {
        var identities: [String: [String: Set<String>]] = [:]
        for (id, copy) in messages {
            let fingerprint = try UsageIdentity.fingerprint(copy.event)
            for path in copy.paths { identities[path, default: [:]][fingerprint, default: []].insert(id) }
        }
        for historical in historicalEvents where historical.tool == .minimax
            && UsageIdentity.hasMessageIdentity(historical) {
            try Task.checkCancellation()
            guard let id = historical.sourceEventID else { continue }
            let fingerprint = try UsageIdentity.fingerprint(historical)
            let paths = [historical.metadata?.sourcePath].compactMap { $0 }
                + (historical.metadata?.supersededLegacySourcePaths ?? [])
            for path in paths where sessionDirectory(URL(fileURLWithPath: path))?.path
                == historical.metadata?.sessionID {
                identities[path]?[fingerprint]?.insert(id)
            }
        }
        var provenPaths: [String: Set<String>] = [:]
        for historical in historicalEvents where historical.tool == .minimax && historical.sourceEventID == nil {
            try Task.checkCancellation()
            guard let path = historical.metadata?.sourcePath else { continue }
            let fingerprint = try UsageIdentity.fingerprint(historical)
            guard let candidates = identities[path]?[fingerprint], candidates.count == 1,
                  let id = candidates.first, var copy = messages[id] else { continue }
            copy.event.metadata = try UsageMetadataCapture.preservingMetadata(
                historical.metadata, current: copy.event.metadata)
            copy.event.provider = copy.event.provider ?? historical.provider
            copy.event.qualifiedModel = copy.event.qualifiedModel ?? historical.qualifiedModel
            copy.event.modelFallback = copy.event.modelFallback ?? historical.modelFallback
            messages[id] = copy
            provenPaths[id, default: []].insert(path)
        }
        for (id, paths) in provenPaths {
            guard var copy = messages[id] else { continue }
            let fingerprint = try UsageIdentity.fingerprint(copy.event)
            copy.event.metadata?.supersededLegacyFingerprints = [fingerprint]
            copy.event.metadata?.supersededLegacySourcePaths = paths.sorted()
            messages[id] = copy
        }
    }
}
