import Foundation

enum CodexLoader {
    /// 1: releitura completa para gravar metadados (reasoning, sessao, turno,
    /// uso bruto) nas linhas importadas antes da captura existir.
    /// 2: sessao filha (fork ou subagente) copia o historico do pai no inicio; a
    /// copia deixa de contar como consumo e as linhas ja gravadas dela saem.
    /// 3: depois de compactacao, resposta e token_count da mesma chamada deixavam de casar e
    /// ela contava duas vezes.
    /// 4/5: uma regra que usava o arquivo do pai para decidir o que e copia inflou o Codex em 21 B tokens
    /// (o pai compacta o proprio historico e deixa de ter os acumulados copiados pela filha): revertida.
    /// A versao 5 so forca a releitura que devolve as linhas ao resultado da versao 3 (as copias voltam a
    /// ser aposentadas pelas identidades informadas).
    static let readerVersion = 5

    struct LoadResult {
        var events: [TokenEvent]
        var fileRanges: [String: Range<Int>]
        var modernFiles: Set<String>
        /// Arquivos reaproveitados do snapshot anterior sem nenhum evento alterado.
        var archivedSpans: [UsageSnapshot.ArchivedSpan] = []
        /// Identidades dos registros copiados do pai, descartados nesta leitura.
        var replayedIDs: [String] = []
    }

    static func load() throws -> [TokenEvent] {
        try load(previous: nil, stamps: [:], force: true).events
    }

    static func load(
        previous: UsageSnapshot?, stamps: [String: FileStamp], force: Bool, roots: [URL] = ToolID.codex.sessionRoots
    ) throws -> LoadResult {
        let files = try roots.flatMap { root -> [URL] in
            do {
                if try root.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true {
                    return root.pathExtension.lowercased() == "jsonl" ? [root] : []
                }
            } catch CocoaError.fileReadNoSuchFile {
                return []
            }
            return try FileWalker.filesChecked(in: root, extensions: ["jsonl", "zst"])
                .filter { $0.pathExtension == "jsonl" || $0.deletingPathExtension().pathExtension == "jsonl" }
        }
        let uniqueFiles = Dictionary(
            files.map { ($0.standardizedFileURL.resolvingSymlinksInPath().path, $0) },
            uniquingKeysWith: { first, _ in first }
        ).values

        return try loadFiles(Array(uniqueFiles), previous: force ? nil : previous, stamps: stamps)
    }

    static func loadFiles(
        _ files: [URL], previous: UsageSnapshot?, stamps: [String: FileStamp],
        parse: (URL) throws -> FileParse = parseFile
    ) throws -> LoadResult {
        var events: [TokenEvent] = []
        var ranges: [String: Range<Int>] = [:]
        var responses: [String: TokenEvent] = [:]
        var modernFiles: Set<String> = []
        var archivedSpans: [UsageSnapshot.ArchivedSpan] = []
        var replayedIDs: [String] = []
        let previousModernFiles = previous?.codexModernFiles ?? []
        let currentFiles = Set(files.map(\.path))
        let plan = try modernReusePlan(files, previous: previous, stamps: stamps, parse: parse)
        let canReuseModern = plan.canReuse
        let preparsed = plan.preparsed
        for file in files.sorted(by: { $0.path < $1.path }) {
            let start = events.count
            let loaded: ArraySlice<TokenEvent>
            var reusedRange: Range<Int>?
            if let previous, previous.version == UsageSnapshot.currentVersion,
                !previousModernFiles.contains(file.path) || canReuseModern,
                let range = previous.fileRanges?[file.path],
                range.lowerBound >= 0, range.upperBound <= previous.events.count,
                let stamp = stamps[file.path], stamp == previous.stamps[file.path] {
                loaded = previous.events[range]
                reusedRange = range
                if previousModernFiles.contains(file.path) { modernFiles.insert(file.path) }
            } else {
                let parsed = try preparsed[file.path] ?? parseGuarded(file, parse: parse)
                loaded = parsed.events[...]
                replayedIDs += parsed.replayedIDs
            }
            for event in loaded {
                if event.sourceEventID?.hasPrefix("codex-response:") == true { modernFiles.insert(file.path) }
                try appendDeduplicated(event, to: &events, responses: &responses)
            }
            ranges[file.path] = start..<events.count
            // So conta como intacto se a deduplicacao nao descartou nem renomeou nada.
            if let reusedRange, !reusedRange.isEmpty, events.count - start == loaded.count,
               zip(events[start...], loaded).allSatisfy({ $0.sourceEventID == $1.sourceEventID }) {
                archivedSpans.append(.init(archived: reusedRange, current: start..<events.count))
            }
        }
        return LoadResult(
            events: events, fileRanges: ranges, modernFiles: modernFiles, archivedSpans: archivedSpans,
            replayedIDs: replayedIDs)
    }

