import Foundation
import os
import Testing
@testable import TokenGraphCore

/// Historico das telas atualizado so com o que mudou: depois de qualquer
/// alteracao no banco, tem de sair identico (conteudo e ordem) a uma leitura
/// completa nova.
struct DisplayHistoryTests {
    private let fixture = ArchiveMigrationTests()

    private func event(_ tool: ToolID, _ id: String?, total: Int, minute: Double, effective: String? = nil) -> TokenEvent {
        var metadata: UsageMetadata?
        if let effective {
            var value = UsageMetadata()
            value.effectiveModel = effective
            value.sessionID = "sessao"
            value.rawUsageJSON = #"{"x":1}"#
            metadata = value
        }
        return TokenEvent(
            date: Date(timeIntervalSince1970: 1_700_000_000 + minute * 60), tool: tool, model: "modelo",
            input: total, output: 0, total: total, sourceEventID: id, metadata: metadata)
    }

    private func expectMatchesFullRead(_ history: UsageDisplayHistory, _ archive: URL) throws {
        let incremental = try history.read(at: archive)
        let full = try UsageDisplayHistory().read(at: archive)
        #expect(incremental == full)
    }

    @Test func leituraNovaIgualALeituraAntigaComMetadataDeExibicao() throws {
        try fixture.fixture { _, archive, _ in
            let events = [event(.codex, "a", total: 1, minute: 2, effective: "deepseek-v4.1-flash"),
                          event(.claude, "b", total: 2, minute: 1), event(.codex, nil, total: 3, minute: 0)]
            try UsageArchive.save(fixture.snapshot(events, saved: 10), at: archive)
            let fast = try UsageDisplayHistory().read(at: archive)
            let old = try UsageArchive.events(at: archive).map { stored -> TokenEvent in
                var event = stored
                if let value = stored.metadata, value.effectiveModel != nil || value.timePrecision != nil {
                    var display = UsageMetadata()
                    display.effectiveModel = value.effectiveModel
                    display.timePrecision = value.timePrecision
                    event.metadata = display
                } else {
                    event.metadata = nil
                }
                return event
            }
            #expect(fast == old)
        }
    }

    @Test func incrementalIgualALeituraCompletaDepoisDeCadaMudanca() throws {
        try fixture.fixture { _, archive, _ in
            var events = [event(.codex, "a", total: 1, minute: 0), event(.codex, "b", total: 2, minute: 1),
                          event(.claude, "c", total: 3, minute: 2), event(.codex, nil, total: 4, minute: 3)]
            try UsageArchive.save(fixture.snapshot(events, saved: 10), at: archive)
            let history = UsageDisplayHistory()
            _ = try history.read(at: archive)
            // O banco gravado tem contador: a proxima leitura e incremental, nao completa.
            let first = try UsageArchive.displayChanges(at: archive, since: nil)
            let seq = try #require(first.seq)
            let unchanged = try UsageArchive.displayChanges(at: archive, since: seq)
            #expect(!unchanged.full && unchanged.rows.isEmpty && unchanged.removed.isEmpty)

            // Evento novo no meio da ordem e alteracao de metadata exibida.
            events.append(event(.codex, "a2", total: 5, minute: 0.5))
            events[1] = event(.codex, "b", total: 2, minute: 1, effective: "modelo-servido")
            try UsageArchive.save(fixture.snapshot(events, saved: 20), at: archive)
            try expectMatchesFullRead(history, archive)

            // Linha aposentada some das telas; chave renomeada nao duplica; apagada some.
            try fixture.sql(archive, """
                UPDATE usage_events SET superseded_by='teste' WHERE source_event_id='c';
                UPDATE usage_events SET event_key='codex:id:renomeada' WHERE source_event_id='a';
                DELETE FROM usage_events WHERE source_event_id='a2';
                """)
            try expectMatchesFullRead(history, archive)

            // Sem mudanca: nada a juntar, resultado igual.
            try expectMatchesFullRead(history, archive)
        }
    }

