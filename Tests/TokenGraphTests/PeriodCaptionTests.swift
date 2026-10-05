import Foundation
import Testing
@testable import TokenGraphCore

struct PeriodCaptionTests {
    @Test func periodoExibeFracaoRealSemTruncamentoDoFormatter() throws {
        let date = Date(timeIntervalSinceReferenceDate: 812906470.828828)
        let zone = try #require(TimeZone(secondsFromGMT: -10800))
        let label = TokenFormat.periodo(date...date.addingTimeInterval(600),
            locale: Locale(identifier: "pt_BR"), timeZone: zone)
        #expect(label.contains("12:21:10.828828"))
        #expect(label.contains("12:31:10.828828"))
    }

    @Test func periodoInteiroPreservaRotuloCompacto() throws {
        let date = Date(timeIntervalSinceReferenceDate: 812906460)
        let zone = try #require(TimeZone(secondsFromGMT: -10800))
        let label = TokenFormat.periodo(date...date.addingTimeInterval(600),
            locale: Locale(identifier: "pt_BR"), timeZone: zone)
        #expect(label.contains("12:21"))
        #expect(!label.contains("12:21:00"))
        #expect(!label.contains(".000000"))
    }

    @Test func fracaoPreservaSufixoDoLocaleEArredondamento() throws {
        let zone = try #require(TimeZone(secondsFromGMT: 0))
        let date = Date(timeIntervalSinceReferenceDate: -0.0000001)
        let label = TokenFormat.periodo(date...date, locale: Locale(identifier: "en_US"), timeZone: zone)
        #expect(label.contains("12:00:00.000000"))
        #expect(label.contains("AM"))
        #expect(!label.contains("1000000"))
    }
}
