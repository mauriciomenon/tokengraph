import Foundation

/// Nome de modelo e um identificador ou um rotulo curto ("gpt-5", "Gemini 3.8 Flash (High)"), nunca texto
/// de prompt nem JSON. Um leitor que extrai o nome de texto livre ou de um objeto pode errar; este e o
/// ultimo filtro, em `TokenEvent.init`, para o erro nao chegar a grafico, mapa de calor nem banco.
enum ModelNameCheck {
    static let maxLength = 100
    static let maxWords = 8

    static func isPlausible(_ name: String) -> Bool {
        guard name.count <= maxLength, !name.contains("\n"), !name.hasPrefix("{"), !name.hasPrefix("[") else {
            return false
        }
        return name.split(whereSeparator: \.isWhitespace).count <= maxWords
    }

    /// Modelo de um campo que pode ser texto ou objeto `{"id": ..., "providerID": ...}` (OpenCode grava os dois
    /// formatos): o texto vale como esta; o objeto vale pelo `id`.
    static func name(fromRaw raw: String) -> String {
        guard raw.hasPrefix("{"), let data = raw.data(using: .utf8),
            let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return raw }
        return JSONValue.string(object["id"]) ?? JSONValue.string(object["modelID"]) ?? raw
    }
}