    @Test func bancoTrocadoComMesmoContadorFazLeituraCompleta() throws {
        try fixture.fixture { root, archive, _ in
            let outro = root.appendingPathComponent("outro.sqlite3")
            let original = [event(.devin, "a", total: 1, minute: 0, effective: "m")]
            try UsageArchive.save(fixture.snapshot(original, saved: 10), at: archive)
            for (indice, salvo) in [10.0, 20, 30].enumerated() {
                let eventos = (0...indice).map { event(.devin, "b\($0)", total: 5, minute: Double($0), effective: "m") }
                try UsageArchive.save(fixture.snapshot(eventos, saved: salvo), at: outro)
            }
            let history = UsageDisplayHistory { url, since in
                try UsageArchive.reconciliationChanges(at: url, since: since)
            }
            _ = try history.read(at: archive)
            // Recuperacao: escrita atomica de outro banco por cima (inode novo), contador maior ou igual.
            try Data(contentsOf: outro).write(to: archive, options: .atomic)
            let completa = try UsageArchive.events(at: archive, tools: UsageRefresh.reconciledTools)
            #expect(try history.read(at: archive) == completa)
            #expect(try history.read(at: archive).allSatisfy { $0.sourceEventID?.hasPrefix("b") == true })
        }
    }

    @Test func bancoDeVersaoAnteriorSemColunaDeOrigemLeSemErro() throws {
        try fixture.fixture { _, archive, _ in
            try UsageArchive.save(fixture.snapshot([event(.codex, "a", total: 1, minute: 0)], saved: 10), at: archive)
            try fixture.sql(archive, "ALTER TABLE usage_events DROP COLUMN usage_origin")
            let lidos = try UsageDisplayHistory().read(at: archive)
            #expect(lidos.map(\.sourceEventID) == ["a"])
        }
    }

    @Test func bancoTrocadoDuranteALeituraCompletaRefazALeitura() throws {
        try fixture.fixture { root, archive, _ in
            let outro = root.appendingPathComponent("outro.sqlite3")
            let antigo = [event(.devin, "a", total: 1, minute: 0, effective: "m")]
            let novo = [event(.devin, "b", total: 5, minute: 1, effective: "m")]
            try UsageArchive.save(fixture.snapshot(antigo, saved: 10), at: archive)
            try UsageArchive.save(fixture.snapshot(novo, saved: 10), at: outro)
            let trocado = OSAllocatedUnfairLock(initialState: false)
            // A primeira consulta le o banco antigo e, logo depois, a recuperacao troca o arquivo.
            let history = UsageDisplayHistory { url, since in
                let delta = try UsageArchive.reconciliationChanges(at: url, since: since)
                if !trocado.withLock({ let antes = $0; $0 = true; return antes }) {
                    try Data(contentsOf: outro).write(to: url, options: .atomic)
                }
                return delta
            }
            let lidos = try history.read(at: archive)
            #expect(lidos.map(\.sourceEventID) == ["b"])
            #expect(try history.read(at: archive).map(\.sourceEventID) == ["b"])
        }
    }

    @Test func historicoDeReconciliacaoIncrementalIgualALeituraCompleta() throws {
        try fixture.fixture { _, archive, _ in
            var events = [event(.devin, "d1", total: 1, minute: 0, effective: "m"),
                          event(.opencode, "o1", total: 2, minute: 1, effective: "m"),
                          event(.codex, "c1", total: 3, minute: 2, effective: "m")]
            try UsageArchive.save(fixture.snapshot(events, saved: 10), at: archive)
            let history = UsageDisplayHistory { url, since in
                try UsageArchive.reconciliationChanges(at: url, since: since)
            }
            func expectIgual() throws {
                let incremental = try history.read(at: archive)
                let completa = try UsageArchive.events(at: archive, tools: UsageRefresh.reconciledTools)
                #expect(incremental == completa)
                #expect(!incremental.contains { $0.tool == .codex })
            }
            try expectIgual()
            events.append(event(.devin, "d2", total: 4, minute: 0.5, effective: "m"))
            events[1] = event(.opencode, "o1", total: 2, minute: 1, effective: "outro")
            try UsageArchive.save(fixture.snapshot(events, saved: 20), at: archive)
            try expectIgual()
            try fixture.sql(archive, "UPDATE usage_events SET superseded_by='teste' WHERE source_event_id='d1'")
            try expectIgual()
            try expectIgual()
        }
    }
}
