import Foundation
import SQLite3

/// Copia do cache de skills dentro do historico SQLite. O JSON continua sendo
/// a fonte de leitura; o espelho faz as skills entrarem no backup do banco e
/// sobreviverem a perda ou corrupcao do JSON.
extension UsageArchive {
    private static let skillMirrorTable = """
        CREATE TABLE IF NOT EXISTS skill_cache_mirror(
          id INTEGER PRIMARY KEY CHECK(id=1),content BLOB NOT NULL,saved_at REAL NOT NULL)
        """

    /// Grava somente em historico existente: nao cria um banco novo so para skills.
    static func saveSkillMirror(_ content: Data, at url: URL, now: Date = Date()) throws {
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        guard content.count <= Int(Int32.max) else { throw Failure.sqlite("Cache de skills grande demais") }
        try withDatabase(url, writing: true) { database, _ in
            try execute(database, skillMirrorTable)
            let statement = try prepare(database, """
                INSERT INTO skill_cache_mirror(id,content,saved_at) VALUES(1,?1,?2)
                ON CONFLICT(id) DO UPDATE SET content=excluded.content,saved_at=excluded.saved_at
                """)
            defer { sqlite3_finalize(statement) }
            content.withUnsafeBytes {
                _ = sqlite3_bind_blob(statement, 1, $0.baseAddress, Int32($0.count), transient)
            }
            sqlite3_bind_double(statement, 2, now.timeIntervalSince1970)
            try stepDone(database, statement)
        }
    }

    /// O espelho existe, sem copiar o conteudo (a recarga so precisa saber disso).
    static func hasSkillMirror(at url: URL) throws -> Bool {
        guard FileManager.default.fileExists(atPath: url.path) else { return false }
        return try withDatabase(url, writing: false) { database, _ in
            let exists = try prepare(
                database, "SELECT 1 FROM sqlite_master WHERE type='table' AND name='skill_cache_mirror'")
            defer { sqlite3_finalize(exists) }
            guard sqlite3_step(exists) == SQLITE_ROW else { return false }
            let statement = try prepare(database, "SELECT 1 FROM skill_cache_mirror WHERE id=1")
            defer { sqlite3_finalize(statement) }
            let result = sqlite3_step(statement)
            if result == SQLITE_DONE { return false }
            guard result == SQLITE_ROW else { throw databaseError(database) }
            return true
        }
    }

    static func skillMirror(at url: URL) throws -> Data? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        return try withDatabase(url, writing: false) { database, _ in
            let exists = try prepare(
                database, "SELECT 1 FROM sqlite_master WHERE type='table' AND name='skill_cache_mirror'")
            defer { sqlite3_finalize(exists) }
            guard sqlite3_step(exists) == SQLITE_ROW else { return nil }
            let statement = try prepare(database, "SELECT content FROM skill_cache_mirror WHERE id=1")
            defer { sqlite3_finalize(statement) }
            let result = sqlite3_step(statement)
            if result == SQLITE_DONE { return nil }
            guard result == SQLITE_ROW else { throw databaseError(database) }
            return try data(statement, column: 0)
        }
    }
}
