import Foundation

/// Aviso no topo dos arquivos que o usuario pode abrir e editar (`settings.json`, `procura.json`). JSON
/// nao tem comentario: o aviso vai como primeiro campo, `_aviso`, e a leitura o ignora.
enum ManualEditNotice {
    static let key = "_aviso"
    static let text =
        "Arquivo gravado pelo TokenGraph. Editar à mão pode impedir o app de abrir ou fazê-lo fechar sozinho, "
        + "por exemplo com um número enorme, negativo ou fora do esperado. Para voltar ao padrão, feche o "
        + "TokenGraph e apague este arquivo."

    /// O objeto JSON com `_aviso` como primeiro campo; outro conteudo volta igual.
    static func prepend(to data: Data) -> Data {
        guard data.first == UInt8(ascii: "{"), data.last == UInt8(ascii: "}"),
            let header = try? JSONEncoder().encode([key: text])
        else { return data }
        var result = Data(header.dropLast())  // sem o "}" final
        if data.count > 2 { result.append(UInt8(ascii: ",")) }
        result.append(contentsOf: data.dropFirst())
        return result
    }
}
