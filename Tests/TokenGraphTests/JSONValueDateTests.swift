import Foundation
import Testing
@testable import TokenGraphCore

struct JSONValueDateTests {
    @Test func timestampSQLitePreservaHoraUTC() throws {
        let expected = Date(timeIntervalSince1970: 1_791_021_601)
        #expect(JSONValue.date("2026-10-03 10:00:01") == expected)
        #expect(JSONValue.date("2026-10-03T10:00:01Z") == expected)
        let fractional = try #require(JSONValue.date("2026-10-03 10:00:01.125"))
        #expect(abs(fractional.timeIntervalSince1970 - 1_791_021_601.125) < 0.0001)
    }

    @Test func formatosExistentesEFusoExplicitoSaoPreservados() throws {
        #expect(JSONValue.date("2026-10-03") == Date(timeIntervalSince1970: 1_790_985_600))
        #expect(JSONValue.date("2026-10-03 13:00:01+03:00") == JSONValue.date("2026-10-03T10:00:01Z"))
        #expect(JSONValue.date("2026-10-03T07:00:01-03:00") == JSONValue.date("2026-10-03T10:00:01Z"))
    }
}
