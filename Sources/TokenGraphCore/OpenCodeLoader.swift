import Foundation

// Funcoes comuns aos leitores de bancos: contadores validados, schema e datas.
enum DatabaseUsage {
    static func columns(_ database: URL, table: String) throws -> Set<String> {
        precondition(["sessions", "session_model_usage", "message", "session"].contains(table))
        return Set(try SQLite.query(database, sql: "PRAGMA table_info(\(table))").compactMap { $0["name"] })
    }

    static func count(_ value: Any?) throws -> Int {
        guard let value, !(value is NSNull) else { return 0 }
        guard let number = JSONValue.int(value), number >= 0 else {
            throw LoaderError.message("Contador de consumo invalido.")
        }
        return number
    }

    static func sum(_ values: [Int]) throws -> Int {
        try values.reduce(0) { current, value in
            let sum = current.addingReportingOverflow(value)
            guard !sum.overflow else { throw LoaderError.message("Contador de consumo excede o limite.") }
            return sum.partialValue
        }
    }

    static func date(_ value: String?) -> Date? {
        guard let value, let number = Double(value), number.isFinite, number > 0 else { return nil }
        return JSONValue.date(number)
    }
}

enum OpenCodeLoader {
    static func load(root: URL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent(".local/share/opencode")) throws -> [TokenEvent] {
        guard FileManager.default.fileExists(atPath: root.path) else { return [] }
        let databases = try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
            .filter { UsageSources.accepts($0, tool: .opencode, in: root) }
            .sorted {
                let left = $0.lastPathComponent
                let right = $1.lastPathComponent
                return (left == "opencode.db" ? 0 : 1, left) < (right == "opencode.db" ? 0 : 1, right)
            }
        var collected = CollectedUsage()
        for database in databases {
            do {
                let snapshot = try SQLite.onlineBackup(of: database)
                defer {
                    do {
                        try FileManager.default.removeItem(at: snapshot.deletingLastPathComponent())
                    } catch {
                        AppLog.loader.notice("OpenCode: falha ao remover snapshot temporario.")
                    }
                }
                try collected.readDatabase(snapshot)
            } catch {
                // O contrato publico nao informa sucesso parcial; a falha deve ser explicita.
                throw LoaderError.message(
                    "OpenCode: falha na fonte \(database.lastPathComponent); importacao incompleta. "
                        + error.localizedDescription
                )
            }
        }
        try collected.readLegacy(root)
        return try collected.reconcile()
    }

    private struct CollectedUsage {
        var events: [TokenEvent] = []
        var seen = Set<String>()
        var covered = Set<String>()
        var aggregates: [String: [String: String]] = [:]

        mutating func readDatabase(_ snapshot: URL) throws {
            let columns = try DatabaseUsage.columns(snapshot, table: "message")
            if !columns.isEmpty {
                guard columns.isSuperset(of: ["id", "session_id", "data"]) else {
                    throw LoaderError.message("Schema de message nao suportado.")
                }
                try readMessages(snapshot)
            }
            let sessionColumns = try DatabaseUsage.columns(snapshot, table: "session")
            if sessionColumns.isSuperset(of: ["id", "tokens_input", "tokens_output", "time_updated"]) {
                let fields = [
                    "id", "model", "time_updated", "tokens_input", "tokens_output", "tokens_reasoning",
                    "tokens_cache_read", "tokens_cache_write"
                ]
                let select = fields.map { sessionColumns.contains($0) ? $0 : "NULL AS \($0)" }.joined(
                    separator: ",")
                for row in try SQLite.query(snapshot, sql: "SELECT \(select) FROM session")
                    where aggregates[row["id"] ?? ""] == nil {
                    aggregates[row["id"] ?? ""] = row
                }
            } else if columns.isEmpty {
                throw LoaderError.message("Schema OpenCode nao suportado.")
            }
        }

        mutating func readMessages(_ snapshot: URL) throws {
            try SQLite.forEachRow(snapshot, sql: "SELECT id,session_id,data FROM message") { row in
                guard let raw = row["data"], let data = raw.data(using: .utf8),
                      let object = JSONValue.object(JSONValue.parse(data)) else {
                    throw LoaderError.message("Mensagem OpenCode com JSON invalido.")
                }
                guard let event = try event(object) else { return }
                covered.insert(row["session_id"] ?? "")
                if seen.insert(row["id"] ?? "").inserted { events.append(event) }
            }
        }

