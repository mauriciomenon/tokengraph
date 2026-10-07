import Foundation
import Testing
@testable import TokenGraphCore

/// Tempo limite ao ler uma fonte tem fallback: segunda tentativa com prazo maior.
struct TimeoutRetryTests {
    @Test func tempoLimiteTentaDeNovoComPrazoMaior() throws {
        var escalas: [Int] = []
        let valor = try UsageLoaders.withTimeoutRetry("fonte") { () throws -> String in
            escalas.append(SQLite.timeoutScale)
            if SQLite.timeoutScale == 1 { throw SQLiteError.timeout("fonte.db") }
            return "lido"
        }
        #expect(valor == "lido")
        #expect(escalas == [1, UsageLoaders.timeoutRetryScale])
    }

    @Test func outrosErrosNaoRepetem() {
        var chamadas = 0
        #expect(throws: LoaderError.self) {
            try UsageLoaders.withTimeoutRetry("fonte") { () throws -> Int in
                chamadas += 1
                throw LoaderError.message("schema nao suportado")
            }
        }
        #expect(chamadas == 1)
    }

    @Test func segundoTempoLimiteFalha() {
        var chamadas = 0
        #expect(throws: SnapshotFallbackError.self) {
            try UsageLoaders.withTimeoutRetry("fonte") { () throws -> Int in
                chamadas += 1
                throw SnapshotFallbackError(primary: SQLiteError.busy("a"), fallback: SQLiteError.timeout("a"))
            }
        }
        #expect(chamadas == 2)
    }

    @Test func prazoPadraoEscalaNaSegundaTentativa() throws {
        let arquivo = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        #expect(SQLite.readTimeout(for: arquivo) == .seconds(30))
        SQLite.$timeoutScale.withValue(4) {
            #expect(SQLite.readTimeout(for: arquivo) == .seconds(120))
        }
    }
}
