import Foundation
import Testing
@testable import TokenGraphCore

struct TemporalIntegrityTests {
    @Test func blocosCivisConservamConsumoQuandoMeiaNoiteNaoExiste() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/Santiago"))
        let iso = ISO8601DateFormatter()
        let start = try #require(iso.date(from: "2026-09-06T04:00:00Z"))
        let range = start...start.addingTimeInterval(30 * 3600)
        let events = (0..<30).map { index in
            TokenEvent(date: start.addingTimeInterval(Double(index) * 3600 + 1800), tool: .codex,
                       model: "fixture", input: 1, output: 0, total: 1)
        }
        for interval in [SampleInterval.hours6, .hours12] {
            let next = try #require(interval.next(after: start, calendar: calendar))
            #expect(calendar.component(.hour, from: next) == interval.seconds / 3600)
            let sparse = Aggregation.buckets(events: events, range: range, tools: [.codex],
                                             calendar: calendar, interval: interval)
            let dense = Aggregation.denseBuckets(from: sparse, range: range, tools: [.codex],
                                                 calendar: calendar, interval: interval)
            #expect(Set(sparse.map(\.date)).isSubset(of: Set(dense.map(\.date))))
            #expect(dense.reduce(0) { $0 + $1.tokens } == 30)
            #expect(Aggregation.denseCumulative(from: sparse, range: range, calendar: calendar,
                                               interval: interval).last?.tokens == 30)
        }
    }

    @Test func pisoHorarioPreservaInstantesNasTransicoes() throws {
        let iso = ISO8601DateFormatter()
        let cases = [
            ("America/New_York", "2026-03-08T07:30:00Z", "2026-03-08T07:00:00Z"),
            ("America/New_York", "2026-03-08T10:30:00Z", "2026-03-08T10:00:00Z"),
            ("America/New_York", "2026-11-01T05:30:00Z", "2026-11-01T05:00:00Z"),
            ("America/New_York", "2026-11-01T06:30:00Z", "2026-11-01T06:00:00Z"),
            ("America/New_York", "2026-11-01T07:30:00Z", "2026-11-01T07:00:00Z"),
            ("Australia/Lord_Howe", "2026-04-04T14:40:00Z", "2026-04-04T14:00:00Z"),
            ("Australia/Lord_Howe", "2026-04-04T15:10:00Z", "2026-04-04T15:00:00Z"),
            ("Australia/Lord_Howe", "2026-04-04T15:40:00Z", "2026-04-04T15:30:00Z"),
            ("Australia/Lord_Howe", "2026-10-03T15:40:00Z", "2026-10-03T15:30:00Z"),
            ("Australia/Lord_Howe", "2026-10-03T16:10:00Z", "2026-10-03T16:00:00Z"),
            ("Asia/Kathmandu", "2026-10-05T10:20:00Z", "2026-10-05T10:15:00Z")
        ]
        for (zone, stamp, expectedStamp) in cases {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = try #require(TimeZone(identifier: zone))
            let date = try #require(iso.date(from: stamp))
            let expected = try #require(iso.date(from: expectedStamp))
            let floor = SampleInterval.hours1.floor(date, calendar: calendar)
            #expect(floor == expected, "Piso incorreto: \(zone) \(stamp)")
            #expect(floor <= date)
            #expect(SampleInterval.hours1.floor(floor, calendar: calendar) == floor)
        }
    }

    @Test func horaRepetidaNaoSeAcumulaNoPrimeiroBloco() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/New_York"))
        let iso = ISO8601DateFormatter()
        let start = try #require(iso.date(from: "2026-11-01T05:00:00Z"))
        let range = start...start.addingTimeInterval(3 * 3600)
        let first = TokenEvent(date: start.addingTimeInterval(1800), tool: .codex,
                               model: "fixture", input: 10, output: 0, total: 10)
        let second = TokenEvent(date: start.addingTimeInterval(5400), tool: .codex,
                                model: "fixture", input: 20, output: 0, total: 20)
        for events in [[first, second], [second, first]] {
            let sparse = Aggregation.buckets(events: events, range: range, tools: [.codex],
                                             calendar: calendar, interval: .hours1)
            #expect(sparse.map(\.date) == [start, start.addingTimeInterval(3600)])
            #expect(sparse.map(\.tokens) == [10, 20])
            let models = Aggregation.modelBuckets(events: events, range: range, tools: [.codex],
                                                   topModels: ["fixture"], calendar: calendar, interval: .hours1)
            #expect(models.map(\.date) == sparse.map(\.date))
            #expect(models.map(\.tokens) == [10, 20])
            let dense = Aggregation.denseBuckets(from: sparse, range: range, tools: [.codex],
                                                 calendar: calendar, interval: .hours1)
            #expect(dense.map(\.tokens) == [10, 20, 0, 0])
        }
    }

    @Test func blocosCivisNaoDeslizamAposTransicao() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/New_York"))
        let iso = ISO8601DateFormatter()
        for (stamp, expectedStamp) in [
            ("2026-03-08T10:30:00Z", "2026-03-08T10:00:00Z"),
            ("2026-11-01T11:30:00Z", "2026-11-01T11:00:00Z")
        ] {
            let date = try #require(iso.date(from: stamp))
            let expected = try #require(iso.date(from: expectedStamp))
            let floor = SampleInterval.hours6.floor(date, calendar: calendar)
            #expect(floor == expected)
            let midnight = calendar.startOfDay(for: date)
            #expect(SampleInterval.hours6.next(after: midnight, calendar: calendar) == expected)
            let noon = try #require(calendar.date(bySettingHour: 12, minute: 0, second: 0, of: date))
            #expect(SampleInterval.hours12.next(after: midnight, calendar: calendar) == noon)
        }
    }

    @Test func gradeDensaIncluiBlocosParciaisDeMeiaHora() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Australia/Lord_Howe"))
        let iso = ISO8601DateFormatter()
        for stamp in ["2026-04-04T14:00:00Z", "2026-10-03T14:30:00Z"] {
            let start = try #require(iso.date(from: stamp))
            let range = start...start.addingTimeInterval(5 * 3600)
            let events = (0..<20).map { index in
                TokenEvent(date: start.addingTimeInterval(Double(index) * 900), tool: .codex,
                           model: "fixture", input: index + 1, output: 0, total: index + 1)
            }
            let sparse = Aggregation.buckets(events: events, range: range, tools: [.codex],
                                             calendar: calendar, interval: .hours1)
            let dense = Aggregation.denseBuckets(from: sparse, range: range, tools: [.codex],
                                                 calendar: calendar, interval: .hours1)
            #expect(dense.reduce(0) { $0 + $1.tokens } == 210)
            #expect(Set(sparse.map(\.date)).isSubset(of: Set(dense.map(\.date))))
            let transition = try #require(calendar.timeZone.nextDaylightSavingTimeTransition(after: start))
            #expect(dense.contains { $0.date == transition })
            let cumulative = Aggregation.denseCumulative(from: sparse, range: range, calendar: calendar,
                                                         interval: .hours1)
            #expect(cumulative.last?.tokens == 210)
        }
    }
}
