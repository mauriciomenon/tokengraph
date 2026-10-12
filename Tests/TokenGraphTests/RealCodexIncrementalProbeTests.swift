import Foundation
import Testing

@testable import TokenGraphCore

/// Sonda opt-in (TG_CODEX_INCREMENTAL=1): nos arquivos reais do Codex, compara a leitura completa com a
/// leitura em que um arquivo moderno aparece como alterado (primeiro, do meio e ultimo por caminho).
/// O resultado precisa ser identico evento a evento.
@Test(.enabled(if: ProcessInfo.processInfo.environment["TG_CODEX_INCREMENTAL"] != nil))
func realCodexIncrementalMatchesFull() throws {
    let clock = ContinuousClock()
    let startFull = clock.now
    let full = try CodexLoader.load(previous: nil, stamps: [:], force: true)
    print("CODEXINC|completo=\(clock.now - startFull)|eventos=\(full.events.count)|modernos=\(full.modernFiles.count)")
    var stamps: [String: FileStamp] = [:]
    for path in full.fileRanges.keys {
        if let stamp = UsageCache.stamp(for: URL(fileURLWithPath: path)) { stamps[path] = stamp }
    }
    let snapshot = UsageSnapshot(
        savedAt: Date(), stamps: stamps, events: full.events, fileRanges: full.fileRanges,
        codexModernFiles: full.modernFiles)
    let modern = full.modernFiles.sorted()
    let picks = [modern.first, modern.dropFirst(modern.count / 2).first, modern.last].compactMap { $0 }
    for path in picks {
        var altered = stamps
        altered[path]?.mtime += 1
        let start = clock.now
        let next = try CodexLoader.load(previous: snapshot, stamps: altered, force: false)
        let same = next.events == full.events && next.fileRanges == full.fileRanges
            && next.modernFiles == full.modernFiles
        let name = URL(fileURLWithPath: path).lastPathComponent
        print("CODEXINC|alterado=\(name)|tempo=\(clock.now - start)|identico=\(same)")
        #expect(same)
    }
    fflush(stdout)
}
