import Darwin
import Foundation
import SQLite3

extension UsageArchive {
    static func legacyAnonymousScopeRepairs(at url: URL) throws -> [(url: URL, stamp: FileStamp)] {
        guard FileManager.default.fileExists(atPath: url.path) else { return [] }
        return try withDatabase(url, writing: true) { database, deadline in
            let statement = try prepare(database, """
                SELECT path,stamp FROM usage_legacy_snapshots
                WHERE anonymous_scope_version=0 ORDER BY path,stamp
                """)
            defer { sqlite3_finalize(statement) }
            var pending: [(url: URL, stamp: FileStamp)] = []
            while true {
                try Task.checkCancellation()
                guard ContinuousClock.now < deadline else {
                    throw Failure.sqlite("Tempo limite ao ler pendencias de escopo legado")
                }
                let result = sqlite3_step(statement)
                if result == SQLITE_DONE { return pending }
                guard result == SQLITE_ROW, let path = text(statement, 0), let stamp = text(statement, 1) else {
                    throw databaseError(database)
                }
                let decoded = try JSONDecoder().decode(FileStamp.self, from: Data(stamp.utf8))
                pending.append((URL(fileURLWithPath: path), decoded))
            }
        }
    }

    static func legacyContent(at url: URL, source: URL, stamp: FileStamp) throws -> Data {
        try withDatabase(url, writing: false) { database, _ in
            let statement = try prepare(database, "SELECT content FROM usage_legacy_snapshots WHERE path=? AND stamp=?")
            defer { sqlite3_finalize(statement) }
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            bindText(statement, 1, source.path)
            bindText(statement, 2, try jsonString(stamp, encoder: encoder))
            guard sqlite3_step(statement) == SQLITE_ROW else { throw databaseError(database) }
            if sqlite3_column_type(statement, 0) == SQLITE_BLOB && sqlite3_column_bytes(statement, 0) == 0 {
                return Data()
            }
            return try data(statement, column: 0)
        }
    }

    static func legacyImports(at url: URL) throws -> [String: FileStamp] {
        guard FileManager.default.fileExists(atPath: url.path) else { return [:] }
        return try withDatabase(url, writing: false) { database, _ in
            let exists = try prepare(
                database, "SELECT 1 FROM sqlite_master WHERE name='usage_legacy_imports'")
            defer { sqlite3_finalize(exists) }
            let result = sqlite3_step(exists)
            if result == SQLITE_DONE { return [:] }
            guard result == SQLITE_ROW else { throw databaseError(database) }
            let statement = try prepare(database, "SELECT path,stamp FROM usage_legacy_imports")
            defer { sqlite3_finalize(statement) }
            var imports: [String: FileStamp] = [:]
            while true {
                try Task.checkCancellation()
                let step = sqlite3_step(statement)
                if step == SQLITE_DONE { return imports }
                guard step == SQLITE_ROW, let path = text(statement, 0), let stamp = text(statement, 1) else {
                    throw databaseError(database)
                }
                imports[path] = try JSONDecoder().decode(FileStamp.self, from: Data(stamp.utf8))
            }
        }
    }

    static func legacyWarnings(at url: URL) throws -> [String] {
        guard FileManager.default.fileExists(atPath: url.path) else { return [] }
        return try withDatabase(url, writing: false) { database, _ in
            var queries: [String] = []
            if try columns(database, table: "usage_legacy_imports").contains("warning") {
                queries.append("SELECT warning FROM usage_legacy_imports WHERE warning IS NOT NULL")
            }
            if try columns(database, table: "usage_legacy_failures").contains("detail") {
                queries.append("SELECT detail FROM usage_legacy_failures")
            }
            if try columns(database, table: "usage_legacy_snapshots").contains("anonymous_scope_error") {
                queries.append(
                    "SELECT anonymous_scope_error FROM usage_legacy_snapshots WHERE anonymous_scope_error IS NOT NULL")
            }
            queries.append(
                """
                SELECT 'Representacao legada sem identidade ou cobertura demonstrada: registros \
                preservados fora dos totais; consumo adicional nao confirmado.' WHERE EXISTS(SELECT \
                1 FROM usage_events WHERE superseded_by GLOB 'unverified-legacy-*')
                """
            )
            queries.append(
                """
                SELECT 'Cursor: representacoes historicas sem identidade, ausentes no export atual \
                para o mesmo horario/modelo, preservadas fora dos totais; consumo adicional nao \
                conciliado. Nao sao duplicatas confirmadas.' WHERE EXISTS(SELECT 1 FROM usage_events \
                WHERE superseded_by GLOB 'unverified-cursor-export:*')
                """
            )
            if try columns(database, table: "usage_legacy_conflicts").contains("diagnostic") {
                queries.append("SELECT diagnostic FROM usage_legacy_conflicts")
            }
            guard !queries.isEmpty else { return [] }
            let statement = try prepare(database, queries.joined(separator: " UNION "))
            defer { sqlite3_finalize(statement) }
            var warnings: [String] = []
            while true {
                try Task.checkCancellation()
                let result = sqlite3_step(statement)
                if result == SQLITE_DONE { return warnings }
                guard result == SQLITE_ROW, let warning = text(statement, 0) else {
                    throw databaseError(database)
                }
                warnings.append(warning)
            }
        }
    }

