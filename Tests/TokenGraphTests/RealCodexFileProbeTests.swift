import Foundation
import Testing
@testable import TokenGraphCore

/// Sonda opt-in (TG_CODEX_FILE=<caminho>): le um arquivo Codex real e conta eventos por tipo,
/// mostrando onde uma chamada aparece duas vezes (resposta e token_count).
@Test(.enabled(if: ProcessInfo.processInfo.environment["TG_CODEX_FILE"] != nil))
func realCodexFile() throws {
    let path = try #require(ProcessInfo.processInfo.environment["TG_CODEX_FILE"])
    let parsed = try CodexLoader.parseFile(URL(fileURLWithPath: path))
    let events = parsed.events
    let responses = events.filter { $0.sourceEventID?.hasPrefix("codex-response:") == true }
    let legacy = events.filter { $0.sourceEventID?.hasPrefix("codex-legacy:") == true }
    print("CODEXFILE|eventos=\(events.count)|respostas=\(responses.count) soma=\(responses.reduce(0) { $0 + $1.total })|legado=\(legacy.count) soma=\(legacy.reduce(0) { $0 + $1.total })|descartados=\(parsed.replayedIDs.count)")
    var shown = 0
    for (index, event) in events.enumerated() where event.sourceEventID?.hasPrefix("codex-legacy:") == true && event.total > 0 {
        if shown < 6 {
            print("CODEXFILE|legado com consumo|indice=\(index)|total=\(event.total)|data=\(event.date)")
            shown += 1
        }
    }
    fflush(stdout)
}
