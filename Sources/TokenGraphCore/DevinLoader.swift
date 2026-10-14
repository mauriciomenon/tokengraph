import CryptoKit
import Foundation

// Devin registra o uso de tokens por resposta do agente no banco do CLI.
// As GUIs Devin.app e Devin - Next.app compartilham o mesmo motor e o mesmo
// banco; os state.vscdb delas guardam apenas estado de extensoes.
enum DevinLoader {
    /// 4: linha sem identidade deixou de ser reaproveitada pelo id (o cache v3 guardava id vazio).
    static let readerVersion = 4

    struct Loaded {
        var events: [TokenEvent]
        var detail: String
        /// Assinatura por linha da fonte (`row_id` -> "hash|flags|id"), guardada no
        /// snapshot para a proxima recarga reaproveitar o que nao mudou.
        var rows: [String: String]
        /// Trechos iguais ao snapshot anterior (posicoes la e aqui): o gravador nao os reprocessa.
        var archivedSpans: [UsageSnapshot.ArchivedSpan] = []
    }

    /// Trechos de eventos identicos e consecutivos no snapshot anterior e no resultado novo,
    /// casados pelo id da fonte e conferidos por igualdade completa. So evento reaproveitado
    /// do proprio cache (linha da fonte sem mudanca) casa: evento refeito traz o JSON bruto e
    /// difere do evento em cache, entao nada que mudou deixa de ser gravado.
    static func unchangedSpans(
        _ events: [TokenEvent], previous: UsageSnapshot, tool: ToolID, minimum: Int = 32
    ) -> [UsageSnapshot.ArchivedSpan] {
        var positions: [String: Int] = [:]
        for (index, event) in previous.events.enumerated() where event.tool == tool {
            if let id = event.sourceEventID { positions[id] = index }
        }
        var spans: [UsageSnapshot.ArchivedSpan] = []
        var run: (archived: Int, current: Int, count: Int)?
        func close() {
            if let open = run, open.count >= minimum {
                spans.append(.init(
                    archived: open.archived..<(open.archived + open.count),
                    current: open.current..<(open.current + open.count)))
            }
            run = nil
        }
        for (current, event) in events.enumerated() {
            guard let id = event.sourceEventID, let archived = positions[id],
                  previous.events[archived] == event else { close(); continue }
            if let open = run, open.archived + open.count == archived, open.current + open.count == current {
                run?.count += 1
            } else {
                close()
                run = (archived, current, 1)
            }
        }
        close()
        return spans
    }

