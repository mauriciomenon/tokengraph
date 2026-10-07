import Foundation

/// Erro mostrado ao usuario: frase curta em portugues e detalhe tecnico a parte.
public struct ErrorLogEntry: Codable, Sendable, Identifiable, Equatable {
    public var id = UUID()
    public var date: Date
    public var source: String
    public var message: String
    public var detail: String

    public init(date: Date, source: String, message: String, detail: String) {
        self.date = date
        self.source = source
        self.message = message
        self.detail = detail
    }

    /// Mesmo erro repetido entre recargas nao vira entrada nova.
    var key: String { source + "\u{1F}" + detail }
}

/// Registro circular de erros: guarda os `capacity` mais recentes.
public struct ErrorLog: Codable, Sendable, Equatable {
    public static let capacity = 300
    public private(set) var entries: [ErrorLogEntry] = []

    public init(entries: [ErrorLogEntry] = []) {
        self.entries = Array(entries.suffix(Self.capacity))
    }

    /// Acrescenta somente erros que nao estavam ativos na recarga anterior.
    mutating func record(_ current: [ErrorLogEntry], previouslyActive: [ErrorLogEntry]) {
        let known = Set(previouslyActive.map(\.key))
        entries.append(contentsOf: current.filter { !known.contains($0.key) })
        if entries.count > Self.capacity { entries.removeFirst(entries.count - Self.capacity) }
    }

    /// Falha de leitura de uma ferramenta em linguagem de gente.
    static func message(tool: String, warning: String) -> String {
        let texto = warning.lowercased()
        if texto.contains("tempo limite") {
            return "Não deu para ler os dados do \(tool) a tempo, nem na segunda tentativa. "
                + "Os números anteriores continuam no gráfico; o app tenta de novo na próxima atualização."
        }
        if texto.contains("mudou durante a leitura") {
            return "O \(tool) estava gravando enquanto o TokenGraph lia. "
                + "Os números anteriores continuam no gráfico; o app tenta de novo na próxima atualização."
        }
        return "Não foi possível ler os dados do \(tool). Os números anteriores continuam no gráfico."
    }

    static func entries(failedTools: [String], statuses: [ToolStatus], other: [String], date: Date)
        -> [ErrorLogEntry] {
        let byTool = Dictionary(statuses.map { ($0.tool.rawValue, $0) }, uniquingKeysWith: { first, _ in first })
        let tools = failedTools.map { raw -> ErrorLogEntry in
            let title = ToolID(rawValue: raw)?.title ?? raw
            let warning = byTool[raw]?.warning ?? "Falha sem detalhe"
            return ErrorLogEntry(date: date, source: title, message: message(tool: title, warning: warning),
                                 detail: warning)
        }
        let geral = other.map {
            ErrorLogEntry(date: date, source: "TokenGraph",
                          message: "Falha ao ler ou gravar os dados do próprio TokenGraph.", detail: $0)
        }
        return tools + geral
    }
}
