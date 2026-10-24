import Foundation
import SQLite3

/// Historico exibido nas telas, mantido em memoria e atualizado so com o que
/// mudou no banco (`change_seq`), em vez de reler as centenas de milhares de
/// linhas a cada recarga. A ordem e a mesma da leitura completa
/// (`ORDER BY tool,event_date,event_key`), comparada byte a byte como o SQLite.
final class UsageDisplayHistory: @unchecked Sendable {
    struct Key: Equatable {
        let tool: String
        let date: Double
        let eventKey: String

        /// Mesma ordem do SQLite: texto por bytes (colacao BINARY), data numerica.
        static func precedes(_ lhs: Key, _ rhs: Key) -> Bool {
            if lhs.tool != rhs.tool { return lhs.tool.utf8.lexicographicallyPrecedes(rhs.tool.utf8) }
            if lhs.date != rhs.date { return lhs.date < rhs.date }
            return lhs.eventKey.utf8.lexicographicallyPrecedes(rhs.eventKey.utf8)
        }
    }

    struct Row {
        let key: Key
        let event: TokenEvent
        let active: Bool
    }

    /// Chaves das linhas guardadas, na ordem dos eventos, so para intercalar o delta. A ferramenta vem do
    /// proprio evento; o `event_key` fica num bloco contiguo de bytes: uma String por linha custava ~30 MB.
    struct StoredKeys {
        var dates: [Double] = []
        var bytes: [UInt8] = []
        /// Fim (exclusivo) de cada chave em `bytes`.
        var ends: [Int] = []

        init() {}

        init(_ keys: some Collection<Key>) {
            dates.reserveCapacity(keys.count)
            ends.reserveCapacity(keys.count)
            for key in keys { append(key) }
        }

        mutating func append(_ key: Key) {
            dates.append(key.date)
            bytes.append(contentsOf: key.eventKey.utf8)
            ends.append(bytes.count)
        }

        mutating func append(from other: StoredKeys, at index: Int) {
            dates.append(other.dates[index])
            bytes.append(contentsOf: other.eventKey(at: index))
            ends.append(bytes.count)
        }

        func eventKey(at index: Int) -> ArraySlice<UInt8> {
            bytes[(index == 0 ? 0 : ends[index - 1])..<ends[index]]
        }
    }

    private let lock = NSLock()
    private var events: [TokenEvent] = []
    private var keys = StoredKeys()
    private var seq: Int64?
    /// Inode do banco na ultima leitura: o `seq` so e cursor valido para o mesmo arquivo.
    private var fileIdentity: UInt64?
    /// De onde vem o delta: as telas leem so as colunas exibidas; o historico de reconciliacao
    /// (`UsageArchive.reconciliationChanges`) le os metadados completos das ferramentas que reconciliam.
    private let changes: @Sendable (URL, Int64?) throws -> UsageArchive.DisplayDelta

    init(changes: @escaping @Sendable (URL, Int64?) throws -> UsageArchive.DisplayDelta = UsageArchive.displayChanges) {
        self.changes = changes
    }

    func read(at url: URL) throws -> [TokenEvent] {
        lock.lock()
        defer { lock.unlock() }
        // O contador `change_seq` so vale para o MESMO arquivo: a recuperacao de um backup grava o banco por
        // escrita atomica (inode novo) e o contador pode voltar ao mesmo numero com gravacoes novas. Arquivo
        // trocado desde a ultima leitura, ou durante esta, faz a leitura completa.
        var before = UsageCache.stamp(for: url)?.fileIdentity
        var delta = try changes(url, before != nil && before == fileIdentity ? seq : nil)
        var after = UsageCache.stamp(for: url)?.fileIdentity
        // Arquivo trocado durante a leitura (inclusive a completa): le tudo de novo ate o inode ficar
        // estavel, senao os eventos do arquivo antigo ficariam guardados com o inode do novo.
        var attempts = 0
        while after != before {
            attempts += 1
            guard attempts <= 3 else { throw UsageArchive.Failure.sqlite("Banco trocado durante a leitura") }
            before = after
            delta = try changes(url, nil)
            after = UsageCache.stamp(for: url)?.fileIdentity
        }
        fileIdentity = after
        if delta.full, let built = delta.built {
            keys = built.keys
            events = built.events
        } else if delta.full {
            keys = StoredKeys(delta.rows.lazy.map(\.key))
            events = delta.rows.map(\.event)
        } else if !delta.rows.isEmpty || !delta.removed.isEmpty {
            merge(delta.rows, removed: delta.removed)
        }
        seq = delta.seq
        return events
    }

