import Foundation
import Testing
@testable import TokenGraphCore

/// Sonda opt-in (TG_ORIGIN_PROBE=<copia do banco>): anota a origem do uso numa COPIA do banco real,
/// imprime o tempo do primeiro passe e do incremental, e le CC Mirror e Qoder das fontes reais.
@Test(.enabled(if: ProcessInfo.processInfo.environment["TG_ORIGIN_PROBE"] != nil))
func realOriginProbe() throws {
    let copy = URL(fileURLWithPath: try #require(ProcessInfo.processInfo.environment["TG_ORIGIN_PROBE"]))
    #expect(!copy.path.contains("Application Support"))
    let first = ContinuousClock.now
    let changed = try UsageArchive.annotateUsageOrigins(at: copy)
    print("ORIGEM|primeiro passe|\(first.duration(to: .now))|alterou \(changed)")
    let second = ContinuousClock.now
    let again = try UsageArchive.annotateUsageOrigins(at: copy)
    print("ORIGEM|incremental|\(second.duration(to: .now))|alterou \(again)")
    #expect(!again)
    for tool in [ToolID.ccMirror, .qcoder] {
        let events = try ClaudeLoader.load(tool: tool, roots: tool.sessionRoots)
        print("LEITOR|\(tool.rawValue)|\(events.count) eventos|total \(events.reduce(0) { $0 + $1.total })")
    }
}
