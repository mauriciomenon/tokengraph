import Foundation

/// Varredura agressiva por fontes de uso no sistema: procura assinaturas de
/// arquivos de historico/consumo em ~, ~/Library/Application Support e nas
/// raizes XDG (~/.local/share, ~/.config), incluindo pastas de ferramentas
/// que nao estao mais instaladas (copias de outra maquina, por exemplo).
/// So consulta nomes: nao abre conteudo nem executa nada, e a descida e
/// limitada por profundidade para nao varrer a home inteira.
public enum UsageDeepScan {
    public struct Finding: Codable, Identifiable, Sendable, Equatable {
        public var path: String
        /// Ferramenta do catalogo reconhecida pela assinatura; nil = desconhecida.
        public var tool: ToolID?
        public var id: String { path }
    }

    /// Assinaturas de nome -> ferramenta do catalogo. "dir:" marca diretorio.
    private static let signatures: [(name: String, tool: ToolID?)] = [
        ("sessions.db", .devin),
        ("mimocode.db", .mimo),
        ("dir:dsh-usage", .dsh),
        ("usage_record.jsonl", .qwen),
        ("token-usage-", .qwen),
        ("updates.jsonl", .grok),
        ("session_search.sqlite", .grok),
        ("opencode.db", .opencode),
        ("db.sqlite", .zcode),
        ("state.db", .hermes),
        ("usage-ledger.json", .dsh),
        ("spend-ledger", nil),
        ("usage.db", nil),
        ("bito-wingman.db", nil),
        ("sessionIndex", nil),
        ("dir:user-history", .kimi),
        ("effect-ledger.jsonl", nil),
        ("telemetry", nil)
    ]

    /// Diretorios carregados ou irrelevantes: a varredura nao desce neles.
    private static let pruned = [
        "node_modules", "Caches", "Cache", "logs", "Containers", "Group Containers",
        "Saved Application State", "Application Scripts", "CrashReporter",
        "workspaces", "runtimes", "extensions", "builtin_skills", "tool-output"
    ]

    public static func scan(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> [Finding] {
        let bases: [(URL, Int)] = [
            (home, 3),
            (home.appendingPathComponent("Library/Application Support"), 2),
            (home.appendingPathComponent(".local/share"), 3),
            (home.appendingPathComponent(".config"), 2)
        ]
        var findings: [Finding] = []
        var seen = Set<String>()
        for (base, maxDepth) in bases {
            guard
                let names = try? FileManager.default.contentsOfDirectory(
                    at: base, includingPropertiesForKeys: [.isDirectoryKey])
            else { continue }
            var queue: [(URL, Int)] = names.map { ($0, 0) }
            while let (url, depth) = queue.popLast() {
                let values = try? url.resourceValues(forKeys: [.isDirectoryKey])
                let isDir = values?.isDirectory ?? false
                let name = url.lastPathComponent
                if let match = signatureMatch(name, directory: isDir) {
                    let path = url.path
                    if seen.insert(path).inserted {
                        findings.append(Finding(path: path, tool: match.tool))
                    }
                    continue
                }
                guard isDir, depth < maxDepth, !pruned.contains(name) else { continue }
                if let children = try? FileManager.default.contentsOfDirectory(
                    at: url, includingPropertiesForKeys: [.isDirectoryKey]) {
                    queue.append(contentsOf: children.map { ($0, depth + 1) })
                }
            }
        }
        return findings.sorted { $0.path < $1.path }
    }

    private struct SignatureMatch {
        var tool: ToolID?
    }

    private static func signatureMatch(_ name: String, directory: Bool) -> SignatureMatch? {
        for (signature, tool) in signatures {
            if signature.hasPrefix("dir:") {
                if directory && name == String(signature.dropFirst("dir:".count)) {
                    return SignatureMatch(tool: tool)
                }
            } else if !directory && name.contains(signature) {
                return SignatureMatch(tool: tool)
            }
        }
        return nil
    }
}
