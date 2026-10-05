import Foundation

struct LegacyMigrationInput {
    let version: Int
    let openCodexCounters: [Int: (input: Int, output: Int)]

    init(_ snapshot: UsageSnapshot) {
        version = snapshot.version
        var counters: [Int: (input: Int, output: Int)] = [:]
        for index in snapshot.events.indices where snapshot.events[index].tool == .opencodex {
            let event = snapshot.events[index]
            counters[index] = (event.input, event.output)
        }
        openCodexCounters = counters
    }
}
