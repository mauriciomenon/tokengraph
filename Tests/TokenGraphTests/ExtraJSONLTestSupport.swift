import Foundation
@testable import TokenGraphCore

/// Atalho dos testes para o leitor de uso solto em JSON: valor invalido vira lista vazia.
extension ExtraJSONLLoader {
    static func eventosParaTeste(
        _ value: Any, tool: ToolID, fallback: Date? = nil, onUndated: (() -> Void)? = nil
    ) -> [TokenEvent] {
        (try? checkedEventsFromValue(value, tool: tool, fallback: fallback, onUndated: onUndated)) ?? []
    }
}
