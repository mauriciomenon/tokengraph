import Foundation
import Testing
@testable import TokenGraphCore

/// Sonda opt-in (TG_CYCLE_PROBE=1): mede cada etapa de uma recarga contra o
/// banco e as fontes reais, so leitura.
@Test(.enabled(if: ProcessInfo.processInfo.environment["TG_CYCLE_PROBE"] == "1"))
func realCycleProbe() throws {
    func measure<T>(_ name: String, _ body: () throws -> T) rethrows -> T {
        let start = ContinuousClock.now
        let value = try body()
        print("CYCLE|\(name)|\(ContinuousClock.now - start)")
        fflush(stdout)
        return value
    }
    let scan = try measure("carimbos (varredura das fontes)") {
        try UsageCache.scanStamps(roots: { UsageSources.stampRoots(for: $0, custom: []) })
    }
    print("CYCLE|arquivos de fonte|\(scan.stamps.count)")
    let snapshot = try measure("snapshot do banco (load)") { try UsageArchive.load(at: AppPaths.archiveFile) }
    print("CYCLE|eventos no snapshot|\(snapshot?.events.count ?? 0)")
    let reconciliation = try measure("historico para reconciliar (8 ferramentas)") {
        try UsageArchive.events(
            at: AppPaths.archiveFile, tools: [.dsh, .copilot, .opencode, .qwen, .hermes, .zcode, .devin, .minimax])
    }
    print("CYCLE|eventos para reconciliar|\(reconciliation.count)")
    let display = try measure("historico das telas (tudo)") {
        try UsageDisplayHistory().read(at: AppPaths.archiveFile)
    }
    print("CYCLE|eventos das telas|\(display.count)")
    fflush(stdout)
    let only = ProcessInfo.processInfo.environment["TG_CYCLE_TOOL"].flatMap(ToolID.init(rawValue:))
    for tool in ToolID.allCases where only == nil || only == tool {
        let start = ContinuousClock.now
        let result = UsageLoaders.load(tool, historicalEvents: reconciliation)
        let elapsed = ContinuousClock.now - start
        if elapsed > .milliseconds(200) || !result.events.isEmpty {
            print("CYCLE|carregador \(tool.rawValue) (releitura completa)|\(elapsed)|\(result.events.count) eventos")
        }
    }
}
