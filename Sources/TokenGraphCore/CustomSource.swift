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

    /// Pasta sugerida no formulario: a pasta inicial do usuario.
    public static var defaultPath: String { homeDirectory.path }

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
            result.usageFileCount = try usageFileCount(
                in: url, tool: tool, isDirectory: result.isDirectory, limit: limit)
        } catch {
            result.problem = "Falha ao varrer a pasta: \(error.localizedDescription)"
            return result
        }
        if result.usageFileCount == 0 {
            result.problem = "Nenhum arquivo de uso de \(tool.title) reconhecido aqui."
        }
        return result
    }

    private static func usageFileCount(
        in url: URL, tool: ToolID, isDirectory: Bool, limit: Int
    ) throws -> Int {
        if !isDirectory {
            let root = url.deletingLastPathComponent()
            return UsageSources.accepts(url, tool: tool, in: root) ? 1 : 0
        }
        let files = try FileWalker.filesChecked(
            in: url, extensions: UsageSources.extensions(for: tool),
            excludingDirectories: UsageSources.excludedDirectories(for: tool)
        )
        return files.lazy.filter { UsageSources.accepts($0, tool: tool, in: url) }.prefix(limit).count
    }
}
