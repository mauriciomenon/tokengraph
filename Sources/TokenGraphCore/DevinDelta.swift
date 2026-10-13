import Foundation

/// Recarga do Devin sem reler o banco inteiro (2,5 GB, ~92 mil linhas, aberto e em uso). Cada sessao tem
/// `last_activity_at`, que acompanha todas as mensagens dela. Com as marcas da leitura anterior, so se relem:
///   - linhas com `row_id` acima do maior visto (autoincrement: nunca reaparece id menor);
///   - todas as linhas das sessoes cuja marca mudou (atividade, modelo, pasta, modo, backend);
///   - linhas cuja impressao digital do conteudo bruto mudou (`tg_fp`, ver `SQLiteFingerprint`): pega edicao em
///     linha antiga mesmo sem mexer na atividade da sessao;
///   - linhas que o cache nao reencontra por identidade.
/// O resto vem do cache. Qualquer sinal de remocao, sessao sem registro, cache sem impressoes digitais ou marca
/// antiga demais volta a leitura completa. Marcas e impressoes ficam em `devinRows` sob chaves reservadas
/// (prefixo U+001F).
extension DevinLoader {
    /// Releitura completa de seguranca, so como cinto e suspensorio: a edicao de linha antiga ja e pega a cada
    /// recarga pela impressao digital do conteudo.
    static let fullReadInterval: TimeInterval = 86_400
    /// Acima disso a lista de sessoes ou de linhas sem identidade nao compensa: leitura completa.
    static let deltaListLimit = 400

    static let marksPrefix = "\u{1F}"
    private static let marksKey = "\u{1F}marks"
    private static let sessionPrefix = "\u{1F}s:"
    private static let fingerprintPrefix = "\u{1F}fp:"
    private static let fingerprintMarker = "\u{1F}fp:v"
    /// Linhas por pedaco gravado (cada pedaco e uma chave de `devinRows`).
    private static let fingerprintChunk = 1_024
    /// Chave auxiliar de linha-sombra: assinatura que veio do cache, sem os campos da fonte.
    static let shadowSignatureKey = "\u{1F}hash"

    /// O que se sabe da fonte numa leitura: maior `row_id`, quantas linhas havia ate ele e a marca de cada sessao.
    struct SourceState: Equatable {
        var maxRowID: Int
        var nodeCount: Int
        var sessions: [String: String]
        /// Quando a ultima leitura COMPLETA aconteceu (segundos desde 1970).
        var fullAt: Double
        /// Impressao digital do conteudo bruto de cada linha (`row_id` -> `tg_fp`).
        var fingerprints: [Int: UInt64] = [:]

        func encoded() -> [String: String] {
            var out = [DevinLoader.marksKey: "\(maxRowID)|\(nodeCount)|\(fullAt)"]
            for (id, mark) in sessions { out[DevinLoader.sessionPrefix + id] = mark }
            out[DevinLoader.fingerprintMarker] = "1"
            var chunks: [Int: [String]] = [:]
            for (row, value) in fingerprints {
                chunks[row / DevinLoader.fingerprintChunk, default: []].append("\(row):\(String(value, radix: 16))")
            }
            for (chunk, items) in chunks {
                out[DevinLoader.fingerprintPrefix + String(chunk)] = items.joined(separator: ",")
            }
            return out
        }

        init(maxRowID: Int, nodeCount: Int, sessions: [String: String], fullAt: Double,
             fingerprints: [Int: UInt64] = [:]) {
            self.maxRowID = maxRowID
            self.nodeCount = nodeCount
            self.sessions = sessions
            self.fullAt = fullAt
            self.fingerprints = fingerprints
        }

        init?(_ rows: [String: String]?) {
            guard let rows, let head = rows[DevinLoader.marksKey] else { return nil }
            let parts = head.split(separator: "|")
            guard parts.count == 3, let max = Int(parts[0]), let count = Int(parts[1]),
                let full = Double(parts[2]) else { return nil }
            maxRowID = max
            nodeCount = count
            fullAt = full
            sessions = [:]
            for (key, value) in rows where key.hasPrefix(DevinLoader.sessionPrefix) {
                sessions[String(key.dropFirst(DevinLoader.sessionPrefix.count))] = value
            }
            // Cache sem impressoes digitais (versao anterior): sem como vigiar edicao, leitura completa.
            guard rows[DevinLoader.fingerprintMarker] != nil else { return nil }
            fingerprints = [:]
            for (key, value) in rows where key.hasPrefix(DevinLoader.fingerprintPrefix)
                && key != DevinLoader.fingerprintMarker {
                for item in value.split(separator: ",") {
                    let parts = item.split(separator: ":")
                    guard parts.count == 2, let row = Int(parts[0]), let hash = UInt64(parts[1], radix: 16) else {
                        return nil
                    }
                    fingerprints[row] = hash
                }
            }
        }
    }

    /// A leitura completa de seguranca venceu? O cache so deixa o carregador rodar quando a fonte mudou; sem
    /// isto o prazo so seria conferido na proxima mudanca da fonte, que pode demorar.
    static func safetyReadDue(_ snapshot: UsageSnapshot, now: Date) -> Bool {
        guard let state = SourceState(snapshot.devinRows) else { return false }
        return now.timeIntervalSince1970 - state.fullAt >= fullReadInterval
    }

