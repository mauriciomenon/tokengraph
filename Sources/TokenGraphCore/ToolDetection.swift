import Foundation

public struct ToolDetection: Identifiable, Sendable, Codable {
    public let tool: ToolID
    public let dataPaths: [String]
    public let programPaths: [String]
    public var id: ToolID { tool }

    public static var dataRoots: [ToolID: [URL]] { dataRoots(custom: [:]) }

    /// Raizes de deteccao: caminhos canonicos e variantes por ferramenta mais
    /// as origens que o usuario adicionou na janela de ferramentas.
    public static func dataRoots(custom: [ToolID: [URL]]) -> [ToolID: [URL]] {
        var roots = Dictionary(uniqueKeysWithValues: ToolID.allCases.map { ($0, $0.discoveryRoots) })
        roots[.cursor] = [AppPaths.cursorStateDatabase]
        for (tool, extra) in custom {
            roots[tool, default: []].append(contentsOf: extra)
        }
        return roots
    }

    public static var executableDirectories: [URL] {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let paths =
            (ProcessInfo.processInfo.environment["PATH"] ?? "").split(separator: ":").map(String.init)
            + ["/opt/homebrew/bin", "/usr/local/bin", "\(home)/.local/bin", "\(home)/.cargo/bin", "\(home)/.bun/bin"]
            + ShellProfile.current.pathDirectories  // PATH dos arquivos do shell (aberto pelo Finder)
            + managerDirectories(home: FileManager.default.homeDirectoryForCurrentUser)
        return Array(Set(paths.filter { $0.hasPrefix("/") })).sorted().map { URL(fileURLWithPath: $0) }
    }

    /// Pastas de programas dos gestores de Node e afins (nvm, fnm, volta, pnpm, mise, asdf, npm global,
    /// deno, yarn). CLIs instalados por `npm i -g` moram ali, e o PATH que esses gestores montam no shell
    /// (via `source`/`eval`) nao chega ao app aberto pelo Finder. Pasta inexistente e inofensiva: a
    /// varredura so confere o executavel.
    static func managerDirectories(home: URL, environment: [String: String] = ToolID.processEnvironment)
        -> [String] {
        let data = ToolID.dataHome(home: home, environment: environment)
        let config = ToolID.configHome(home: home, environment: environment)
        // pnpm: `PNPM_HOME` (~/Library/pnpm ou, com XDG, $XDG_DATA_HOME/pnpm) e o `bin` das versoes novas.
        let fixed = [".volta/bin", "Library/pnpm", "Library/pnpm/bin", ".npm-global/bin", ".asdf/shims", ".deno/bin",
                     ".yarn/bin"].map { home.appendingPathComponent($0).path }
            + ["mise/shims", "pnpm", "pnpm/bin"].map { data.appendingPathComponent($0).path }
        // Uma pasta `bin` por versao instalada. nvm vai para $XDG_CONFIG_HOME/nvm quando a variavel existe;
        // fnm ainda reconhece o legado ~/.fnm.
        let versioned = [
            (home.appendingPathComponent(".nvm/versions/node"), "bin"),
            (config.appendingPathComponent("nvm/versions/node"), "bin"),
            (home.appendingPathComponent(".fnm/node-versions"), "installation/bin"),
            (data.appendingPathComponent("fnm/node-versions"), "installation/bin"),
            (home.appendingPathComponent("Library/Application Support/fnm/node-versions"), "installation/bin")
        ].flatMap { folder, suffix in
            ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).sorted()
                .map { folder.appendingPathComponent($0).appendingPathComponent(suffix).path }
        }
        return fixed + versioned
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
        exists: (String) -> Bool = { ToolID.hasToolContent(atPath: $0) },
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
            return ToolDetection(
                tool: tool, dataPaths: Array(Set(data)).sorted(),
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
