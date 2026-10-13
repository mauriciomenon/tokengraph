import Foundation
import Testing

@testable import TokenGraphCore

/// Sonda opt-in (TG_CODEX_FILE=<arquivo .jsonl ou .jsonl.zst>): eventos que o leitor produz para UMA sessao,
/// com o horario relativo ao primeiro evento. Serve para conferir caso a caso o que a janela de copia do pai
/// descarta e o que conta como consumo da sessao filha.
@Test(.enabled(if: ProcessInfo.processInfo.environment["TG_CODEX_FILE"] != nil))
func realCodexFileEvents() throws {
    let path = try #require(ProcessInfo.processInfo.environment["TG_CODEX_FILE"])
    let parsed = try CodexLoader.parseFile(URL(fileURLWithPath: path))
    let first = parsed.events.first?.date ?? Date()
    print("CODEXFILE|eventos=\(parsed.events.count)|descartados=\(parsed.replayedIDs.count)")
    for event in parsed.events.prefix(12) {
        let delta = String(format: "%.3f", event.date.timeIntervalSince(first))
        print("CODEXFILE|+\(delta)s|total=\(event.total)|in=\(event.input)|out=\(event.output)")
    }
    fflush(stdout)
}
