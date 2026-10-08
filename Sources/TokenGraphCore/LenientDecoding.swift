import Foundation

/// Decode tolerante do settings.json: um valor fora do catalogo (preset
/// aposentado, ferramenta renomeada, tipo de grafico removido) cai no padrao do
/// campo em vez de derrubar o arquivo inteiro, que voltaria ao padrao de fabrica.
extension KeyedDecodingContainer {
    /// Enum por rawValue: ausente ou desconhecido vira nil; desconhecido vai ao log.
    func decodeLenient<Value: RawRepresentable>(
        _ type: Value.Type, forKey key: Key
    ) -> Value? where Value.RawValue == String {
        guard let raw = try? decodeIfPresent(String.self, forKey: key) else { return nil }
        guard let value = Value(rawValue: raw) else {
            AppLog.cache.notice(
                """
                preferencia \(key.stringValue, privacy: .public) com valor desconhecido \
                (\(raw, privacy: .public)); usando o padrao
                """)
            return nil
        }
        return value
    }

    /// Lista de ferramentas por rawValue, descartando as que nao existem mais.
    func decodeLenientTools(forKey key: Key) throws -> [ToolID]? {
        try decodeIfPresent([String].self, forKey: key)?.compactMap { ToolID(rawValue: $0) }
    }
}

/// Elemento de lista que nao derruba a lista: se nao decodifica, vira nil e
/// sai (o container avanca mesmo assim, porque este init nunca lanca).
struct LenientElement<Element: Decodable>: Decodable {
    let value: Element?

    init(from decoder: Decoder) {
        do {
            value = try Element(from: decoder)
        } catch {
            AppLog.cache.notice("item de preferencia ignorado: \(String(describing: error), privacy: .public)")
            value = nil
        }
    }
}