    /// Linhas e marcas separadas: o indice por linha nao carrega as chaves reservadas.
    static func withoutMarks(_ rows: [String: String]) -> [String: String] {
        rows.filter { !$0.key.hasPrefix(marksPrefix) }
    }

    /// Estado atual da fonte, ou nil se o schema nao permite o caminho incremental (sem `row_id`, sem
    /// `last_activity_at`) ou se ha mensagem de sessao sem registro (nao tem marca para vigiar).
    static func captureState(_ snapshot: SQLite.ReadSession, fullAt: Double) throws -> SourceState? {
        let messageColumns = Set(
            try SQLite.query(snapshot, sql: "PRAGMA table_info(message_nodes)").compactMap { $0["name"] })
        let sessionColumns = Set(
            try SQLite.query(snapshot, sql: "PRAGMA table_info(sessions)").compactMap { $0["name"] })
        guard messageColumns.contains("row_id"), sessionColumns.isSuperset(of: ["id", "last_activity_at"]) else {
            return nil
        }
        // Maior id e contagem na mesma consulta: o par e coerente mesmo com o Devin gravando.
        guard let stats = try SQLite.query(
            snapshot, sql: "SELECT COALESCE(MAX(row_id),0) AS top, COUNT(*) AS total FROM message_nodes").first,
            let top = stats["top"].flatMap(Int.init), let total = stats["total"].flatMap(Int.init) else { return nil }
        let markColumns = ["last_activity_at", "model", "working_directory", "agent_mode", "backend_type"]
            .filter(sessionColumns.contains)
        let rows = try SQLite.query(
            snapshot, sql: "SELECT id, \(markColumns.joined(separator: ", ")) FROM sessions")
        var sessions: [String: String] = [:]
        for row in rows {
            guard let id = row["id"] else { return nil }
            sessions[id] = signature(row)
        }
        let orphan = try SQLite.query(
            snapshot, sql: "SELECT 1 AS x FROM message_nodes WHERE session_id NOT IN (SELECT id FROM sessions) LIMIT 1")
        guard orphan.isEmpty else { return nil }
        // Nomes de coluna vao entre aspas na consulta: so os simples (o schema real so tem esses).
        let fingerprintColumns = messageColumns.subtracting(["row_id"]).sorted()
        guard !fingerprintColumns.isEmpty,
              fingerprintColumns.allSatisfy({ $0.allSatisfy { $0.isLetter || $0.isNumber || $0 == "_" } })
        else { return nil }
        var fingerprints: [Int: UInt64] = [:]
        let arguments = fingerprintColumns.map { "\"\($0)\"" }.joined(separator: ", ")
        try SQLite.forEachRow(
            snapshot,
            sql: """
                SELECT row_id AS r, \(SQLite.fingerprintFunction)(\(arguments)) AS f
                FROM message_nodes WHERE row_id <= CAST(? AS INTEGER)
                """,
            bind: [String(top)]
        ) { row in
            if let id = row["r"].flatMap(Int.init), let value = row["f"].flatMap(Int64.init) {
                fingerprints[id] = UInt64(bitPattern: value)
            }
        }
        return SourceState(
            maxRowID: top, nodeCount: total, sessions: sessions, fullAt: fullAt, fingerprints: fingerprints)
    }

    /// O que o plano incremental manda reler alem das linhas novas.
    struct RowDelta {
        var afterRowID: Int
        var sessions: [String]
        var rowIDs: [String]
    }

    /// Restricao da leitura de linhas: sempre limitada ao maior id visto na captura do estado.
    struct RowFilter {
        var maxRowID: Int?
        var delta: RowDelta?

        /// Trecho SQL (comeca com " AND") e seus parametros; vazio sem restricao.
        func clause() -> (sql: String, bind: [String]) {
            var sql = ""
            var bind: [String] = []
            if let top = maxRowID {
                sql += " AND m.row_id <= CAST(? AS INTEGER)"
                bind.append(String(top))
            }
            if let delta {
                var options = ["m.row_id > CAST(? AS INTEGER)"]
                bind.append(String(delta.afterRowID))
                if !delta.sessions.isEmpty {
                    options.append("m.session_id IN (\(Self.marks(delta.sessions.count, cast: false)))")
                    bind += delta.sessions
                }
                if !delta.rowIDs.isEmpty {
                    options.append("m.row_id IN (\(Self.marks(delta.rowIDs.count, cast: true)))")
                    bind += delta.rowIDs
                }
                sql += " AND (" + options.joined(separator: " OR ") + ")"
            }
            return (sql, bind)
        }

        private static func marks(_ count: Int, cast: Bool) -> String {
            Array(repeating: cast ? "CAST(? AS INTEGER)" : "?", count: count).joined(separator: ",")
        }
    }

    /// Plano de uma recarga incremental: estado novo, o que reler e as linhas que vem do cache.
    struct DeltaPlan {
        var state: SourceState
        var filter: RowFilter
        var shadows: [[String: String]]
    }