    static func load(
        database: URL = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".local/share/devin/cli/sessions.db"),
        historicalEvents: [TokenEvent] = []
    ) throws -> (events: [TokenEvent], detail: String) {
        let loaded = try loadIncremental(database: database, historicalEvents: historicalEvents, previous: nil)
        return (loaded.events, loaded.detail)
    }

    /// Com `previous` do mesmo leitor, linhas cuja assinatura nao mudou reaproveitam
    /// o evento do cache; so as novas ou alteradas passam pela montagem e pela
    /// reconciliacao. Qualquer divergencia (copia que sumiu ou apareceu, identidade
    /// repetida entre linha nova e antiga) volta ao caminho completo.
    static func loadIncremental(
        database: URL = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".local/share/devin/cli/sessions.db"),
        historicalEvents: [TokenEvent] = [], previous: UsageSnapshot?, now: Date = Date()
    ) throws -> Loaded {
        guard FileManager.default.fileExists(atPath: database.path) else {
            return Loaded(events: [], detail: "Banco Devin ausente.", rows: [:])
        }
        // Banco grande e frequentemente vivo: leitura direta primeiro e, em
        // falha, copia consistente, com prazo proporcional ao tamanho.
        return try SQLite.withSnapshot(of: database) { snapshot in
            var loaded: Loaded
            if let cache = reusableCache(previous), let plan = try deltaPlan(snapshot, cache: cache, now: now),
               let fast = try assemble(
                   try readRows(snapshot, filter: plan.filter, shadows: plan.shadows),
                   database: database, historicalEvents: historicalEvents, cache: cache) {
                // So o que mudou foi lido; as marcas novas substituem as antigas.
                loaded = fast
                loaded.rows.merge(plan.state.encoded()) { _, new in new }
                if let previous { loaded.archivedSpans = unchangedSpans(loaded.events, previous: previous, tool: .devin) }
            } else {
                // Leitura completa. As marcas sao capturadas antes, e a leitura para no maior id capturado:
                // o que o Devin gravar depois entra na proxima recarga.
                let state = try captureState(snapshot, fullAt: now.timeIntervalSince1970)
                let source = try readRows(snapshot, filter: RowFilter(maxRowID: state?.maxRowID))
                if let cache = reusableCache(previous),
                   let fast = try assemble(
                       source, database: database, historicalEvents: historicalEvents, cache: cache) {
                    loaded = fast
                    loaded.archivedSpans = unchangedSpans(loaded.events, previous: cache, tool: .devin)
                } else {
                    loaded = try assemble(source, database: database, historicalEvents: historicalEvents, cache: nil)!
                }
                if let state { loaded.rows.merge(state.encoded()) { _, new in new } }
            }
            let reconciled = Set(loaded.events.flatMap { $0.metadata?.supersededLegacyFingerprints ?? [] })
            var unresolved = 0
            var ambiguous = 0
            for event in historicalEvents where event.tool == .devin && event.sourceEventID == nil {
                if JSONValue.string(event.metadata?.requestID) == nil {
                    unresolved += 1
                } else if !reconciled.contains(try UsageIdentity.fingerprint(event)) {
                    ambiguous += 1
                }
            }
            if unresolved > 0 {
                loaded.detail += " Historico sem identidade/horario proprio recuperavel preservado: \(unresolved)."
            }
            if ambiguous > 0 {
                loaded.detail += " Historico com request ausente ou ambiguo, sem correspondencia comprovada: "
                    + "\(ambiguous); consumo historico preservado."
            }
            return loaded
        }
    }

    private static func readRows(
        _ snapshot: SQLite.ReadSession, filter: RowFilter = RowFilter(), shadows: [[String: String]] = []
    ) throws -> [[String: String]] {
        let columns = try rowColumns(snapshot)
        let (identityColumn, rowColumn, sessionContext, nodeMetadata) =
            (columns.identity, columns.row, columns.sessionContext, columns.nodeMetadata)
        let (restriction, bind) = rowColumn == "NULL" ? ("", []) : filter.clause()
        let ordering = rowColumn == "NULL" ? "" : " ORDER BY m.row_id"
        let fresh = try SQLite.query(
            snapshot,
            sql: """
                SELECT \(rowColumn) AS row_id, \(identityColumn) AS source_id, m.session_id AS session_id,
                m.created_at AS created_at,
                json_extract(m.chat_message, '$.message_id') AS message_id,
                json_extract(m.chat_message, '$.metadata.created_at') AS response_created_at,
                json_type(m.chat_message, '$.metadata.created_at') AS response_date_type,
                json_extract(m.chat_message, '$.metadata.started_generation_at') AS started_generation_at,
                json_extract(m.chat_message, '$.metadata.metrics') AS raw_usage,
                json_extract(m.chat_message, '$.metadata.request_id') AS request_id,
                json_extract(m.chat_message, '$.metadata.metrics.input_tokens') AS input_tokens,
                json_extract(m.chat_message, '$.metadata.metrics.output_tokens') AS output_tokens,
                json_extract(m.chat_message, '$.metadata.metrics.cache_read_tokens') AS cache_read_tokens,
                json_extract(m.chat_message, '$.metadata.metrics.cache_creation_tokens') AS cache_creation_tokens,
                json_extract(m.chat_message, '$.metadata.generation_model') AS generation_model,
                CASE WHEN json_type(m.chat_message, '$.metadata.response_dimensions') IS NOT NULL
                  THEN json_quote(json_extract(m.chat_message, '$.metadata.response_dimensions'))
                  END AS response_dimensions,
                CASE WHEN json_type(m.chat_message, '$.metadata.finish_reason') IS NOT NULL
                  THEN json_quote(json_extract(m.chat_message, '$.metadata.finish_reason')) END AS finish_reason,
                CASE WHEN json_type(m.chat_message, '$.metadata.num_tokens') IS NOT NULL
                  THEN json_quote(json_extract(m.chat_message, '$.metadata.num_tokens')) END AS num_tokens,
                CASE WHEN json_type(m.chat_message, '$.metadata.telemetry') IS NOT NULL
                  THEN json_quote(json_extract(m.chat_message, '$.metadata.telemetry')) END AS telemetry,
                \(nodeMetadata) AS node_metadata, \(sessionContext)
                s.model AS session_model
                FROM message_nodes m LEFT JOIN sessions s ON s.id = m.session_id
                WHERE json_valid(m.chat_message)
                AND json_extract(m.chat_message, '$.metadata.metrics') IS NOT NULL\(restriction)\(ordering)
                """, bind: bind)
        return merged(shadows: shadows, fresh: fresh)
    }

    /// O papel auxiliar nao comprova o modelo da sessao.
    static let auxiliaryGenerators: Set<String> = ["compactor", "summarizer"]

    /// O modelo concreto vem da resposta. Sessao so e fallback sem generation_model.
    private static func effectiveModel(
        generation: String?, session: String?, dimensions: [[String: Any]]?
    ) -> (model: String, origin: String) {
        if let generation, !generation.isEmpty, !auxiliaryGenerators.contains(generation) {
            return (generation, "reported")
        }
        if let dimension = dimensions?.first(where: { $0["uid"] as? String == "model" }),
           let kind = JSONValue.object(dimension["kind"]),
           let metric = JSONValue.object(kind["Metric"]),
           let label = JSONValue.string(metric["value"]) {
            return (label, "response_dimensions")
        }
        if let generation, !generation.isEmpty { return (generation, "auxiliary") }
        return (session ?? "", "session")
    }

    /// Marcas por linha que alimentam as contagens do texto de status.
    struct RowFlags: OptionSet {
        let rawValue: UInt8
        static let withoutUse = RowFlags(rawValue: 1)
        static let withoutDate = RowFlags(rawValue: 2)
        static let storageDate = RowFlags(rawValue: 4)
        static let auxiliary = RowFlags(rawValue: 8)
    }

    /// O evento de uma linha (nulo se sem consumo ou sem data) e suas marcas.
    private static func outcome(_ row: [String: String], source: URL) throws -> (event: TokenEvent?, flags: RowFlags) {
        let input = try DatabaseUsage.count(row["input_tokens"])
        let output = try DatabaseUsage.count(row["output_tokens"])
        let cacheRead = try DatabaseUsage.count(row["cache_read_tokens"])
        let cacheCreation = try DatabaseUsage.count(row["cache_creation_tokens"])
        let cache = try DatabaseUsage.sum([cacheRead, cacheCreation])
        let fullInput = try DatabaseUsage.sum([input, cache])
        let total = try DatabaseUsage.sum([fullInput, output])
        guard total > 0 else { return (nil, .withoutUse) }
        var flags: RowFlags = []
        let responseDate = try responseDate(row)
        if responseDate == nil { flags.insert(.storageDate) }
        guard let date = responseDate ?? DatabaseUsage.date(row["created_at"]) else {
            flags.insert(.withoutDate)
            return (nil, flags)
        }
        let generation = row["generation_model"]
        if let generation, auxiliaryGenerators.contains(generation) { flags.insert(.auxiliary) }
        let evidence = try responseEvidence(row, source: source, ownDate: responseDate != nil)
        let event = TokenEvent(
            date: date, tool: .devin, model: evidence.model,
            input: fullInput, output: output, cache: cache, total: total,
            sourceEventID: JSONValue.string(row["message_id"]).map {
                "\(row["session_id"] ?? ""):message:\($0)"
            } ?? row["source_id"].map { "\(row["session_id"] ?? ""):\($0)" }, metadata: evidence.metadata)
        return (event, flags)
    }

    private static func statusDetail(_ flags: [RowFlags]) -> String {
        func count(_ flag: RowFlags) -> Int { flags.lazy.filter { $0.contains(flag) }.count }
        return "Uso por resposta unica do agente, no horario proprio da resposta, incluindo subagentes. "
            + "Copias de nodes da mesma mensagem nao sao chamadas adicionais. "
            + "As GUIs Devin e Devin - Next compartilham este banco do CLI. "
            + "Modelo por resposta (generation_model); auxiliares usam seu rotulo comprovado ou papel, "
            + "sem atribuir o consumo auxiliar ao modelo da sessao: \(count(.auxiliary)). "
            + "Cache de leitura e de criacao entra no IN, conforme a fonte. "
            + "Respostas sem consumo positivo: \(count(.withoutUse)); sem data valida: \(count(.withoutDate)). "
            + "Respostas sem horario proprio da resposta: \(count(.storageDate)), atribuidas apenas a gravacao."
    }

    /// Cache do mesmo leitor, com indice de linhas e sem forcar releitura.
    private static func reusableCache(_ previous: UsageSnapshot?) -> UsageSnapshot? {
        guard let previous, previous.version == UsageSnapshot.currentVersion,
              previous.devinReaderVersion == readerVersion, previous.devinRows?.isEmpty == false else { return nil }
        return previous
    }

    struct RowEntry {
        let hash: Substring
        let flags: RowFlags
        let id: Substring

        init?(_ text: String) {
            let parts = text.split(separator: "|", maxSplits: 2, omittingEmptySubsequences: false)
            guard parts.count == 3, let raw = UInt8(parts[1]) else { return nil }
            hash = parts[0]
            flags = RowFlags(rawValue: raw)
            id = parts[2]
        }

        /// Evento sem identidade da fonte: so o id nao o reencontra no cache, entao so essa linha e refeita.
        static let withoutIdentity = "\u{1F}sem-id"

        static func encode(hash: String, flags: RowFlags, id: String?) -> String {
            "\(hash)|\(flags.rawValue)|\(id ?? "")"
        }
    }

    /// 64 bits do SHA-256 dos campos da linha (sem `row_id`), em ordem de chave.
    static func signature(_ row: [String: String]) -> String {
        var hasher = SHA256()
        for key in row.keys.sorted() where key != "row_id" {
            hasher.update(data: Data(key.utf8))
            hasher.update(data: Data([1]))
            hasher.update(data: Data((row[key] ?? "").utf8))
            hasher.update(data: Data([2]))
        }
        return hasher.finalize().prefix(8).map { String(format: "%02x", $0) }.joined()
    }

    /// Monta os eventos. Com `cache`, devolve nil se algo impede o reaproveitamento
    /// seguro (o chamador refaz pelo caminho completo).
    private static func assemble(
        _ source: [[String: String]], database: URL, historicalEvents: [TokenEvent], cache: UsageSnapshot?
    ) throws -> Loaded? {
        var previousEntries: [String: RowEntry] = [:]
        var cachedIndex: [Substring: Int] = [:]
        var previousCount: [Substring: Int] = [:]
        if let cache, let stored = cache.devinRows {
            guard source.allSatisfy({ $0["row_id"] != nil }) else { return nil }
            for (key, text) in stored where !key.hasPrefix(marksPrefix) {
                guard let entry = RowEntry(text) else { return nil }
                previousEntries[key] = entry
                if !entry.id.isEmpty { previousCount[entry.id, default: 0] += 1 }
            }
            for (index, event) in cache.events.enumerated() where event.tool == .devin {
                if let id = event.sourceEventID { cachedIndex[Substring(id)] = index }
            }
        }
        let signatures = source.map { $0[shadowSignatureKey] ?? signature($0) }
        // Linhas sem alteracao e a quantidade de copias por mensagem.
        var unchanged = Set<Int>()
        var unchangedCount: [Substring: Int] = [:]
        if cache != nil {
            for (position, row) in source.enumerated() {
                guard let rowID = row["row_id"], let entry = previousEntries[rowID],
                      entry.hash == signatures[position] else { continue }
                // Evento sem identidade: so o id nao o reencontra no cache, entao so essa linha e refeita da fonte.
                if entry.id == RowEntry.withoutIdentity { continue }
                unchanged.insert(position)
                if !entry.id.isEmpty { unchangedCount[entry.id, default: 0] += 1 }
            }
            // Copia que sumiu ou apareceu muda a fusao das copias da mensagem.
            for (id, count) in unchangedCount where previousCount[id] != count { return nil }
            for (id, _) in unchangedCount where cachedIndex[id] == nil { return nil }
        }
        var incoming: [TokenEvent] = []
        var frozen = Set<String>()
        var emitted = Set<Substring>()
        var flags: [RowFlags] = []
        var index: [String: String] = [:]
        flags.reserveCapacity(source.count)
        for (position, row) in source.enumerated() {
            try Task.checkCancellation()
            let signature = signatures[position]
            if let cache, unchanged.contains(position), let rowID = row["row_id"], let entry = previousEntries[rowID] {
                flags.append(entry.flags)
                index[rowID] = RowEntry.encode(hash: signature, flags: entry.flags, id: String(entry.id))
                guard !entry.id.isEmpty, emitted.insert(entry.id).inserted,
                      let cached = cachedIndex[entry.id] else { continue }
                frozen.insert(String(entry.id))
                incoming.append(cache.events[cached])
                continue
            }
            var clean = row
            clean["row_id"] = nil
            let built = try outcome(clean, source: database)
            flags.append(built.flags)
            if let rowID = row["row_id"] {
                index[rowID] = RowEntry.encode(
                    hash: signature, flags: built.flags,
                    id: built.event.map { $0.sourceEventID ?? RowEntry.withoutIdentity })
            }
            if let event = built.event {
                // Linha nova repetindo a mensagem de uma linha reaproveitada.
                if cache != nil, let id = event.sourceEventID, unchangedCount[Substring(id)] != nil { return nil }
                incoming.append(event)
            }
        }
        let events = try reconcileMessages(incoming, historicalEvents: historicalEvents, frozen: frozen)
        try validateIdentityPromotion(events: events, historicalEvents: historicalEvents)
        return Loaded(events: events, detail: statusDetail(flags), rows: index)
    }

    private static func responseEvidence(_ row: [String: String], source: URL, ownDate: Bool) throws
        -> (model: String, metadata: UsageMetadata) {
        var usage = row["raw_usage"].flatMap { JSONValue.parse(Data($0.utf8)) }.flatMap(JSONValue.object) ?? [:]
        var responseMetadata: [String: Any] = [:]
        for field in ["response_dimensions", "finish_reason", "num_tokens", "telemetry"] {
            if let encoded = row[field] {
                responseMetadata[field] = try JSONSerialization.jsonObject(
                    with: Data(encoded.utf8), options: [.fragmentsAllowed])
            }
        }
        if !responseMetadata.isEmpty { usage["responseMetadata"] = responseMetadata }
        if let encoded = row["node_metadata"],
           let node = JSONValue.object(JSONValue.parse(Data(encoded.utf8))) {
            let technical = node.filter { ["summarized_from", "num_tokens_preceding"].contains($0.key) }
            if !technical.isEmpty { usage["nodeMetadata"] = technical }
        }
        let evidence = effectiveModel(generation: row["generation_model"], session: row["session_model"],
                                      dimensions: responseMetadata["response_dimensions"] as? [[String: Any]])
        var metadata = try UsageMetadataCapture.capture(
            usage: usage, record: row, model: evidence.model, origin: evidence.origin,
            source: source, precision: ownDate ? "event" : "storage",
            dateField: ownDate ? "response_created_at" : "created_at")
        metadata.sessionModel = row["session_model"]
        return (evidence.model, metadata)
    }

    private static func responseDate(_ row: [String: String]) throws -> Date? {
        guard let value = row["response_created_at"] else { return nil }
        guard !["true", "false", "array", "object"].contains(row["response_date_type"] ?? ""),
              let date = JSONValue.date(value) ?? DatabaseUsage.date(value) else {
            throw LoaderError.message("Devin: horario proprio da resposta invalido; importacao interrompida.")
        }
        return date
    }
}
