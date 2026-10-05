import Foundation
import libzstd

enum ZstdJSONL {
    static func forEachLine(
        in arquivo: URL, maxBytes: Int = 16 * 1024 * 1024, timeout: Duration = .seconds(30),
        _ corpo: (String) throws -> Void
    ) throws {
        guard maxBytes > 0 else { throw FileWalker.JSONLError.invalidLimit }
        guard let decoder = ZSTD_createDStream() else { throw LoaderError.message("DSH: decoder indisponivel.") }
        defer { ZSTD_freeDStream(decoder) }
        let configuracao = ZSTD_DCtx_setParameter(decoder, ZSTD_d_windowLogMax, 26)
        guard ZSTD_isError(configuracao) == 0 else { throw LoaderError.message("DSH: janela Zstandard invalida.") }
        let arquivoAberto = try FileHandle(forReadingFrom: arquivo)
        defer {
            do {
                try arquivoAberto.close()
            } catch {
                AppLog.loader.error("Falha ao fechar fonte DSH: \(error.localizedDescription, privacy: .public)")
            }
        }
        let prazo = ContinuousClock.now.advanced(by: timeout)
        var linhas = Linhas(arquivo: arquivo, limite: maxBytes)
        var estado = 1
        var leu = false
        var saida = [UInt8](repeating: 0, count: Int(ZSTD_DStreamOutSize()))
        while let dados = try arquivoAberto.read(upToCount: Int(ZSTD_DStreamInSize())), !dados.isEmpty {
            leu = true
            try autoreleasepool {
                try dados.withUnsafeBytes { entrada in
                    var buffer = ZSTD_inBuffer(src: entrada.baseAddress, size: entrada.count, pos: 0)
                    var escoar = false
                    repeat {
                        try Task.checkCancellation()
                        guard ContinuousClock.now < prazo else {
                            throw LoaderError.message("DSH: timeout ao descomprimir \(arquivo.lastPathComponent).")
                        }
                        let tamanho = try saida.withUnsafeMutableBytes { destino in
                            var output = ZSTD_outBuffer(dst: destino.baseAddress, size: destino.count, pos: 0)
                            let resultado = ZSTD_decompressStream(decoder, &output, &buffer)
                            guard ZSTD_isError(resultado) == 0 else {
                                let erro = String(cString: ZSTD_getErrorName(resultado))
                                throw LoaderError.message(
                                    "DSH: Zstandard invalido em \(arquivo.lastPathComponent): \(erro).")
                            }
                            estado = resultado
                            return output.pos
                        }
                        try linhas.consumir(saida, tamanho: tamanho, corpo)
                        escoar = tamanho == saida.count
                    } while buffer.pos < buffer.size || escoar
                }
            }
        }
        guard leu, estado == 0 else {
            throw LoaderError.message("DSH: arquivo Zstandard vazio ou truncado: \(arquivo.lastPathComponent).")
        }
        if !linhas.pendente.isEmpty { try linhas.emitir(corpo) }
    }

    private struct Linhas {
        let arquivo: URL
        let limite: Int
        var pendente = Data()
        var linha = 1

        mutating func consumir(_ bytes: [UInt8], tamanho: Int, _ corpo: (String) throws -> Void) throws {
            var inicio = 0
            for indice in 0...tamanho where indice == tamanho || bytes[indice] == 10 {
                guard pendente.count + indice - inicio <= limite else {
                    throw FileWalker.JSONLError.lineTooLong(arquivo, linha, limite)
                }
                pendente.append(contentsOf: bytes[inicio..<indice])
                if indice < tamanho { try emitir(corpo) }
                inicio = indice + 1
            }
        }

        mutating func emitir(_ corpo: (String) throws -> Void) throws {
            guard let texto = String(data: pendente, encoding: .utf8) else {
                throw FileWalker.JSONLError.invalidUTF8(arquivo, linha)
            }
            try corpo(texto)
            pendente.removeAll(keepingCapacity: true)
            linha += 1
        }
    }
}