    static func recordLegacyFailure(
        path: String, detail: String, at url: URL,
        stamp: FileStamp? = nil, content: Data? = nil
    ) throws {
        guard content == nil || stamp != nil else {
            throw Failure.sqlite("Conteudo legado sem identificacao de arquivo")
        }
        guard content.map({ $0.count <= Int(Int32.max) }) ?? true else {
            throw Failure.sqlite("Cache legado excede limite de armazenamento SQLite")
        }
        try withDatabase(url, writing: true) { database, _ in
            try execute(database, "BEGIN IMMEDIATE")
            var committed = false
            defer { if !committed { rollback(database) } }
            let statement = try prepare(
                database,
                "INSERT INTO usage_legacy_failures VALUES(?,?) ON CONFLICT(path) DO UPDATE SET detail=excluded.detail"
            )
            defer { sqlite3_finalize(statement) }
            bindText(statement, 1, path)
            bindText(statement, 2, detail)
            try stepDone(database, statement)
            if let content, let stamp {
                let encoder = JSONEncoder()
                encoder.outputFormatting = [.sortedKeys]
                try storeLegacyContent(
                    database, path: path,
                    stamp: try jsonString(stamp, encoder: encoder), content: content)
            }
            try Task.checkCancellation()
            try execute(database, "COMMIT")
            committed = true
        }
    }

    static func recordLegacyReplayFailure(path: String, stamp: FileStamp, detail: String, at url: URL) throws {
        try withDatabase(url, writing: true) { database, _ in
            try execute(database, "BEGIN IMMEDIATE")
            var committed = false
            defer { if !committed { rollback(database) } }
            let statement = try prepare(database, """
                UPDATE usage_legacy_snapshots SET anonymous_scope_version=-1,anonymous_scope_error=?
                WHERE path=? AND stamp=? AND anonymous_scope_version=0
                """)
            defer { sqlite3_finalize(statement) }
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            bindText(statement, 1, detail)
            bindText(statement, 2, path)
            bindText(statement, 3, try jsonString(stamp, encoder: encoder))
            try stepDone(database, statement)
            try Task.checkCancellation()
            try execute(database, "COMMIT")
            committed = true
        }
    }

    static func clearLegacyFailure(path: String, at url: URL) throws {
        try withDatabase(url, writing: true) { database, _ in
            let statement = try prepare(database, "DELETE FROM usage_legacy_failures WHERE path=?")
            defer { sqlite3_finalize(statement) }
            bindText(statement, 1, path)
            try stepDone(database, statement)
        }
    }

    static func hasLegacyFailure(path: String, at url: URL) throws -> Bool {
        guard FileManager.default.fileExists(atPath: url.path) else { return false }
        return try withDatabase(url, writing: false) { database, _ in
            guard try columns(database, table: "usage_legacy_failures").contains("path") else { return false }
            let statement = try prepare(database, "SELECT 1 FROM usage_legacy_failures WHERE path=?")
            defer { sqlite3_finalize(statement) }
            bindText(statement, 1, path)
            let result = sqlite3_step(statement)
            guard result == SQLITE_ROW || result == SQLITE_DONE else { throw databaseError(database) }
            return result == SQLITE_ROW
        }
    }

}
