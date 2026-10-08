import Foundation
import Testing
@testable import TokenGraphCore

struct PeriodCaptionTests {
    /// Legenda do periodo ate os minutos: segundos e fracao de segundo do
    /// instante atual nao aparecem (eram ruido na sidebar, no painel e no PNG).
    @Test func periodoVaiAteOsMinutos() throws {
        let date = Date(timeIntervalSinceReferenceDate: 812906470.828828)
        let zone = try #require(TimeZone(secondsFromGMT: -10800))
        let label = TokenFormat.periodo(date...date.addingTimeInterval(600),
            locale: Locale(identifier: "pt_BR"), timeZone: zone)
        #expect(label.hasPrefix("05/10/"))
        #expect(label.contains("12:21 \u{2192} 05/10/"))
        #expect(label.hasSuffix("12:31"))
        #expect(!label.contains("12:21:10"))
        #expect(!label.contains(".828"))
    }
}
