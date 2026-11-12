import Foundation
import SwiftUI

public enum ToolID: String, CaseIterable, Identifiable, Codable, Sendable, Hashable {
    case claude, codex, cursor, opencode
    case piCLI = "pi"
    case gemini, antigravity
    case omp, agy, hermes, grok, mimo, codewhale
    case dsh, codeamp, freeamp
    case vscode, cursorAgent, qcoder, devin, minicode, kimi
    case ccswitch, openclaude
    case cline, continueAgent, factory, kiro, openclaw, qwen, roo, copilot, aider
    case kilocode, minimax, augment, codeium, ccMirror, windsurf, amp
    case zcode
    case opencodex
    case bito

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .claude: "Claude Code"
        case .codex: "Codex"
        case .cursor: "Cursor"
        case .opencode: "Open Code"
        case .piCLI: "Pi"
        case .gemini: "Gemini CLI"
        case .antigravity: "Antigravity"
        case .omp: "Oh My Pi / OMP"
        case .agy: "Agy"
        case .hermes: "Hermes"
        case .grok: "Grok"
        case .mimo: "Mimo"
        case .codewhale: "CodeWhale"
        case .dsh: "DeepSeek Harness"
        case .codeamp: "CodeAmp"
        case .freeamp: "FreeAmp"
        case .vscode: "VS Code"
        case .cursorAgent: "Cursor Agent"
        case .qcoder: "Qoder"
        case .devin: "Devin"
        case .minicode: "MiniCode"
        case .kimi: "Kimi CLI"
        case .ccswitch: "CCSwitch"
        case .openclaude: "OpenClaude"
        case .cline: "Cline"
        case .continueAgent: "Continue"
        case .factory: "Factory"
        case .kiro: "Kiro"
        case .openclaw: "OpenClaw"
        case .qwen: "Qwen CLI"
        case .roo: "Roo"
        case .copilot: "Copilot"
        case .aider: "Aider"
        case .kilocode: "Kilo Code"
        case .minimax: "MiniMax"
        case .augment: "Augment"
        case .codeium: "Codeium"
        case .ccMirror: "CC Mirror"
        case .windsurf: "Windsurf"
        case .amp: "Amp"
        case .zcode: "Zcode"
        case .opencodex: "OpenCodex"
        case .bito: "Bito Wingman"
        }
    }

    /// Pasta definida por variavel de ambiente (`CODEX_HOME`, `CLAUDE_CONFIG_DIR`, `XDG_DATA_HOME`,
    /// `XDG_CONFIG_HOME`): so caminho absoluto e nao vazio. Vale quando o app herda o ambiente (aberto pelo
    /// terminal); aberto pelo Finder, ficam os caminhos padrao e as origens adicionais.
    static func environmentDirectory(
        _ name: String, environment: [String: String] = processEnvironment
    ) -> URL? {
        guard let value = environment[name]?.trimmingCharacters(in: .whitespaces), value.hasPrefix("/") else {
            return nil
        }
        return URL(fileURLWithPath: value, isDirectory: true)
    }

    /// Ambiente do processo lido uma vez: `ProcessInfo.environment` monta um dicionario novo a cada
    /// chamada, e as raizes sao consultadas em lacos quentes (carimbos, leitores).
    /// As pastas permitidas lidas dos arquivos do shell (`ShellProfile`) valem quando o processo nao as
    /// tem (app aberto pelo Finder); o ambiente do processo prevalece.
    static let processEnvironment = ShellProfile.current.variables
        .merging(ProcessInfo.processInfo.environment) { _, process in process }

    /// Pasta de configuracao do Codex: `CODEX_HOME` ou `~/.codex`.
    static var codexHome: URL {
        environmentDirectory("CODEX_HOME")
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".codex")
    }

    public var sessionRoots: [URL] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        switch self {
        case .claude:
            // `CLAUDE_CONFIG_DIR` muda a pasta do Claude Code; as padrao continuam (historico anterior).
            let custom = Self.environmentDirectory("CLAUDE_CONFIG_DIR").map { [$0.appendingPathComponent("projects")] }
            let roots = (custom ?? []) + [
                home.appendingPathComponent(".claude/projects"),
                ToolID.configHome(home: home).appendingPathComponent("claude/projects")
            ]
            // CLAUDE_CONFIG_DIR=~/.claude repetiria a pasta (cada arquivo lido duas vezes).
            var seen = Set<String>()
            return roots.filter { seen.insert($0.standardizedFileURL.path).inserted }
        case .codex:
            let homes = [Self.codexHome, home.appendingPathComponent(".codex")]
            var seen = Set<String>()
            return homes.filter { seen.insert($0.standardizedFileURL.path).inserted }.flatMap {
                [$0.appendingPathComponent("sessions"), $0.appendingPathComponent("archived_sessions")]
            }
        case .cursor:
            return []
        case .opencode:
            return [ToolID.dataHome(home: home).appendingPathComponent("opencode")]
        case .piCLI:
            return [home.appendingPathComponent(".pi/agent/sessions")]
        case .gemini:
            return [home.appendingPathComponent(".gemini/tmp")]
        case .antigravity:
            return [home.appendingPathComponent(".gemini/antigravity/conversations")]
        case .omp:
            return [home.appendingPathComponent(".omp/agent/sessions")]
        case .agy:
            // Agy e o CLI do Antigravity. A pasta do CLI e a raiz: o
            // `conversation_summaries.db` (visivel) indexa as conversas, e o
            // `AntigravityCLILoader` le o transcript de cada uma direto pelo
            // caminho — o transcript vive em `.system_generated` (pasta oculta,
            // que a varredura pula). O caminho ~/.agy nao existe em instalacao
            // nenhuma vista, entao a ferramenta ficava instalada e sem consumo.
            return [home.appendingPathComponent(".gemini/antigravity-cli")]
        case .hermes:
            return [home.appendingPathComponent(".hermes/state.db")]
        case .grok:
            return [home.appendingPathComponent(".grok/sessions")]
        case .mimo:
            return [
                ToolID.dataHome(home: home).appendingPathComponent("mimocode"),
                home.appendingPathComponent(".mimo"),
                home.appendingPathComponent(".mimocode")
            ]
        case .codewhale:
            return [home.appendingPathComponent(".codewhale/sessions")]
        case .dsh:
            let desktop = home.appendingPathComponent(
                "Library/Application Support/open-deepseek-harness-desktop/dsh-home")
            return [
                home.appendingPathComponent(".dsh/sessions"),
                desktop.appendingPathComponent("sessions"),
                desktop.appendingPathComponent("storages/usage-stats-cache.json"),
                home.appendingPathComponent(".dsh/dsh-usage")
            ]
        case .codeamp:
            return [home.appendingPathComponent(".codeamp")]
        case .freeamp:
            return [home.appendingPathComponent(".freeamp")]
        case .vscode:
            return [
                home.appendingPathComponent("Library/Application Support/Code/User/globalStorage/github.copilot-chat"),
                home.appendingPathComponent(
                    "Library/Application Support/Code - Insiders/User/globalStorage/github.copilot-chat")
            ]
        case .cursorAgent:
            return [ToolID.dataHome(home: home).appendingPathComponent("cursor-agent")]
        case .qcoder:
            return [home.appendingPathComponent(".qcoder"), home.appendingPathComponent(".qoder/projects")]
        case .devin:
            return [
                ToolID.dataHome(home: home).appendingPathComponent("devin/cli/sessions.db"),
                home.appendingPathComponent("Library/Application Support/Devin/User/globalStorage/state.vscdb"),
                home.appendingPathComponent("Library/Application Support/Devin - Next/User/globalStorage/state.vscdb")
            ]
        case .minicode:
            return [home.appendingPathComponent(".minicode")]
        case .kimi:
            return [home.appendingPathComponent(".kimi/sessions"), home.appendingPathComponent(".kimi/user-history")]
        case .ccswitch:
            return [
                home.appendingPathComponent(".ccswitch"),
                home.appendingPathComponent(".cc-switch"),
                ToolID.configHome(home: home).appendingPathComponent("ccswitch")
            ]
        case .openclaude:
            return [
                home.appendingPathComponent(".openclaude"),
                ToolID.configHome(home: home).appendingPathComponent("openclaude")
            ]
        case .cline:
            return [home.appendingPathComponent(".cline")]
        case .continueAgent:
            return [home.appendingPathComponent(".continue")]
        case .factory:
            return [home.appendingPathComponent(".factory")]
        case .kiro:
            return [home.appendingPathComponent(".kiro")]
        case .openclaw:
            return [home.appendingPathComponent(".openclaw")]
        case .qwen:
            return [home.appendingPathComponent(".qwen")]
        case .roo:
            return [home.appendingPathComponent(".roo")]
        case .copilot:
            return [home.appendingPathComponent(".copilot")]
        case .aider:
            return [home.appendingPathComponent(".aider-desk"), home.appendingPathComponent(".aider")]
        case .kilocode:
            return [home.appendingPathComponent(".kilocode")]
        case .minimax:
            return [
                home.appendingPathComponent(".minimax"),
                home.appendingPathComponent(".minimax-agent"),
                home.appendingPathComponent(".minimax-code")
            ]
        case .augment:
            return [home.appendingPathComponent(".augment")]
        case .codeium:
            return [home.appendingPathComponent(".codeium")]
        case .ccMirror:
            return [home.appendingPathComponent(".cc-mirror")]
        case .windsurf:
            return [
                home.appendingPathComponent(".windsurf"),
                home.appendingPathComponent("Library/Application Support/Windsurf")
            ]
        case .amp:
            return [
                home.appendingPathComponent(".amp"),
                ToolID.configHome(home: home).appendingPathComponent("amp")
            ]
        case .zcode:
            return [
                home.appendingPathComponent(".zcode/cli/db/db.sqlite"), home.appendingPathComponent(".zcode/cli/agents")
            ]
        case .bito:
            return [home.appendingPathComponent(".bitowingman/data")]
        case .opencodex:
            return [home.appendingPathComponent(".opencodex")]
        }
    }

    /// Comandos de linha de comando que caracterizam a ferramenta instalada.
    public var commandNames: [String] {
        switch self {
        case .cursorAgent: ["cursor-agent"]
        case .vscode: ["code", "code-insiders"]
        case .ccswitch: ["ccswitch", "cc-switch"]
        case .ccMirror: ["cc-mirror"]
        case .qcoder: ["qcoder", "qoder"]
        case .factory: ["droid"]
        case .kiro: ["kiro", "kiro-cli"]
        case .continueAgent: ["cn"]
        case .roo, .kilocode, .augment, .codeium: []
        default: [rawValue]
        }
    }

    /// Bundles de aplicativo que caracterizam a ferramenta instalada.
    public var applicationNames: [String] {
        switch self {
        case .codex: ["Codex.app"]
        case .opencode: ["OpenCode.app"]
        case .devin: ["Devin.app", "Devin - Next.app"]
        case .minimax: ["MiniMax Code.app"]
        case .cursor: ["Cursor.app"]
        case .vscode: ["Visual Studio Code.app", "Visual Studio Code - Insiders.app"]
        case .windsurf: ["Windsurf.app"]
        case .kiro: ["Kiro.app"]
        case .ccswitch: ["CC Switch.app", "CCSwitch.app"]
        case .zcode: ["ZCode.app"]
        case .opencodex: ["OpenCodex.app"]
        case .mimo: ["Xiaomi MiMo AI.app"]
        case .qcoder: ["Qoder.app", "Qoder IDE.app"]
        case .dsh: ["DSH Desktop.app", "Open DeepSeek Harness Desktop.app"]
        default: []
        }
    }
}

