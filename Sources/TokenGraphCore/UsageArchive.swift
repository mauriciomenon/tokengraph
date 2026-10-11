import Darwin
import Foundation
import SQLite3

/// Historico transacional separado do indice das fontes que ainda existem.
enum UsageArchive {
    enum Failure: LocalizedError {
        case sqlite(String)
        case schema(Int32)
        case invalidEvent
        case duplicateIdentity(ToolID)
        case corrupt(String)
        /// Prazo da leitura/gravacao esgotado (inclui o `interrupted` do SQLite
        /// disparado pelo prazo). Reconhecido por `SQLite.isTimeout`, entao ganha a
        /// segunda tentativa como as fontes das ferramentas.
        case timeout(String)
        var errorDescription: String? {
            switch self {
            case .timeout(let detail): "Historico SQLite: \(detail)"
            case .sqlite(let detail): "Historico SQLite: \(detail)"
            case .schema(let version): "Versao do historico nao suportada: \(version)"
            case .invalidEvent: "Evento de uso invalido no historico"
            case .duplicateIdentity(let tool): "Identidade duplicada com consumo divergente: \(tool.rawValue)"
            case .corrupt(let detail): "Historico SQLite corrompido: \(detail)"
            }
        }
    }

    static let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
    static let eventColumns = """
        reference_date,tool,model,input_tokens,output_tokens,cache_tokens,total_tokens,
        provider,qualified_model,model_fallback,source_event_id,metadata_json,event_date
        """

    /// As mesmas colunas, com a evidencia bruta (`rawUsageJSON`, `sourceUsageJSON`: 70% do metadata)
    /// removida pelo proprio SQLite. Leitura que descarta a evidencia nao a traz para o Swift
    /// decodificar. JSON invalido segue intacto para o decodificador acusar a corrupcao como antes.
    static let leanEventColumns = eventColumns.replacingOccurrences(
        of: "metadata_json",
        with: """
            CASE WHEN json_valid(metadata_json)
              THEN json_remove(metadata_json,'$.rawUsageJSON','$.sourceUsageJSON') ELSE metadata_json END
            """)

    static func isCorruption(_ error: Error) -> Bool {
        if let decoding = error as? DecodingError {
            if case .dataCorrupted(let context) = decoding { return context.codingPath.isEmpty }
            return true
        }
        guard let failure = error as? Failure else { return false }
        switch failure {
        case .corrupt, .invalidEvent: return true
        case .sqlite, .schema, .duplicateIdentity, .timeout: return false
        }
    }

}
