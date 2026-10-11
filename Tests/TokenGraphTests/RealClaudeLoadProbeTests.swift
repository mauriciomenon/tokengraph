import Foundation
import Testing
@testable import TokenGraphCore

/// Sonda opt-in (TG_CLAUDE_PROBE=1): le as transcricoes reais do Claude varias vezes e imprime o
/// tempo de cada leitura, para perfilar o carregador (por exemplo com `sample`).
@Test(.enabled(if: ProcessInfo.processInfo.environment["TG_CLAUDE_PROBE"] == "1"))
func realClaudeLoadProbe() throws {
    for round in 1...20 {
        let start = ContinuousClock.now
        let events = try ClaudeLoader.load()
        print("CLAUDE|rodada \(round)|\(start.duration(to: .now))|\(events.count) eventos")
    }
}
