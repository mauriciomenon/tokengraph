import Foundation
import os
import Testing
@testable import TokenGraphCore

/// Registro circular de erros: so erros, em linguagem de gente, sem repetir
/// o mesmo erro a cada recarga.
struct ErrorLogTests {
    private func entrada(_ origem: String, _ detalhe: String) -> ErrorLogEntry {
        ErrorLogEntry(date: Date(timeIntervalSince1970: 0), source: origem, message: "m", detail: detalhe)
    }

    @Test func textoExportadoTrazTudoDoMaisRecenteAoMaisAntigo() throws {
        let utc = try #require(TimeZone(identifier: "UTC"))
        var log = ErrorLog()
        #expect(log.exportText(timeZone: utc) == "Nenhum erro registrado.\n")
        log.record([entrada("Devin", "Tempo limite")], previouslyActive: [])
        log.record([entrada("Codex", "Arquivo ilegivel\nlinha 2")], previouslyActive: [])
        let text = log.exportText(timeZone: utc)
        #expect(text == """
            [01/01/1970 00:00:00] Codex
            m
            Arquivo ilegivel
            linha 2

            [01/01/1970 00:00:00] Devin
            m
            Tempo limite

            """)
    }

    @Test func erroAtivoNaoRepeteEVoltaAoReaparecer() {
        var log = ErrorLog()
        let devin = entrada("Devin", "Tempo limite")
        log.record([devin], previouslyActive: [])
        log.record([devin], previouslyActive: [devin])
        #expect(log.entries.count == 1)
        log.record([], previouslyActive: [devin])
        log.record([devin], previouslyActive: [])
        #expect(log.entries.count == 2)
    }

    @Test func alertaDaAuditoriaTemOrigemPropriaEEntraUmaVezSoEntreAberturas() {
        let alerta = ErrorLog.auditEntries(["O total de codex caiu"], date: Date(timeIntervalSince1970: 0))
        #expect(alerta.first?.source == ErrorLog.auditSource)
        #expect(alerta.first?.message.contains("Falha ao ler") == false)
        var log = ErrorLog()
        log.record(alerta, previouslyActive: [])
        // Novo lancamento do app: nada ativo antes, mas o alerta ja esta no registro.
        log.record(alerta, previouslyActive: [])
        #expect(log.entries.count == 1)
        // Falha de leitura de verdade continua voltando a cada nova ocorrencia.
        let leitura = entrada("Devin", "Tempo limite")
        log.record([leitura], previouslyActive: [])
        log.record([], previouslyActive: [leitura])
        log.record([leitura], previouslyActive: [])
        #expect(log.entries.count == 3)
    }

    @Test func capacidadeDescartaOsMaisAntigos() {
        var log = ErrorLog()
        for indice in 0..<(ErrorLog.capacity + 5) {
            log.record([entrada("x", "\(indice)")], previouslyActive: [])
        }
        #expect(log.entries.count == ErrorLog.capacity)
        #expect(log.entries.first?.detail == "5")
        #expect(log.entries.last?.detail == "\(ErrorLog.capacity + 4)")
    }

    @Test func mensagemEmLinguagemDeGente() {
        let tempo = ErrorLog.message(
            tool: "Devin", warning: "Dados anteriores preservados: Tempo limite excedido ao ler sessions.db")
        #expect(tempo.hasPrefix("Não deu para ler os dados do Devin a tempo"))
        #expect(!tempo.contains("sessions.db"))
        let gravando = ErrorLog.message(tool: "Codex", warning: "Sessao Codex mudou durante a leitura: a.jsonl")
        #expect(gravando.hasPrefix("O Codex estava gravando"))
        #expect(ErrorLog.message(tool: "Bito", warning: "schema") ==
            "Não foi possível ler os dados do Bito. Os números anteriores continuam no gráfico.")
    }

    @Test @MainActor func recargaComFalhaAcendeERecuperacaoApaga() async {
        let falhar = OSAllocatedUnfairLock(initialState: true)
        var leitura = RefreshTests().refreshIO()
        leitura.load = { tool, _, _, _, _ in
            let warning = tool == .devin && falhar.withLock { $0 } ? "Tempo limite excedido ao ler sessions.db" : nil
            return UsageLoadResult(events: [], status: ToolStatus(tool: tool, available: false, eventCount: 0,
                                                                 warning: warning))
        }
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        store.refreshIO = leitura
        await store.refreshFromDisk(force: true)
        #expect(store.activeErrors.map(\.source) == ["Devin"])
        #expect(store.activeErrors.first?.message.contains("Devin") == true)
        await store.refreshFromDisk(force: true)
        #expect(store.errorLog.entries.count == 1)
        falhar.withLock { $0 = false }
        await store.refreshFromDisk(force: true)
        #expect(store.activeErrors.isEmpty)
        #expect(store.errorLog.entries.count == 1)
    }
}

/// Falha de ferramenta com o historico tambem falhando: o motivo vem da mesma
/// recarga, nunca "Falha sem detalhe".
struct ErrorLogMotivoTests {
    @Test @MainActor func motivoSobreviveFalhaDoHistorico() async {
        var leitura = RefreshTests().refreshIO()
        leitura.load = { tool, _, _, _, _ in
            UsageLoadResult(events: [], status: ToolStatus(
                tool: tool, available: false, eventCount: 0,
                warning: tool == .claude ? "Tempo limite excedido ao ler projects" : nil))
        }
        leitura.history = { _ in throw UsageArchive.Failure.timeout("Tempo limite ao ler historico") }
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        store.refreshIO = leitura
        await store.refreshFromDisk(force: true)
        let claude = store.activeErrors.first { $0.source == ToolID.claude.title }
        #expect(claude?.detail.contains("Tempo limite excedido ao ler projects") == true)
        #expect(!store.activeErrors.contains { $0.detail == "Falha sem detalhe" })
    }
}