        mutating func readLegacy(_ root: URL) throws {
            for file in try FileWalker.filesChecked(
                in: root.appendingPathComponent("storage/message"), extensions: ["json"]) {
                guard UsageSources.accepts(file, tool: .opencode, in: root) else { continue }
                let object = try JSONSerialization.jsonObject(with: Data(contentsOf: file))
                guard let message = JSONValue.object(object) else {
                    throw LoaderError.message("Mensagem legada OpenCode invalida.")
                }
                guard let event = try event(message) else { continue }
                covered.insert(JSONValue.string(message["sessionID"]) ?? "")
                if seen.insert(JSONValue.string(message["id"]) ?? file.lastPathComponent).inserted {
                    events.append(event)
                }
            }
        }

        mutating func reconcile() throws -> [TokenEvent] {
            var count = 0
            for (id, row) in aggregates where !covered.contains(id) {
                let cache = try DatabaseUsage.sum([
                    DatabaseUsage.count(row["tokens_cache_read"]), DatabaseUsage.count(row["tokens_cache_write"])
                ])
                let input = try DatabaseUsage.sum([DatabaseUsage.count(row["tokens_input"]), cache])
                let output = try completion(row["tokens_output"], reasoning: row["tokens_reasoning"])
                let total = try DatabaseUsage.sum([input, output])
                guard total > 0 else { continue }
                guard let date = DatabaseUsage.date(row["time_updated"]) else {
                    throw LoaderError.message("Agregado OpenCode sem data valida.")
                }
                events.append(
                    TokenEvent(
                        date: date, tool: .opencode, model: row["model"] ?? "",
                        input: input, output: output, cache: cache, total: total))
                count += 1
            }
            if count > 0 {
                AppLog.loader.notice(
                    "OpenCode: \(count, privacy: .public) agregados por sessao atribuidos a time_updated; horarios de chamadas indisponiveis.")
            }
            return events
        }
    }

    static func event(_ object: [String: Any]) throws -> TokenEvent? {
        let tokens = JSONValue.object(object["tokens"]) ?? [:]
        let cached = JSONValue.object(tokens["cache"]) ?? [:]
        let cache = try DatabaseUsage.sum([DatabaseUsage.count(cached["read"]), DatabaseUsage.count(cached["write"])])
        let input = try DatabaseUsage.sum([DatabaseUsage.count(tokens["input"]), cache])
        let output = try completion(tokens["output"], reasoning: tokens["reasoning"])
        let explicitTotal = tokens["total"] is NSNull ? nil : tokens["total"]
        let total = try explicitTotal.map { try DatabaseUsage.count($0) } ?? DatabaseUsage.sum([input, output])
        guard total > 0 else { return nil }
        let time = JSONValue.object(object["time"])
        guard let date = JSONValue.date(time?["created"] ?? object["time"]), date.timeIntervalSince1970 > 0 else {
            throw LoaderError.message("Mensagem OpenCode com consumo sem data valida.")
        }
        return TokenEvent(date: date, tool: .opencode,
                          model: JSONValue.string(object["modelID"]) ?? JSONValue.string(object["model"]) ?? "",
                          input: input, output: output, cache: cache, total: total,
                          provider: JSONValue.string(object["providerID"]) ?? JSONValue.string(object["provider"]))
    }

    // getUsage separa reasoning de output; OUT completo recompoe ambos sem clamp.
    private static func completion(_ value: Any?, reasoning: Any?) throws -> Int {
        let signed: Int
        if let value, !(value is NSNull) {
            guard let parsed = JSONValue.int(value) else {
                throw LoaderError.message("OpenCode: contador output invalido.")
            }
            signed = parsed
        } else {
            signed = 0
        }
        let output = try DatabaseUsage.sum([signed, DatabaseUsage.count(reasoning)])
        guard output >= 0 else {
            throw LoaderError.message("OpenCode: soma output + reasoning negativa.")
        }
        return output
    }
}