    /// Linhas-sombra (do cache) e lidas, na ordem do `row_id`: a montagem ve a mesma sequencia da leitura completa.
    static func merged(shadows: [[String: String]], fresh: [[String: String]]) -> [[String: String]] {
        guard !shadows.isEmpty else { return fresh }
        return (shadows + fresh).sorted { (Int($0["row_id"] ?? "") ?? 0) < (Int($1["row_id"] ?? "") ?? 0) }
    }

    /// Plano incremental, ou nil (leitura completa). Nao le mensagens: so as marcas das sessoes e contagens.
    static func deltaPlan(
        _ snapshot: SQLite.ReadSession, cache: UsageSnapshot, now: Date
    ) throws -> DeltaPlan? {
        guard let old = SourceState(cache.devinRows), now.timeIntervalSince1970 - old.fullAt < fullReadInterval,
            now.timeIntervalSince1970 >= old.fullAt,
            let stored = cache.devinRows.map(withoutMarks),
            let current = try captureState(snapshot, fullAt: old.fullAt),
            current.maxRowID >= old.maxRowID else { return nil }
        // Linha que sumiu da parte antiga muda a fusao das copias: leitura completa.
        let oldCount = try SQLite.query(
            snapshot, sql: "SELECT COUNT(*) AS n FROM message_nodes WHERE row_id <= CAST(? AS INTEGER)",
            bind: [String(old.maxRowID)]).first?["n"].flatMap(Int.init)
        guard oldCount == old.nodeCount else { return nil }
        // Linha trocada por outra (apagada e reinserida com id baixo) e linha cujo conteudo mudou: relidas.
        guard old.fingerprints.keys.allSatisfy({ current.fingerprints[$0] != nil }) else { return nil }
        let edited = Set(
            current.fingerprints.filter { $0.key <= old.maxRowID && old.fingerprints[$0.key] != $0.value }
                .map { String($0.key) })
        guard edited.count <= deltaListLimit else { return nil }
        let changed = current.sessions.filter { old.sessions[$0.key] != $0.value }.map(\.key).sorted()
        let withoutIdentity = stored.filter { RowEntry($0.value)?.id == Substring(RowEntry.withoutIdentity) }
            .map(\.key).sorted()
        guard changed.count <= deltaListLimit, withoutIdentity.count <= deltaListLimit else { return nil }
        // Linhas de sessoes alteradas e linhas sem identidade voltam da fonte; o resto vira linha-sombra.
        var reread = Set(withoutIdentity).union(edited)
        for session in changed {
            let ids = try SQLite.query(
                snapshot,
                sql: "SELECT row_id FROM message_nodes WHERE session_id = ? AND row_id <= CAST(? AS INTEGER)",
                bind: [session, String(current.maxRowID)])
            reread.formUnion(ids.compactMap { $0["row_id"] })
        }
        let shadows: [[String: String]] = stored.compactMap { key, text in
            guard !reread.contains(key), let entry = RowEntry(text) else { return nil }
            return ["row_id": key, shadowSignatureKey: String(entry.hash)]
        }
        let rowIDs = Array(Set(withoutIdentity).union(edited)).sorted()
        let filter = RowFilter(
            maxRowID: current.maxRowID,
            delta: RowDelta(afterRowID: old.maxRowID, sessions: changed, rowIDs: rowIDs))
        return DeltaPlan(state: current, filter: filter, shadows: shadows)
    }

    /// Trechos da consulta de linhas que dependem do schema do banco.
    struct RowColumns {
        var identity: String
        /// Chave estavel da linha para a assinatura incremental; sem ela, so o caminho completo.
        var row: String
        /// Contexto da sessao, quando o schema traz: pasta, modo do agente e backend.
        var sessionContext: String
        var nodeMetadata: String
    }

    static func rowColumns(_ snapshot: SQLite.ReadSession) throws -> RowColumns {
        let messageColumns = Set(
            try SQLite.query(snapshot, sql: "PRAGMA table_info(message_nodes)").compactMap { $0["name"] })
        let sessionColumns = Set(
            try SQLite.query(snapshot, sql: "PRAGMA table_info(sessions)").compactMap { $0["name"] })
        guard messageColumns.isSuperset(of: ["session_id", "chat_message", "created_at"]),
            sessionColumns.isSuperset(of: ["id", "model"])
        else {
            throw LoaderError.message("Devin: schema do banco nao suportado.")
        }
        let context = [("working_directory", "cwd"), ("agent_mode", "agent_mode"), ("backend_type", "backend_type")]
            .map { column, alias in sessionColumns.contains(column) ? "s.\(column) AS \(alias)," : "" }
            .joined(separator: " ")
        return RowColumns(
            identity: ["id", "node_id"].first(where: messageColumns.contains).map { "m.\($0)" } ?? "NULL",
            row: messageColumns.contains("row_id") ? "m.row_id" : "NULL",
            sessionContext: context,
            nodeMetadata: messageColumns.contains("metadata")
                ? "CASE WHEN json_valid(m.metadata) THEN json_remove(m.metadata,'$.extensions') END" : "NULL")
    }
}
