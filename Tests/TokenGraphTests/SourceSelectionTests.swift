import Foundation
import Testing
@testable import TokenGraphCore

struct SourceSelectionTests {
    /// Layout real do CLI do Antigravity (agy): o consumo esta no transcript de
    /// cada conversa (pasta OCULTA, fora da varredura); o que a varredura ve e o
    /// `conversation_summaries.db` no topo da pasta do CLI.
    static let agyIndice = "conversation_summaries.db"

    func withSourceDirectory(_ body: (URL) throws -> Void) throws {
        let manager = FileManager.default
        let root = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try manager.createDirectory(at: root, withIntermediateDirectories: true)
        defer {
            do { try manager.removeItem(at: root) } catch { Issue.record(error) }
        }
        try body(root.resolvingSymlinksInPath())
    }

    @Test(arguments: [false, true])
    func removedEntriesDoNotAbortEnumeration(excludedDirectory: Bool) throws {
        let manager = FileManager.default
        try withSourceDirectory { root in
            let removed = root.appendingPathComponent(excludedDirectory ? "plugins" : "removed.jsonl")
            let healthy = root.appendingPathComponent("healthy.jsonl")
            if excludedDirectory {
                try manager.createDirectory(at: removed, withIntermediateDirectories: true)
            } else {
                try Data("{}".utf8).write(to: removed)
            }
            try Data("{}".utf8).write(to: healthy)
            var removedCount = 0
            let files = try FileWalker.filesChecked(
                in: root, extensions: ["jsonl"], excludingDirectories: ["plugins"], readResources: { url, keys in
                    if url.lastPathComponent == removed.lastPathComponent {
                        try manager.removeItem(at: url)
                        removedCount += 1
                    }
                    return try URL(fileURLWithPath: url.path).resourceValues(forKeys: keys)
                }
            )
            #expect(removedCount == 1)
            #expect(files.map { $0.resolvingSymlinksInPath().path } == [healthy.resolvingSymlinksInPath().path])
        }
    }

    @Test func directoryRemovedBeforeDescentDoesNotAbortEnumeration() throws {
        let manager = FileManager.default
        try withSourceDirectory { root in
            let removed = root.appendingPathComponent("removed.jsonl")
            try manager.createDirectory(at: removed, withIntermediateDirectories: true)
            let healthy = root.appendingPathComponent("healthy.jsonl")
            try Data("{}".utf8).write(to: healthy)
            try Data("{}".utf8).write(to: removed.appendingPathComponent("child.jsonl"))
            var removedCount = 0
            let files = try FileWalker.filesChecked(in: root, extensions: ["jsonl"], readResources: { url, keys in
                let values = try url.resourceValues(forKeys: keys)
                if url.lastPathComponent == removed.lastPathComponent {
                    try manager.removeItem(at: url)
                    removedCount += 1
                }
                return values
            })
            #expect(removedCount == 1)
            #expect(files.map { $0.resolvingSymlinksInPath().path } == [healthy.resolvingSymlinksInPath().path])
        }
    }

