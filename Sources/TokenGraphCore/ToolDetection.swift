import Foundation

public struct ToolDetection: Identifiable, Sendable {
    public let tool: ToolID
    public let dataPaths: [String]
    public let programPaths: [String]
    public var id: ToolID { tool }

    public static var dataRoots: [ToolID: [URL]] {
        var roots = Dictionary(uniqueKeysWithValues: ToolID.allCases.map { ($0, $0.sessionRoots) })
        roots[.cursor] = [FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Cursor/User/globalStorage/state.vscdb")]
        return roots
    }

    public static var executableDirectories: [URL] {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let paths = (ProcessInfo.processInfo.environment["PATH"] ?? "").split(separator: ":").map(String.init)
            + ["/opt/homebrew/bin", "/usr/local/bin", "\(home)/.local/bin", "\(home)/.cargo/bin", "\(home)/.bun/bin"]
        return Array(Set(paths.filter { $0.hasPrefix("/") })).sorted().map { URL(fileURLWithPath: $0) }
    }

    /// Consulta locais conhecidos sem ler historicos nem executar programas.
    public static func scan(
        roots: [ToolID: [URL]] = ToolDetection.dataRoots,
        executableDirectories: [URL] = ToolDetection.executableDirectories,
        applicationDirectories: [URL] = [
            URL(fileURLWithPath: "/Applications"),
            FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications")
        ],
        exists: (String) -> Bool = { FileManager.default.fileExists(atPath: $0) },
        executable: (String) -> Bool = {
            var directory: ObjCBool = false
            return FileManager.default.fileExists(atPath: $0, isDirectory: &directory)
                && !directory.boolValue && FileManager.default.isExecutableFile(atPath: $0)
        }
    ) -> [ToolDetection] {
        ToolID.allCases.map { tool in
            let data = (roots[tool] ?? []).map(\.path).filter(exists)
            let commands = executableDirectories.flatMap { directory in
                commandNames(for: tool).map { directory.appendingPathComponent($0).path }
            }.filter(executable)
            let applications = applicationDirectories.flatMap { directory in
                (applicationNames[tool] ?? []).map { directory.appendingPathComponent($0) }
            }.filter { exists($0.appendingPathComponent("Contents/Info.plist").path) }.map(\.path)
            return ToolDetection(tool: tool, dataPaths: Array(Set(data)).sorted(),
                                 programPaths: Array(Set(commands + applications)).sorted())
        }.sorted { $0.tool.title.localizedStandardCompare($1.tool.title) == .orderedAscending }
    }

    private static func commandNames(for tool: ToolID) -> [String] {
        switch tool {
        case .cursorAgent: ["cursor-agent"]
        case .vscode: ["code"]
        case .ccswitch: ["ccswitch", "cc-switch"]
        case .ccMirror: ["cc-mirror"]
        case .factory: ["droid"]
        case .kiro: ["kiro", "kiro-cli"]
        case .continueAgent: ["cn"]
        case .roo, .kilocode, .augment, .codeium: []
        default: [tool.rawValue]
        }
    }

    private static let applicationNames: [ToolID: [String]] = [
        .codex: ["Codex.app"],
        .opencode: ["OpenCode.app"],
        .devin: ["Devin.app", "Devin - Next.app"],
        .minimax: ["MiniMax Code.app"],
        .cursor: ["Cursor.app"],
        .vscode: ["Visual Studio Code.app"],
        .windsurf: ["Windsurf.app"],
        .kiro: ["Kiro.app"],
        .ccswitch: ["CC Switch.app", "CCSwitch.app"],
        .zcode: ["ZCode.app"]
    ]
}