extension ToolID {
    public var defaultHex: UInt32 {
        switch self {
        case .claude: 0xD97757
        case .codex: 0x4F46E5
        case .cursor: 0xF97316
        case .opencode: 0x22D3EE
        case .piCLI: 0x10B981
        case .gemini: 0x4285F4
        case .antigravity: 0x0F9D58
        case .omp: 0xC2410C
        case .agy: 0xA855F7
        case .hermes: 0xEAB308
        case .grok: 0xA3A3A3
        case .mimo: 0x14B8A6
        case .codewhale: 0x0EA5E9
        case .dsh: 0x4D6BFE
        case .codeamp: 0xB45309
        case .freeamp: 0x0E7490
        case .vscode: 0x007ACC
        case .cursorAgent: 0xFB923C
        case .qcoder: 0x84CC16
        case .devin: 0x6366F1
        case .minicode: 0xF59E0B
        case .kimi: 0xA16207
        case .ccswitch: 0x94A3B8
        case .openclaude: 0xEA580C
        case .cline: 0x38BDF8
        case .continueAgent: 0x22C55E
        case .factory: 0x78716C
        case .kiro: 0xC084FC
        case .openclaw: 0x7C3AED
        case .qwen: 0x6366F1
        case .roo: 0xFBBF24
        case .copilot: 0xA855F7
        case .aider: 0x2DD4BF
        case .kilocode: 0x1D4ED8
        case .minimax: 0xEF4444
        case .augment: 0x8B5CF6
        case .codeium: 0x06B6D4
        case .ccMirror: 0x64748B
        case .windsurf: 0x0EA5E9
        case .amp: 0xB91C1C
        case .zcode: 0x65A30D
        case .opencodex: 0xA78BFA
        case .bito: 0x0891B2
        }
    }
}

