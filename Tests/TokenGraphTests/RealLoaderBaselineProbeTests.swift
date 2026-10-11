import Foundation
import Testing
@testable import TokenGraphCore

/// Sonda opt-in (TG_LOADER_BASELINE=<ferramenta>): grava a saida do carregador
/// real em .build/baseline-<ferramenta>.json na primeira execucao e, nas
/// seguintes, exige saida identica evento a evento. Prova que uma otimizacao
/// do carregador nao mudou nada nos dados reais.
@Test(.enabled(if: ProcessInfo.processInfo.environment["TG_LOADER_BASELINE"] != nil))
func realLoaderBaseline() throws {
    let name = try #require(ProcessInfo.processInfo.environment["TG_LOADER_BASELINE"])
    let tool = try #require(ToolID(rawValue: name))
    let historical = try UsageArchive.events(
        at: AppPaths.archiveFile, tools: [.dsh, .copilot, .opencode, .qwen, .hermes, .zcode, .devin, .minimax])
    let start = ContinuousClock.now
    let result = UsageLoaders.load(tool, historicalEvents: historical)
    print("BASELINE|\(name)|\(ContinuousClock.now - start)|\(result.events.count) eventos|aviso=\(result.status.warning ?? "-")")
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    let current = try encoder.encode(result.events)
    let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().appendingPathComponent(".build/baseline-\(name).json")
    if FileManager.default.fileExists(atPath: file.path) {
        let saved = try Data(contentsOf: file)
        let same = saved == current
        print("BASELINE|identico=\(same)")
        #expect(same)
    } else {
        try current.write(to: file)
        print("BASELINE|referencia gravada em \(file.path)")
    }
}