    /// Le o arquivo e confere que ele nao mudou durante a leitura.
    private static func parseGuarded(_ file: URL, parse: (URL) throws -> FileParse) throws -> FileParse {
        let before = UsageCache.stamp(for: file)
        let parsed = try parse(file)
        guard let before, before == UsageCache.stamp(for: file) else {
            throw LoaderError.message(
                "Sessao Codex mudou durante a leitura: \(file.lastPathComponent). Atualize novamente.")
        }
        return parsed
    }

    /// O cache de cada arquivo guarda os eventos DEPOIS da deduplicacao entre arquivos (dono = primeiro por
    /// caminho). Um arquivo moderno inalterado so pode ser reaproveitado se nenhum id que um arquivo alterado
    /// entregava antes sumiu dele: sumir um id pode devolver o evento a um irmao que o havia descartado como
    /// copia. Id novo nao quebra nada, a deduplicacao do laco o resolve. Os arquivos alterados ja lidos aqui
    /// seguem em `preparsed` para nao serem lidos duas vezes.
    private static func modernReusePlan(
        _ files: [URL], previous: UsageSnapshot?, stamps: [String: FileStamp], parse: (URL) throws -> FileParse
    ) throws -> (canReuse: Bool, preparsed: [String: FileParse]) {
        let previousModern = previous?.codexModernFiles ?? []
        let currentFiles = Set(files.map(\.path))
        guard let previous, previousModern.allSatisfy({ currentFiles.contains($0) && stamps[$0] != nil }) else {
            return (previousModern.isEmpty, [:])
        }
        var preparsed: [String: FileParse] = [:]
        for path in previousModern.sorted() where stamps[path] != previous.stamps[path] {
            guard let url = files.first(where: { $0.path == path }) else { return (false, preparsed) }
            let parsed = try parseGuarded(url, parse: parse)
            preparsed[path] = parsed
            guard let range = previous.fileRanges?[path], range.lowerBound >= 0,
                  range.upperBound <= previous.events.count,
                  Set(previous.events[range].compactMap(\.sourceEventID))
                      .isSubset(of: Set(parsed.events.compactMap(\.sourceEventID)))
            else { return (false, preparsed) }
        }
        return (true, preparsed)
    }

    /// Mesma identidade em dois arquivos vira um evento so; copia divergente
    /// de sessao bifurcada recebe identidade propria; outra divergencia falha
    /// citando os arquivos.
    private static func appendDeduplicated(
        _ event: TokenEvent, to events: inout [TokenEvent], responses: inout [String: TokenEvent]
    ) throws {
        var event = event
        guard var id = event.sourceEventID else {
            events.append(event)
            return
        }
        if let existing = responses[id], let forked = forkedIdentity(id, of: event, colliding: existing),
           responses[forked] == nil {
            id = forked
            event.sourceEventID = forked
        }
        guard let existing = responses[id] else {
            responses[id] = event
            events.append(event)
            return
        }
        do {
            try UsageIdentity.validateCopies(existing, event)
        } catch {
            let arquivos = [existing, event].map {
                URL(fileURLWithPath: $0.metadata?.sourcePath ?? "?").lastPathComponent
            }
            throw LoaderError.message("\(error.localizedDescription) \(id) em \(arquivos.joined(separator: " e "))")
        }
    }

