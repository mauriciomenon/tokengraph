import Darwin
import Foundation
import SQLite3

extension UsageArchive {
    /// Quanto da metadata de cada evento a leitura mantem na memoria.
    enum MetadataScope {
        /// Tudo, para reconciliar fontes e testes.
        case full
        /// Sem o JSON bruto da fonte: snapshot que pode ser regravado.
        case withoutRawEvidence
    }

    /// Linhas ativas da ferramenta lidas das fontes atuais (fora de importacao legada).
    static func hasCurrentEvents(at url: URL, tool: ToolID) throws -> Bool {
        guard FileManager.default.fileExists(atPath: url.path) else { return false }
        return try withDatabase(url, writing: false) { database, _ in
            let statement = try prepare(database, """
                SELECT 1 FROM usage_events WHERE tool=?1 AND legacy_import IS NULL AND superseded_by IS NULL LIMIT 1
                """)
            defer { sqlite3_finalize(statement) }
            bindText(statement, 1, tool.rawValue)
            return sqlite3_step(statement) == SQLITE_ROW
        }
    }

    static func load(at url: URL) throws -> UsageSnapshot? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        return try withDatabase(url, writing: false) { database, deadline in
            try execute(database, "BEGIN")
            defer { rollback(database) }
            guard let descriptor = try descriptor(database) else { return nil }
            var snapshot = try decodeDescriptor(descriptor.0)
            snapshot.events = try readEvents(
                database,
                sql: """
                    SELECT \(leanEventColumns) FROM usage_events WHERE active_generation=? ORDER BY active_order
                    """, bind: descriptor.1, deadline: deadline, metadata: .withoutRawEvidence)
            if let expected = snapshot.activeEventCount, expected != snapshot.events.count {
                throw Failure.corrupt("Contagem do snapshot diverge do descritor")
            }
            try requireValidRawEvidence(database, generation: descriptor.1)
            snapshot.matchesArchive = snapshot.version == UsageSnapshot.currentVersion
            return snapshot
        }
    }

    /// A evidencia bruta (`rawUsageJSON`, `sourceUsageJSON`) e texto JSON que tem de ser um
    /// objeto. A abertura do banco nao devolve esses textos, entao a conferencia roda no
    /// proprio SQLite (em C, sem materializar cada linha em Swift) em vez de interpretar o
    /// JSON de 240 mil linhas so para descarta-lo.
    static func requireValidRawEvidence(_ database: OpaquePointer, generation: String?) throws {
        func broken(_ field: String) -> String {
            let text = "json_extract(metadata_json,'$.\(field)')"
            return """
                (\(text) IS NOT NULL
                  AND CASE WHEN json_valid(\(text)) THEN json_type(\(text))!='object' ELSE 1 END)
                """
        }
        let statement = try prepare(
            database,
            """
            SELECT EXISTS(SELECT 1 FROM usage_events WHERE active_generation=?
              AND (\(broken("rawUsageJSON")) OR \(broken("sourceUsageJSON"))))
            """)
        defer { sqlite3_finalize(statement) }
        bindText(statement, 1, generation)
        guard sqlite3_step(statement) == SQLITE_ROW else { throw databaseError(database) }
        if sqlite3_column_int(statement, 0) != 0 { throw Failure.invalidEvent }
    }

    static func events(
        at url: URL, tools: Set<ToolID>? = nil, excludingLegacy: Bool = false, metadata scope: MetadataScope = .full
    ) throws
        -> [TokenEvent] {
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw Failure.sqlite("Arquivo historico ausente")
        }
        if tools?.isEmpty == true { return [] }
        let selected = tools?.map(\.rawValue).sorted() ?? []
        let parameters = Array(repeating: "?", count: selected.count).joined(separator: ",")
        let filter = selected.isEmpty ? "" : " AND tool IN (\(parameters))"
        return try withDatabase(url, writing: false) { database, deadline in
            let legacyFilter: String
            if excludingLegacy, try columns(database, table: "usage_events").contains("legacy_import") {
                if try columns(database, table: "usage_legacy_imports").contains("snapshot") {
                    legacyFilter =
                        " " + """
                            AND (legacy_import IS NULL OR legacy_import IN(
                              SELECT path FROM usage_legacy_imports
                              WHERE json_extract(CAST(snapshot AS TEXT),'$.version')>=8))
                            """
                } else {
                    legacyFilter = " AND legacy_import IS NULL"
                }
            } else {
                legacyFilter = ""
            }
            return try readEvents(
                database,
                sql: """
                    SELECT \(eventColumns) FROM usage_events
                    WHERE superseded_by IS NULL\(filter)\(legacyFilter) ORDER BY tool,event_date,event_key
                    """, bindings: selected, deadline: deadline, metadata: scope)
        }
    }

    static func descriptor(_ database: OpaquePointer) throws -> (Data, String)? {
        let statement = try prepare(database, "SELECT snapshot,generation FROM import_state WHERE id=1")
        defer { sqlite3_finalize(statement) }
        let result = sqlite3_step(statement)
        if result == SQLITE_DONE { return nil }
        guard result == SQLITE_ROW, let generation = text(statement, 1) else {
            throw databaseError(database)
        }
        return (try data(statement, column: 0), generation)
    }

    static func decodeDescriptor(_ data: Data) throws -> UsageSnapshot {
        struct Header: Decodable { var version: Int }
        let version = try JSONDecoder().decode(Header.self, from: data).version
        guard (4...UsageSnapshot.currentVersion).contains(version) else {
            throw Failure.schema(Int32(clamping: version))
        }
        let snapshot = try JSONDecoder().decode(UsageSnapshot.self, from: data)
        if let count = snapshot.activeEventCount, count < 0 {
            throw Failure.corrupt("Contagem negativa no descritor")
        }
        return snapshot
    }

    static func eventCount(_ database: OpaquePointer, generation: String) throws -> Int {
        let statement = try prepare(database, "SELECT COUNT(*) FROM usage_events WHERE active_generation=?")
        defer { sqlite3_finalize(statement) }
        bindText(statement, 1, generation)
        guard sqlite3_step(statement) == SQLITE_ROW else {
            try Task.checkCancellation()
            throw databaseError(database)
        }
        return Int(sqlite3_column_int64(statement, 0))
    }

    static func readEvents(
        _ database: OpaquePointer, sql: String, bind: String? = nil, bindings: [String] = [],
        deadline: SuspendingClock.Instant, retainEvents: Bool = true, metadata scope: MetadataScope = .full
    ) throws -> [TokenEvent] {
        let statement = try prepare(database, sql)
        defer { sqlite3_finalize(statement) }
        if let bind { bindText(statement, 1, bind) }
        for (index, value) in bindings.enumerated() { bindText(statement, Int32(index + 1), value) }
        var events: [TokenEvent] = []
        var interner = StringInterner()
        let decoder = JSONDecoder()
        while true {
            try Task.checkCancellation()
            guard SuspendingClock.now < deadline else {
                throw Failure.timeout("Tempo limite ao ler historico")
            }
            let result = sqlite3_step(statement)
            if result == SQLITE_DONE { return events }
            guard result == SQLITE_ROW else { throw databaseError(database) }
            var event = try readEvent(statement, decoder: decoder, metadata: scope)
            // Leitura que fica na memoria (snapshot do cache): textos repetidos compartilham uma copia.
            if scope == .withoutRawEvidence { event.intern(with: &interner) }
            if retainEvents { events.append(event) }
        }
    }

    static func readEvent(
        _ statement: OpaquePointer, decoder: JSONDecoder, metadata scope: MetadataScope = .full
    ) throws -> TokenEvent {
        guard let toolText = text(statement, 1), let model = text(statement, 2) else {
            throw Failure.invalidEvent
        }
        guard let tool = ToolID(rawValue: toolText) else {
            throw Failure.sqlite("Ferramenta do historico nao suportada; arquivo preservado")
        }
        try validateEventColumns(statement)
        let dateType = sqlite3_column_type(statement, 0)
        guard dateType == SQLITE_FLOAT || dateType == SQLITE_INTEGER else { throw Failure.invalidEvent }
        let timestamp = sqlite3_column_double(statement, 0)
        let input = Int(sqlite3_column_int64(statement, 3))
        let output = Int(sqlite3_column_int64(statement, 4))
        let cache = Int(sqlite3_column_int64(statement, 5))
        let total = Int(sqlite3_column_int64(statement, 6))
        guard timestamp.isFinite, input >= 0, output >= 0, cache >= 0, total >= 0 else {
            throw Failure.invalidEvent
        }
        let date = Date(timeIntervalSinceReferenceDate: timestamp)
        guard date >= Date.distantPast, date <= Date.distantFuture else { throw Failure.invalidEvent }
        let unixType = sqlite3_column_type(statement, 12)
        guard unixType == SQLITE_FLOAT || unixType == SQLITE_INTEGER else { throw Failure.invalidEvent }
        let unixTimestamp = sqlite3_column_double(statement, 12)
        let tolerance = max(0.000002, max(timestamp.ulp, unixTimestamp.ulp))
        guard unixTimestamp.isFinite, abs(unixTimestamp - date.timeIntervalSince1970) <= tolerance else {
            throw Failure.invalidEvent
        }
        let metadata = try text(statement, 11).map {
            try decoder.decode(UsageMetadata.self, from: Data($0.utf8))
        }
        let fallback =
            sqlite3_column_type(statement, 9) == SQLITE_NULL
            ? nil : sqlite3_column_int(statement, 9) != 0
        var event = TokenEvent(
            date: date, tool: tool, model: model,
            input: input, output: output, cache: cache, total: total, provider: text(statement, 7),
            qualifiedModel: text(statement, 8), modelFallback: fallback,
            sourceEventID: text(statement, 10), metadata: metadata)
        // O que esta gravado vale como esta: o filtro de nome de modelo do `init` e para leitores de fonte.
        // Trocar o modelo aqui mudaria a identidade (fingerprint) da linha e quebraria o reaproveitamento e a
        // aposentadoria das linhas antigas. As telas (`UsageDisplayHistory`) mantem o filtro.
        event.model = model
        // Evidencia que a leitura nao vai devolver nao precisa ser interpretada de novo: ja foi
        // validada na gravacao, e ler o JSON bruto de cada linha era mais da metade do tempo de
        // abrir o banco. O que a leitura devolve continua validado.
        if scope == .withoutRawEvidence { event.dropRawEvidence() }
        try UsageEventValidation.validate(event)
        return event
    }
    static func validateEventColumns(_ statement: OpaquePointer) throws {
        guard (3...6).allSatisfy({ sqlite3_column_type(statement, Int32($0)) == SQLITE_INTEGER }) else {
            throw Failure.invalidEvent
        }
        if sqlite3_column_type(statement, 9) != SQLITE_NULL {
            guard sqlite3_column_type(statement, 9) == SQLITE_INTEGER,
                [0, 1].contains(sqlite3_column_int(statement, 9))
            else { throw Failure.invalidEvent }
        }
    }

}

extension UsageArchive {
    /// So o descritor do banco (estados das ferramentas, data da gravacao), sem ler as
    /// centenas de milhares de linhas. Serve para a tela abrir com dados enquanto o
    /// snapshot completo ainda carrega.
    static func loadDescriptorOnly(at url: URL) throws -> UsageSnapshot? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        return try withDatabase(url, writing: false) { database, _ in
            guard let descriptor = try descriptor(database) else { return nil }
            return try decodeDescriptor(descriptor.0)
        }
    }
}