    /// Tira as chaves alteradas ou removidas e intercala as linhas ativas novas,
    /// as duas listas ja ordenadas: custo linear, sem reordenar tudo.
    private func merge(_ rows: [Row], removed: Set<String>) {
        // Chaves alteradas ou removidas por hash dos bytes: conferir cada linha guardada nao aloca nada.
        var touched: [Int: [[UInt8]]] = [:]
        // Direto dos bytes (sem passar por Set<String>, que juntaria chaves Unicode equivalentes).
        for key in Array(removed) + rows.map(\.key.eventKey) {
            let bytes = Array(key.utf8)
            let hash = Self.hash(bytes[...])
            if touched[hash]?.contains(bytes) != true { touched[hash, default: []].append(bytes) }
        }
        func isTouched(_ index: Int) -> Bool {
            guard !touched.isEmpty else { return false }
            let slice = keys.eventKey(at: index)
            return touched[Self.hash(slice)]?.contains { $0.elementsEqual(slice) } ?? false
        }
        let incoming = rows.filter(\.active).sorted { Key.precedes($0.key, $1.key) }
        var mergedKeys = StoredKeys()
        var mergedEvents: [TokenEvent] = []
        mergedKeys.dates.reserveCapacity(events.count + incoming.count)
        mergedKeys.ends.reserveCapacity(events.count + incoming.count)
        mergedKeys.bytes.reserveCapacity(keys.bytes.count)
        mergedEvents.reserveCapacity(events.count + incoming.count)
        var next = incoming.startIndex
        for index in events.indices where !isTouched(index) {
            while next < incoming.endIndex, precedes(incoming[next].key, stored: index) {
                mergedKeys.append(incoming[next].key)
                mergedEvents.append(incoming[next].event)
                next += 1
            }
            mergedKeys.append(from: keys, at: index)
            mergedEvents.append(events[index])
        }
        for row in incoming[next...] {
            mergedKeys.append(row.key)
            mergedEvents.append(row.event)
        }
        keys = mergedKeys
        events = mergedEvents
    }

    private static func hash(_ bytes: ArraySlice<UInt8>) -> Int {
        bytes.withUnsafeBytes { buffer in
            var hasher = Hasher()
            hasher.combine(bytes: buffer)
            return hasher.finalize()
        }
    }

    /// `Key.precedes` contra uma linha guardada: mesma ordem do SQLite (texto por bytes, data numerica).
    private func precedes(_ key: Key, stored index: Int) -> Bool {
        let tool = events[index].tool.rawValue
        if key.tool != tool { return key.tool.utf8.lexicographicallyPrecedes(tool.utf8) }
        if key.date != keys.dates[index] { return key.date < keys.dates[index] }
        return key.eventKey.utf8.lexicographicallyPrecedes(keys.eventKey(at: index))
    }
}

extension UsageArchive {
    struct DisplayDelta {
        var full: Bool
        var rows: [UsageDisplayHistory.Row]
        var removed: Set<String>
        var seq: Int64?
        /// Leitura completa das telas ja montada nos vetores guardados (sem `rows`): as linhas e os vetores
        /// finais nao existem ao mesmo tempo (~100 MB a menos no pico da abertura).
        var built: (events: [TokenEvent], keys: UsageDisplayHistory.StoredKeys)?
    }

