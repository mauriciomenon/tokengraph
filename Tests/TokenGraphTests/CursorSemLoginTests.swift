import Foundation
import os
import SQLite3
import Testing
@testable import TokenGraphCore

/// Cursor sem banco ou sem login: nenhuma conexao e nenhum erro; a recarga preserva os eventos ja
/// lidos. Recarga forcada local (Procurar ferramentas, origem na janela Ferramentas) nao vai a rede.
struct CursorSemLoginTests {
    @Test func semBancoOuSemLoginFicaInativoSemConsultar() throws {
        let pasta = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: pasta, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: pasta) }
        var buscas: [String] = []
        let buscar: (String) throws -> CursorLoader.Export = {
            buscas.append($0); return CursorLoader.Export(events: [], missingTokens: 0)
        }
        func inativo(_ banco: URL) -> Bool {
            do {
                _ = try CursorLoader.load(database: banco, fetch: buscar)
                return false
            } catch LoaderError.inactive {
                return true
            } catch {
                return false
            }
        }
        #expect(inativo(pasta.appendingPathComponent("nao-existe.vscdb")))
        let banco = pasta.appendingPathComponent("state.vscdb")
        try Self.criar(banco, token: nil)
        #expect(inativo(banco))
        #expect(buscas.isEmpty)
        try Self.criar(banco, token: "abc")
        _ = try CursorLoader.load(database: banco, fetch: buscar)
        #expect(buscas == ["abc"])
    }

    @Test func leituraInativaViraResultadoInativoSemAviso() {
        let inativo = UsageLoaders.result(.cursor) { throw LoaderError.inactive }
        #expect(inativo.inactive)
        #expect(inativo.status.warning == nil)
        let falha = UsageLoaders.result(.cursor) { throw LoaderError.message("HTTP 500") }
        #expect(!falha.inactive)
        #expect(falha.status.warning == "HTTP 500")
    }

    @Test func inativoPreservaEventosSemErroESemMarcarLeitura() {
        let testes = RefreshTests()
        let antigo = testes.snapshot()
        var io = testes.refreshIO()
        io.load = { tool, _, _, _, _ in
            tool == .cursor
                ? UsageLoadResult(
                    events: [], status: ToolStatus(tool: tool, available: false, eventCount: 0), inactive: true)
                : UsageLoadResult(events: [], status: ToolStatus(tool: tool, available: false, eventCount: 0))
        }
        let resultado = UsageRefresh.run(
            previous: antigo, stamps: [:], force: false, refreshRemote: true,
            now: testes.now.addingTimeInterval(60), io: io)
        #expect(resultado.snapshot.events.filter { $0.tool == .cursor } == antigo.events.filter { $0.tool == .cursor })
        let status = resultado.snapshot.statuses?.first { $0.tool == .cursor }
        let statusAntigo = antigo.statuses?.first { $0.tool == .cursor }
        #expect(status?.warning == nil)
        #expect(status?.available == statusAntigo?.available)
        #expect(status?.eventCount == statusAntigo?.eventCount)
        #expect(!resultado.snapshot.failedTools.contains(ToolID.cursor.rawValue))
    }

    @Test func recargaForcadaLocalNaoLeCursorJaLido() {
        let testes = RefreshTests()
        let chamadas = OSAllocatedUnfairLock(initialState: [ToolID]())
        var io = testes.refreshIO()
        io.load = { tool, _, _, _, _ in
            chamadas.withLock { $0.append(tool) }
            return UsageLoadResult(events: [], status: ToolStatus(tool: tool, available: false, eventCount: 0))
        }
        _ = UsageRefresh.run(
            previous: testes.snapshot(), stamps: [:], force: true, refreshRemote: false, now: testes.now, io: io)
        #expect(!chamadas.withLock { $0 }.contains(.cursor))

        // O pedido de dados remotos vai a rede.
        chamadas.withLock { $0 = [] }
        _ = UsageRefresh.run(
            previous: testes.snapshot(), stamps: [:], force: false, refreshRemote: true, now: testes.now, io: io)
        #expect(chamadas.withLock { $0 }.contains(.cursor))

        // Primeira leitura do app (sem cache): le o Cursor.
        chamadas.withLock { $0 = [] }
        _ = UsageRefresh.run(previous: nil, stamps: [:], force: false, refreshRemote: false, now: testes.now, io: io)
        #expect(chamadas.withLock { $0 }.contains(.cursor))
    }

    private static func criar(_ url: URL, token: String?) throws {
        try? FileManager.default.removeItem(at: url)
        var banco: OpaquePointer?
        try #require(sqlite3_open(url.path, &banco) == SQLITE_OK)
        defer { sqlite3_close(banco) }
        try #require(sqlite3_exec(banco, "CREATE TABLE ItemTable(key TEXT UNIQUE, value BLOB)", nil, nil, nil) == SQLITE_OK)
        if let token {
            let sql = "INSERT INTO ItemTable VALUES('cursorAuth/accessToken', '\(token)')"
            try #require(sqlite3_exec(banco, sql, nil, nil, nil) == SQLITE_OK)
        }
    }
}
