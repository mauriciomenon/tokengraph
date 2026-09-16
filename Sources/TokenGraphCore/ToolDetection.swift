import Foundation

public struct ToolDetection: Identifiable, Sendable {
    public let tool: ToolID
    public let dataPaths: [String]
    public let programPaths: [String]
    public var id: ToolID { tool }

    public static var dataRoots: [ToolID: [URL]] { dataRoots(custom: [:]) }

    /// Raizes de deteccao: caminhos canonicos e variantes por ferramenta mais
    /// as origens que o usuario adicionou na janela de ferramentas.
    public static func dataRoots(custom: [ToolID: [URL]]) -> [ToolID: [URL]] {
        var roots = Dictionary(uniqueKeysWithValues: ToolID.allCases.map { ($0, $0.discoveryRoots) })
        roots[.cursor] = [FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Cursor/User/globalStorage/state.vscdb")]
        for (tool, extra) in custom {
            roots[tool, default: []].append(contentsOf: extra)
        }
        return roots
    }

    public static var executableDirectories: [URL] {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let paths = (ProcessInfo.processInfo.environment["PATH"] ?? "").split(separator: ":").map(String.init)
            + ["/opt/homebrew/bin", "/usr/local/bin", "\(home)/.local/bin", "\(home)/.cargo/bin", "\(home)/.bun/bin"]
        return Array(Set(paths.filter { $0.hasPrefix("/") })).sorted().map { URL(fileURLWithPath: $0) }
    }

    /// Agentes conhecidos sem integracao de leitura no TokenGraph. Aparecem em
    /// Settings quando encontrados no PATH, sem criar ferramenta ficticia.
    public static let unsupportedAgents: [String] = [
        "crush", "goose", "gptme", "openhands", "sweep", "github-copilot-cli"
    ]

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
                tool.commandNames.map { directory.appendingPathComponent($0).path }
            }.filter(executable)
            let applications = applicationDirectories.flatMap { directory in
                tool.applicationNames.map { directory.appendingPathComponent($0) }
            }.filter { exists($0.appendingPathComponent("Contents/Info.plist").path) }.map(\.path)
            return ToolDetection(tool: tool, dataPaths: Array(Set(data)).sorted(),
                                 programPaths: Array(Set(commands + applications)).sorted())
        }.sorted { $0.tool.title.localizedStandardCompare($1.tool.title) == .orderedAscending }
    }

    /// Agentes sem integracao encontrados como executaveis nos diretorios de comando.
    public static func scanUnsupportedAgents(
        names: [String] = ToolDetection.unsupportedAgents,
        executableDirectories: [URL] = ToolDetection.executableDirectories,
        executable: (String) -> Bool = {
            var directory: ObjCBool = false
            return FileManager.default.fileExists(atPath: $0, isDirectory: &directory)
                && !directory.boolValue && FileManager.default.isExecutableFile(atPath: $0)
        }
    ) -> [String] {
        guard !names.isEmpty else { return [] }
        let known = Set(ToolID.allCases.flatMap(\.commandNames))
        return names.filter { candidate in
            !known.contains(candidate)
            && executableDirectories.contains { executable($0.appendingPathComponent(candidate).path) }
        }.sorted()
    }
}