    @Test func enumerationPreservesRealMetadataErrors() throws {
        try withSourceDirectory { root in
            try Data("{}".utf8).write(to: root.appendingPathComponent("usage.jsonl"))
            #expect(throws: CocoaError(.fileReadNoPermission)) {
                try FileWalker.filesChecked(in: root, extensions: ["jsonl"], readResources: { _, _ in
                    throw CocoaError(.fileReadNoPermission)
                })
            }
        }
    }

    private func withBlockedDirectory(
        _ name: String, body: (URL, URL) throws -> Void
    ) throws {
        let manager = FileManager.default
        let root = manager.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent(UUID().uuidString)
        let source = root.appendingPathComponent("agy")
        let healthy = root.appendingPathComponent("omp")
        let blocked = source.appendingPathComponent(name)
        try manager.createDirectory(at: blocked, withIntermediateDirectories: true)
        defer {
            do {
                try manager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: blocked.path)
                try manager.removeItem(at: root)
            } catch { Issue.record(error, "Falha ao limpar fixture de permissoes") }
        }
        try manager.createDirectory(at: healthy, withIntermediateDirectories: true)
        let usage = Data("""
        {"timestamp":"2026-09-01T12:00:00Z","input_tokens":10,"output_tokens":2,"total_tokens":12}
        """.utf8)
        // Agy: o que entra na varredura e o INDICE de conversas no topo da pasta
        // do CLI (o transcript de cada conversa fica em pasta oculta e o loader
        // le direto pelo caminho). O `session.jsonl` fica ao lado para os testes
        // da varredura generica de jsonl.
        try usage.write(to: source.appendingPathComponent(Self.agyIndice))
        try usage.write(to: source.appendingPathComponent("session.jsonl"))
        for directory in [healthy, blocked] {
            try usage.write(to: directory.appendingPathComponent("session.jsonl"))
        }
        try manager.setAttributes([.posixPermissions: 0], ofItemAtPath: blocked.path)
        try body(source, healthy)
    }

    /// Passe tolerante: a ferramenta com pasta ilegivel entra em `failedTools`
    /// (a recarga preserva os eventos dela) e as outras continuam sendo lidas.
    @Test(.enabled(if: geteuid() != 0, "Requer usuario sem privilegios de root."))
    func passeDeStampsIsolaFalhaPorFerramenta() throws {
        try withBlockedDirectory("sessions") { source, healthy in
            let scan = UsageCache.scanStamps(roots: { tool in
                switch tool {
                case .agy: [source]
                case .omp: [healthy]
                default: []
                }
            })
            #expect(scan.failedTools.contains(.agy))
            #expect(!scan.failedTools.contains(.omp))
            let caminhos = scan.stamps.keys.map {
                URL(fileURLWithPath: $0).resolvingSymlinksInPath().path
            }
            let esperado = healthy.appendingPathComponent("session.jsonl")
                .resolvingSymlinksInPath().path
            #expect(caminhos.contains(esperado))
        }
    }

    @Test(.enabled(if: geteuid() != 0, "Requer usuario sem privilegios de root."),
          arguments: ["plugins", "node_modules"])
    func excludedUnreadableDirectoriesDoNotBlockHealthySources(directory: String) throws {
        try withBlockedDirectory(directory) { source, healthy in
            let blocked = source.appendingPathComponent(directory)
            #expect(throws: (any Error).self) {
                try FileManager.default.contentsOfDirectory(atPath: blocked.path)
            }
            let stamps = try UsageCache.currentStamps(roots: { tool in
                switch tool {
                case .agy: [source]
                case .omp: [healthy]
                default: []
                }
            })
            let actualPaths = stamps.keys.map { URL(fileURLWithPath: $0).resolvingSymlinksInPath().path }
            let expectedPaths = [
                source.appendingPathComponent(Self.agyIndice).resolvingSymlinksInPath().path,
                healthy.appendingPathComponent("session.jsonl").resolvingSymlinksInPath().path
            ]
            #expect(Set(actualPaths) == Set(expectedPaths))
            // Leitura de evento pelo caminho JSONL generico: o agy tem loader
            // dedicado (indice SQLite + transcripts), coberto em
            // AntigravityCLITests; aqui o caminho generico e o do omp.
            for (tool, root) in [(ToolID.omp, healthy)] {
                let loaded = try ExtraJSONLLoader.loadWithCoverage(tool, roots: [root])
                #expect(loaded.events.count == 1)
                #expect(loaded.events.first?.tool == tool)
                #expect(loaded.events.first?.total == 12)
                #expect(loaded.undatedEventCount == 0)
            }
        }
    }

    @Test(.enabled(if: geteuid() != 0, "Requer usuario sem privilegios de root."))
    func unreadableUsageDirectoriesStillFail() throws {
        try withBlockedDirectory("sessions") { source, _ in
            #expect(throws: (any Error).self) {
                try UsageCache.currentStamps(roots: { $0 == .agy ? [source] : [] })
            }
            #expect(throws: (any Error).self) {
                try ExtraJSONLLoader.loadWithCoverage(.agy, roots: [source])
            }
        }
    }

    @Test(.enabled(if: geteuid() != 0, "Requer usuario sem privilegios de root."))
    func codexKeepsDirectoriesExcludedOnlyByGenericLoaders() throws {
        try withBlockedDirectory("plugins") { source, _ in
            #expect(throws: (any Error).self) {
                try UsageCache.currentStamps(roots: { $0 == .codex ? [source] : [] })
            }
            try FileManager.default.setAttributes(
                [.posixPermissions: 0o700], ofItemAtPath: source.appendingPathComponent("plugins").path
            )
            let files = try FileWalker.filesChecked(in: source, extensions: ["jsonl"])
            let stamps = try UsageCache.currentStamps(roots: { $0 == .codex ? [source] : [] })
            #expect(files.count == 2)
            #expect(Set(files.map(\.path)) == Set(stamps.keys))
        }
    }
}