extension ToolID {
    /// Pasta de dados XDG: `XDG_DATA_HOME` ou `~/.local/share` (OpenCode, MiMo, Devin e afins gravam ali).
    /// Leitores, carimbos, deteccao e skills usam esta mesma raiz, entao nunca divergem.
    static func dataHome(
        home: URL = FileManager.default.homeDirectoryForCurrentUser, environment: [String: String] = processEnvironment
    ) -> URL {
        xdgDirectory("XDG_DATA_HOME", fallback: ".local/share", home: home, environment: environment)
    }

    /// Pasta de configuracao XDG: `XDG_CONFIG_HOME` ou `~/.config`.
    static func configHome(
        home: URL = FileManager.default.homeDirectoryForCurrentUser, environment: [String: String] = processEnvironment
    ) -> URL {
        xdgDirectory("XDG_CONFIG_HOME", fallback: ".config", home: home, environment: environment)
    }

    /// A variavel so vale para a pasta pessoal de verdade: com outra (testes), fica o caminho padrao dela.
    private static func xdgDirectory(
        _ name: String, fallback: String, home: URL, environment: [String: String]
    ) -> URL {
        let real = FileManager.default.homeDirectoryForCurrentUser.standardizedFileURL
        if home.standardizedFileURL == real, let custom = environmentDirectory(name, environment: environment) {
            return custom
        }
        return home.appendingPathComponent(fallback)
    }
}
