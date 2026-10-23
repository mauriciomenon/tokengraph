import Foundation

/// Pasta ou arquivo de origem adicionado pelo usuario para uma ferramenta
/// suportada. Cobre instalacoes fora dos caminhos canonicos.
public struct CustomSource: Identifiable, Equatable, Codable, Sendable {
    public var id: UUID
    public var tool: ToolID
    public var path: String

    public init(id: UUID = UUID(), tool: ToolID, path: String) {
        self.id = id
        self.tool = tool
        self.path = path
    }
}

/// Resultado da validacao de uma origem, pelas mesmas regras da varredura:
/// existencia, leitura e presenca de arquivos reconhecidos pela ferramenta.
public struct SourceValidation: Equatable, Sendable {
    public var path: String
    public var tool: ToolID
    public var exists: Bool
    public var isDirectory: Bool
    public var isReadable: Bool
    public var usageFileCount: Int
    public var problem: String?

    public var isValid: Bool { problem == nil && usageFileCount > 0 }
}

public enum SourceScanner {
    public static var homeDirectory: URL { FileManager.default.homeDirectoryForCurrentUser }

    /// Prazo e teto da validacao: uma origem que nao cabe nisso e ampla demais para ser relida a cada
    /// recarga (os carimbos percorrem a origem inteira).
    static let validationTime: Duration = .seconds(5)
    static let validationEntries = 100_000

    /// Raizes amplas demais para origem: a pasta do usuario, a Library dele, a raiz e afins. A origem
    /// deve ser a pasta (ou o arquivo) da ferramenta.
    static func isTooBroad(_ path: String, home: URL = homeDirectory) -> Bool {
        let home = home.resolvingSymlinksInPath().standardizedFileURL
        let system = ["/", "/Users", "/Users/Shared", "/Volumes", "/System", "/Library", "/Applications",
                      "/private", "/usr", "/etc", "/var", "/tmp", "/opt", "/bin", "/sbin"]
        // Pastas do usuario amplas demais (Documentos e afins podem: o macOS pede permissao uma vez).
        let personal = ["", "Library", "Library/Application Support"]
        let broad = Set((system + personal.map { $0.isEmpty ? home.path : home.appendingPathComponent($0).path })
            .flatMap { [$0, canonical($0)] })
        return broad.contains(canonical(path))
    }

    /// Caminho comparavel: links resolvidos (/tmp e /etc apontam para /private) e o volume de dados do macOS
    /// (/System/Volumes/Data/Users/... e a mesma home) tirado do comeco.
    private static func canonical(_ path: String) -> String {
        let resolved = URL(fileURLWithPath: path).resolvingSymlinksInPath().standardizedFileURL.path
        let data = "/System/Volumes/Data"
        if resolved == data { return "/" }
        return resolved.hasPrefix(data + "/") ? String(resolved.dropFirst(data.count)) : resolved
    }

    public static func expand(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return trimmed }
        if trimmed == "~" { return homeDirectory.path }
        if trimmed.hasPrefix("~/") {
            return homeDirectory.appendingPathComponent(String(trimmed.dropFirst(2))).path
        }
        return (trimmed as NSString).expandingTildeInPath
    }

    /// Valida sem executar programas: existencia, permissao de leitura e
    /// contagem de arquivos que o carregador aceitaria nessa origem.
    public static func validate(_ raw: String, tool: ToolID, limit: Int = 500) -> SourceValidation {
        let path = expand(raw)
        var result = SourceValidation(
            path: path, tool: tool, exists: false, isDirectory: false, isReadable: false,
            usageFileCount: 0, problem: nil
        )
        guard !path.isEmpty else {
            result.problem = "Informe uma pasta."
            return result
        }
        guard !isTooBroad(path) else {
            result.problem = "Pasta ampla demais. Escolha a pasta da ferramenta, por exemplo ~/.ferramenta."
            return result
        }
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory) else {
            result.problem = "Caminho nao encontrado."
            return result
        }
        result.exists = true
        result.isDirectory = isDirectory.boolValue
        guard FileManager.default.isReadableFile(atPath: path) else {
            result.problem = "Sem permissao de leitura nesse caminho."
            return result
        }
        result.isReadable = true
        let url = URL(fileURLWithPath: path)
        do {
            guard let count = try usageFileCount(
                in: url, tool: tool, isDirectory: result.isDirectory, limit: limit)
            else {
                result.problem = "Pasta grande demais para conferir em \(validationTime.components.seconds) s. "
                    + "Escolha a subpasta onde a ferramenta guarda o histórico."
                return result
            }
            result.usageFileCount = count
        } catch {
            result.problem = "Falha ao varrer a pasta: \(error.localizedDescription)"
            return result
        }
        if result.usageFileCount == 0 {
            result.problem = "Nenhum arquivo de uso de \(tool.title) reconhecido aqui."
        }
        return result
    }

    /// Arquivos que o leitor aceitaria, pelas regras dele (sem ocultos, com as pastas que ele exclui), ate
    /// `limit`. nil = a pasta nao coube no prazo/teto da validacao.
    static func usageFileCount(
        in url: URL, tool: ToolID, isDirectory: Bool, limit: Int,
        time: Duration = validationTime, entries: Int = validationEntries
    ) throws -> Int? {
        if !isDirectory {
            let root = url.deletingLastPathComponent()
            return UsageSources.accepts(url, tool: tool, in: root) ? 1 : 0
        }
        let extensions = UsageSources.extensions(for: tool)
        var scanner = BoundedScan(
            budget: .init(maxDepth: 32, maxEntries: entries, maxEntriesPerTopLevel: entries,
                          deadline: ContinuousClock.now.advanced(by: time)),
            prunedPaths: [])
        // Pastas que o leitor ignora, mais node_modules (nao gasta o prazo da validacao).
        scanner.prunedNames = UsageSources.excludedDirectories(for: tool).union(["node_modules"])
        var count = 0
        let outcome = try scanner.walk(url) { file, isDirectory in
            guard !file.lastPathComponent.hasPrefix(".") else { return false }
            if !isDirectory, count < limit, extensions.contains(file.pathExtension.lowercased()),
               UsageSources.accepts(file, tool: tool, in: url) {
                count += 1
            }
            return true
        }
        // Subpasta ilegivel: o leitor falharia nela a cada recarga; a origem nao e aceita pela metade.
        if let first = outcome.unreadable.first {
            let lugar = first == "." ? url.path : url.appendingPathComponent(first).path
            throw LoaderError.message("sem permissao de leitura em \(lugar)")
        }
        return outcome.resumeAt == nil ? count : nil
    }
}
