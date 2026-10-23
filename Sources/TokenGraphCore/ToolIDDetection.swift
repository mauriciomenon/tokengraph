import Foundation

extension ToolID {
    public var isPresentOnDisk: Bool {
        if self == .cursor {
            let database = AppPaths.cursorStateDatabase
            return FileManager.default.fileExists(atPath: database.path)
        }
        return sessionRoots.contains { ToolID.hasToolContent(atPath: $0.path) }
    }

    /// Pasta que so guarda skills, plugins e afins (instaladas por gerenciadores
    /// de skills em toda pasta de ferramenta conhecida) nao prova a ferramenta
    /// instalada. Arquivo (banco, historico) ou qualquer outro conteudo prova.
    public static func hasToolContent(atPath path: String) -> Bool {
        var directory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: path, isDirectory: &directory) else { return false }
        guard directory.boolValue else { return true }
        guard let entries = try? FileManager.default.contentsOfDirectory(atPath: path) else { return true }
        let ignored: Set<String> = [".DS_Store"]
        return entries.contains { !ignored.contains($0) && !ExtraJSONLLoader.excludedDirectories.contains($0) }
    }

    /// Nomes de diretorio usados para derivar variantes de descoberta em
    /// ~/.<alias>, ~/.local/share/<alias> e ~/.config/<alias>.
    public var directoryAliases: [String] {
        switch self {
        case .ccswitch: ["ccswitch", "cc-switch"]
        case .aider: ["aider", "aider-desk"]
        case .minimax: ["minimax", "minimax-agent", "minimax-code"]
        case .mimo: ["mimo", "mimocode"]
        case .opencodex: ["opencodex"]
        case .bito: ["bitowingman"]
        case .antigravity: ["gemini/antigravity"]
        case .qcoder: ["qcoder", "qoder"]
        case .claude, .codex, .cursor, .opencode, .piCLI, .gemini, .omp, .agy, .hermes, .grok,
            .codewhale, .dsh, .codeamp, .freeamp, .vscode, .cursorAgent, .devin, .minicode, .kimi,
            .openclaude,
            .cline, .continueAgent, .factory, .kiro, .openclaw, .qwen, .roo, .copilot,
            .kilocode, .augment, .codeium, .ccMirror, .windsurf, .amp, .zcode:
            [rawValue]
        }
    }

    /// Raizes de descoberta: as raizes canonicas de uso mais variantes comuns
    /// de instalacao. Servem a deteccao e disponibilidade; os leitores e os
    /// stamps continuam usando sessionRoots.
    public var discoveryRoots: [URL] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        // XDG_DATA_HOME/XDG_CONFIG_HOME ainda nao entram: os leitores usam os caminhos padrao, e detectar
        // uma pasta que nao seria lida engana (pendencia no RECOVERY_BACKLOG).
        var roots = sessionRoots
        for alias in directoryAliases {
            roots.append(home.appendingPathComponent(".local/share/\(alias)"))
            roots.append(home.appendingPathComponent(".config/\(alias)"))
            roots.append(home.appendingPathComponent(".\(alias)"))
        }
        var seen: Set<String> = []
        return roots.filter { seen.insert($0.path).inserted }
    }
}
