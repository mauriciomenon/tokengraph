import SQLite3
import Testing
@testable import TokenGraphCore

struct ArchiveTextTests {
    @Test func leituraPreservaNuloInternoEReparaUTF8ComoAntes() throws {
        var pointer: OpaquePointer?
        #expect(sqlite3_open(":memory:", &pointer) == SQLITE_OK)
        let database = try #require(pointer)
        defer { sqlite3_close(database) }
        let statement = try UsageArchive.prepare(
            database, "SELECT CAST(X'61ff00c3a9' AS TEXT),'',NULL")
        defer { sqlite3_finalize(statement) }
        #expect(sqlite3_step(statement) == SQLITE_ROW)
        let text = try #require(UsageArchive.text(statement, 0))
        #expect(Array(text.utf8) == [97, 239, 191, 189, 0, 195, 169])
        #expect(UsageArchive.text(statement, 1) == "")
        #expect(UsageArchive.text(statement, 2) == nil)
    }
}
