import Foundation
import libzstd

/// JSONL comprimido com Zstandard (DSH `.jsonl.zstd`, Codex `.jsonl.zst`),
/// descomprimido em streaming e dividido pelo mesmo leitor do JSONL puro.
enum ZstdJSONL {
    static func forEachLine(
        in arquivo: URL, maxBytes: Int = 16 * 1024 * 1024, timeout: Duration = .seconds(30),
        skipping skipRecord: ((Data) -> Bool)? = nil, _ corpo: (String) throws -> Void
    ) throws {
        guard maxBytes > 0 else { throw FileWalker.JSONLError.invalidLimit }
        guard let decoder = ZSTD_createDStream() else { throw LoaderError.message("Zstandard: decoder indisponivel.") }
        defer { ZSTD_freeDStream(decoder) }
        let configuracao = ZSTD_DCtx_setParameter(decoder, ZSTD_d_windowLogMax, 26)
        guard ZSTD_isError(configuracao) == 0 else { throw LoaderError.message("Zstandard: janela invalida.") }
        let arquivoAberto = try FileHandle(forReadingFrom: arquivo)
        defer { fechar(arquivoAberto, arquivo) }
        let prazo = SuspendingClock.now.advanced(by: timeout * SQLite.timeoutScale)
        var linhas = FileWalker.JSONLReader(file: arquivo, maxBytes: maxBytes, skipRecord: skipRecord)
        var estado = 1
        var leu = false
        var saida = [UInt8](repeating: 0, count: Int(ZSTD_DStreamOutSize()))
        // A leitura do bloco entra no pool: fora dele, cada bloco lido ficava ate o fim do arquivo.
        while try autoreleasepool(invoking: {
            guard let dados = try arquivoAberto.read(upToCount: Int(ZSTD_DStreamInSize())), !dados.isEmpty else {
                return false
            }
            leu = true
            try dados.withUnsafeBytes { entrada in
                var buffer = ZSTD_inBuffer(src: entrada.baseAddress, size: entrada.count, pos: 0)
                var escoar = false
                repeat {
                    try Task.checkCancellation()
                    guard SuspendingClock.now < prazo else {
                        throw SQLiteError.timeout(arquivo.lastPathComponent)
                    }
                    let tamanho = try saida.withUnsafeMutableBytes { destino in
                        var output = ZSTD_outBuffer(dst: destino.baseAddress, size: destino.count, pos: 0)
                        let resultado = ZSTD_decompressStream(decoder, &output, &buffer)
                        guard ZSTD_isError(resultado) == 0 else {
                            let erro = String(cString: ZSTD_getErrorName(resultado))
                            throw LoaderError.message(
                                "Zstandard invalido em \(arquivo.lastPathComponent): \(erro).")
                        }
                        estado = resultado
                        return output.pos
                    }
                    try saida.withUnsafeBytes {
                        try linhas.feed(UnsafeRawBufferPointer(rebasing: $0[..<tamanho]), corpo)
                    }
                    escoar = tamanho == saida.count
                } while buffer.pos < buffer.size || escoar
            }
            return true
        }) {}
        guard leu, estado == 0 else {
            throw LoaderError.message("Zstandard vazio ou truncado: \(arquivo.lastPathComponent).")
        }
        try linhas.finish(corpo)
    }

    private static func fechar(_ handle: FileHandle, _ arquivo: URL) {
        do {
            try handle.close()
        } catch {
            AppLog.loader.error(
                "Falha ao fechar \(arquivo.lastPathComponent, privacy: .public): \(error, privacy: .public)")
        }
    }
}
