import Foundation
import SQLite3

/// Impressao digital do conteudo bruto de uma linha, calculada dentro do SQLite (`tg_fp(coluna, ...)`).
/// Le os bytes direto da pagina, sem interpretar JSON nem copiar para o Swift: uma varredura de 1,9 GB leva
/// cerca de 1 s com o arquivo no cache do sistema (os 18 s da leitura completa sao o `json_extract`).
/// Nao e criptografica: serve para saber SE a linha mudou. Duas entradas que diferem em uma so palavra de
/// 8 bytes sempre geram valores diferentes (cada passo e uma bijecao).
extension SQLite {
    static let fingerprintFunction = "tg_fp"

    /// Registra `tg_fp` na conexao (aceita qualquer numero de colunas).
    static func registerFingerprint(_ database: OpaquePointer) {
        sqlite3_create_function_v2(
            database, fingerprintFunction, -1, SQLITE_UTF8 | SQLITE_DETERMINISTIC, nil,
            fingerprintCallback, nil, nil, nil)
    }
}

private let fingerprintMultiplier: UInt64 = 0x9E37_79B9_7F4A_7C15

@inline(__always)
private func fingerprintMix(_ hash: inout UInt64, _ word: UInt64) {
    hash = (((hash << 5) | (hash >> 59)) ^ word) &* fingerprintMultiplier
}

@inline(__always)
private func fingerprintMixBytes(_ hash: inout UInt64, _ bytes: UnsafeRawPointer, _ length: Int) {
    var offset = 0
    while offset + 8 <= length {
        fingerprintMix(&hash, bytes.loadUnaligned(fromByteOffset: offset, as: UInt64.self))
        offset += 8
    }
    var tail: UInt64 = 0
    var shift: UInt64 = 0
    while offset < length {
        tail |= UInt64(bytes.load(fromByteOffset: offset, as: UInt8.self)) << shift
        shift += 8
        offset += 1
    }
    if shift > 0 { fingerprintMix(&hash, tail) }
}

@inline(__always)
private func fingerprintFinish(_ value: UInt64) -> UInt64 {
    var hash = value
    hash ^= hash >> 33
    hash &*= 0xFF51_AFD7_ED55_8CCD
    hash ^= hash >> 33
    return hash
}

private func fingerprintCallback(
    _ context: OpaquePointer?, _ count: Int32, _ values: UnsafeMutablePointer<OpaquePointer?>?
) {
    var hash: UInt64 = 0
    for index in 0..<Int(count) {
        guard let value = values?[index] else { continue }
        let type = sqlite3_value_type(value)
        switch type {
        case SQLITE_INTEGER:
            fingerprintMix(&hash, 1)
            fingerprintMix(&hash, UInt64(bitPattern: sqlite3_value_int64(value)))
        case SQLITE_TEXT, SQLITE_BLOB:
            fingerprintMix(&hash, type == SQLITE_TEXT ? 3 : 4)
            // Ponteiro primeiro, tamanho depois: a ordem que o SQLite garante sem conversao.
            let bytes = sqlite3_value_blob(value)
            let length = Int(sqlite3_value_bytes(value))
            fingerprintMix(&hash, UInt64(length))
            if length > 0, let bytes { fingerprintMixBytes(&hash, bytes, length) }
        case SQLITE_FLOAT:
            fingerprintMix(&hash, 2)
            fingerprintMix(&hash, sqlite3_value_double(value).bitPattern)
        default:
            fingerprintMix(&hash, 5)
        }
    }
    sqlite3_result_int64(context, Int64(bitPattern: fingerprintFinish(hash)))
}