    /// Sessao bifurcada repete o `session_meta` da sessao de origem, e o
    /// evento legado herda o id dela. Se outro arquivo ja tem essa identidade
    /// com consumo diferente, sao chamadas distintas: o evento passa a usar o
    /// id da propria sessao (fim do nome do arquivo). Identidades ja gravadas
    /// nao mudam; so a colisao recebe chave nova.
    static func forkedIdentity(_ id: String, of event: TokenEvent, colliding existing: TokenEvent) -> String? {
        let parts = id.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 4, parts[0] == "codex-legacy",
              let path = event.metadata?.sourcePath, path != existing.metadata?.sourcePath else { return nil }
        do {
            try UsageIdentity.validateCopies(existing, event)
            return nil
        } catch {
            var name = URL(fileURLWithPath: path).lastPathComponent
            for suffix in [".zst", ".jsonl"] where name.hasSuffix(suffix) { name.removeLast(suffix.count) }
            let own = String(name.suffix(36))
            guard UUID(uuidString: own) != nil, own != parts[1] else { return nil }
            return "codex-legacy:\(own):\(parts[2]):\(parts[3])"
        }
    }

    /// Eventos de um arquivo e as identidades dos registros copiados do pai
    /// (sessao filha) que ele descartou.
    struct FileParse {
        var events: [TokenEvent]
        var replayedIDs: [String] = []
    }

    static func events(in file: URL) throws -> [TokenEvent] {
        try parseFile(file).events
    }

    /// Leitor so de eventos (injecao em testes): sem registros copiados do pai.
    static func loadFiles(
        _ files: [URL], previous: UsageSnapshot?, stamps: [String: FileStamp],
        parseEvents: (URL) throws -> [TokenEvent]
    ) throws -> LoadResult {
        try loadFiles(files, previous: previous, stamps: stamps) { FileParse(events: try parseEvents($0)) }
    }

    static func parseFile(_ file: URL) throws -> FileParse {
        var session = CodexSession(sourcePath: file.path)
        let parse: (String) throws -> Void = { line in
            guard let object = JSONValue.object(try JSONSerialization.jsonObject(with: Data(line.utf8))) else { return }
            try session.append(object)
        }
        if file.pathExtension == "zst" {
            // Sessao comprimida pode passar de 1 GB descomprimida.
            try ZstdJSONL.forEachLine(in: file, timeout: .seconds(600), skipping: isNonUsageRecord, parse)
        } else {
            try FileWalker.forEachJSONL(in: file, skipping: isNonUsageRecord, parse)
        }
        // O Codex comprime a sessao no lugar (`x.jsonl` vira `x.jsonl.zst`). O
        // caminho registrado e o da sessao, sem `.zst`, para casar com as linhas
        // ja gravadas quando o arquivo ainda era texto.
        let sessionPath = file.pathExtension == "zst" ? file.deletingPathExtension().path : file.path
        let events = session.finish().map { event in
            var event = event
            event.metadata?.sourcePath = sessionPath
            return event
        }
        return FileParse(events: events, replayedIDs: session.replayedIDs)
    }

    static func isNonUsageRecord(_ prefix: Data) -> Bool {
        // Examina somente o envelope ASCII, sem decodificar o corpo ou compilar regex por linha.
        prefix.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) in
            var index = 0
            func consume(_ expected: StaticString) -> Bool {
                while index < bytes.count, [9, 10, 13, 32].contains(bytes[index]) { index += 1 }
                return expected.withUTF8Buffer { value in
                    guard value.count <= bytes.count - index else { return false }
                    for offset in value.indices where bytes[index + offset] != value[offset] { return false }
                    index += value.count
                    return true
                }
            }
            guard consume("{"), consume("\"timestamp\""), consume(":"), consume("\"") else { return false }
            while index < bytes.count, bytes[index] != 34 {
                index += bytes[index] == 92 ? 2 : 1
            }
            guard index < bytes.count else { return false }
            index += 1
            guard consume(","), consume("\"type\""), consume(":") else { return false }
            return (consume("\"response_item\"") || consume("\"compacted\"")) && consume(",")
        }
    }

    static func extractModel(from payload: [String: Any]) -> String? {
        if let model = JSONValue.string(payload["model"]) ?? JSONValue.string(payload["model_name"]) {
            return model
        }
        if let info = JSONValue.object(payload["info"]) {
            if let model = JSONValue.string(info["model"]) ?? JSONValue.string(info["model_name"]) {
                return model
            }
            if let metadata = JSONValue.object(info["metadata"]), let model = JSONValue.string(metadata["model"]) {
                return model
            }
        }
        if let metadata = JSONValue.object(payload["metadata"]) {
            return JSONValue.string(metadata["model"])
        }
        return nil
    }
}
