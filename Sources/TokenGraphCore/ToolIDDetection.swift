import Foundation

extension ToolID {
    public var isPresentOnDisk: Bool {
        if self == .cursor {
            let database = FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Library/Application Support/Cursor/User/globalStorage/state.vscdb")
            return FileManager.default.fileExists(atPath: database.path)
        }
        return sessionRoots.contains { FileManager.default.fileExists(atPath: $0.path) }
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