    /// Linhas para as telas sem decodificar o JSON de metadata: so os campos
    /// exibidos, das colunas virtuais. Sem `since` (ou com contador recuado,
    /// como depois de recuperar um backup) le tudo; com `since`, so o alterado.
    static func displayChanges(at url: URL, since: Int64?) throws -> DisplayDelta {
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw Failure.sqlite("Arquivo historico ausente")
        }
        return try withDatabase(url, writing: false) { database, deadline in
            try execute(database, "BEGIN")
            defer { rollback(database) }
            let tracked = try tableExists(database, "usage_change_state")
            let seq = tracked ? try changeSeq(database) : nil
            // A coluna derivada so e criada na abertura de escrita: banco de versao anterior lido pelo
            // atalho somente leitura ainda nao a tem (origem vazia ate a migracao, sem erro).
            let origin = try Self.columns(database, table: "usage_events").contains("usage_origin")
                ? "usage_origin" : "NULL"
            let columns = """
                event_key,tool,model,input_tokens,output_tokens,cache_tokens,total_tokens,provider,
                qualified_model,model_fallback,source_event_id,reference_date,event_date,
                effective_model,time_precision,superseded_by IS NULL,\(origin)
                """
            if let since, let seq, seq >= since {
                let rows = try displayRows(
                    database, sql: "SELECT \(columns) FROM usage_events WHERE change_seq>?",
                    since: since, deadline: deadline)
                let removed = try removedKeys(database, since: since)
                return DisplayDelta(full: false, rows: rows, removed: removed, seq: seq)
            }
            // Leitura completa: so linhas ativas, montadas direto nos vetores guardados.
            var events: [TokenEvent] = []
            var keys = UsageDisplayHistory.StoredKeys()
            try forEachDisplayRow(
                database,
                sql: """
                    SELECT \(columns) FROM usage_events WHERE superseded_by IS NULL
                    ORDER BY tool,event_date,event_key
                    """,
                since: nil, deadline: deadline
            ) { key, event, _ in
                keys.append(key)
                events.append(event)
            }
            return DisplayDelta(full: true, rows: [], removed: [], seq: seq, built: (events, keys))
        }
    }

    static func tableExists(_ database: OpaquePointer, _ name: String) throws -> Bool {
        let statement = try prepare(database, "SELECT 1 FROM sqlite_master WHERE type='table' AND name=?")
        defer { sqlite3_finalize(statement) }
        bindText(statement, 1, name)
        let result = sqlite3_step(statement)
        guard result == SQLITE_ROW || result == SQLITE_DONE else { throw databaseError(database) }
        return result == SQLITE_ROW
    }

    static func changeSeq(_ database: OpaquePointer) throws -> Int64 {
        let statement = try prepare(database, "SELECT seq FROM usage_change_state WHERE id=1")
        defer { sqlite3_finalize(statement) }
        guard sqlite3_step(statement) == SQLITE_ROW else { throw databaseError(database) }
        return sqlite3_column_int64(statement, 0)
    }

    static func removedKeys(_ database: OpaquePointer, since: Int64) throws -> Set<String> {
        let statement = try prepare(database, "SELECT event_key FROM usage_removed_keys WHERE seq>?")
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_int64(statement, 1, since)
        var keys = Set<String>()
        while true {
            let result = sqlite3_step(statement)
            if result == SQLITE_DONE { return keys }
            guard result == SQLITE_ROW, let key = text(statement, 0) else { throw databaseError(database) }
            keys.insert(key)
        }
    }

    private static func displayRows(
        _ database: OpaquePointer, sql: String, since: Int64?, deadline: SuspendingClock.Instant
    ) throws -> [UsageDisplayHistory.Row] {
        var rows: [UsageDisplayHistory.Row] = []
        try forEachDisplayRow(database, sql: sql, since: since, deadline: deadline) { key, event, active in
            rows.append(.init(key: key, event: event, active: active))
        }
        return rows
    }

    private static func forEachDisplayRow(
        _ database: OpaquePointer, sql: String, since: Int64?, deadline: SuspendingClock.Instant,
        _ body: (UsageDisplayHistory.Key, TokenEvent, Bool) -> Void
    ) throws {
        let statement = try prepare(database, sql)
        defer { sqlite3_finalize(statement) }
        if let since { sqlite3_bind_int64(statement, 1, since) }
        var interner = StringInterner()
        while true {
            try Task.checkCancellation()
            guard SuspendingClock.now < deadline else { throw Failure.timeout("Tempo limite ao ler historico") }
            let result = sqlite3_step(statement)
            if result == SQLITE_DONE { return }
            guard result == SQLITE_ROW else { throw databaseError(database) }
            guard let key = text(statement, 0), let toolText = text(statement, 1),
                  let model = text(statement, 2)
            else { throw Failure.invalidEvent }
            guard let tool = ToolID(rawValue: toolText) else {
                throw Failure.sqlite("Ferramenta do historico nao suportada; arquivo preservado")
            }
            let effective = text(statement, 13)
            let precision = text(statement, 14)
            let fallback = sqlite3_column_type(statement, 9) == SQLITE_NULL ? nil : sqlite3_column_int(statement, 9) != 0
            var event = TokenEvent(
                date: Date(timeIntervalSinceReferenceDate: sqlite3_column_double(statement, 11)), tool: tool,
                model: model, input: Int(sqlite3_column_int64(statement, 3)),
                output: Int(sqlite3_column_int64(statement, 4)), cache: Int(sqlite3_column_int64(statement, 5)),
                total: Int(sqlite3_column_int64(statement, 6)), provider: text(statement, 7),
                qualifiedModel: text(statement, 8), modelFallback: fallback, sourceEventID: text(statement, 10))
            event.setDisplayMetadata(effectiveModel: effective, timePrecision: precision, usageOrigin: text(statement, 16))
            event.intern(with: &interner)
            body(
                .init(tool: toolText, date: sqlite3_column_double(statement, 12), eventKey: key),
                event, sqlite3_column_int(statement, 15) != 0)
        }
    }
}
