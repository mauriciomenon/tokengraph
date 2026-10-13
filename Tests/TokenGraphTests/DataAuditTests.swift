import Foundation
import SQLite3
import Testing
@testable import TokenGraphCore

/// Trilha de auditoria e copia semanal do backup: o banco e a unica copia do historico, entao
/// queda ou salto de total por ferramenta e copia contaminada nao podem passar despercebidos.
struct DataAuditTests {
    private let fixture = ArchiveMigrationTests()

    private func total(_ events: Int, _ tokens: Int) -> UsageArchive.AuditTotal { .init(events: events, tokens: tokens) }

    @Test func variacaoNormalNaoEAnotada() {
        #expect(UsageArchive.auditAnomaly(tool: "codex", previous: total(100, 1_000_000), current: total(120, 1_200_000)) == nil)
        #expect(UsageArchive.auditAnomaly(tool: "codex", previous: total(100, 1_000_000), current: total(100, 1_000_000)) == nil)
    }

    @Test func qualquerQuedaDeTokensSemPerderEventoTambemEAnotada() {
        #expect(UsageArchive.auditAnomaly(tool: "codex", previous: total(100, 1_000_000), current: total(100, 999_999)) != nil)
    }

    @Test func saltoComEventosNovosNaMesmaProporcaoNaoEAlerta() {
        // Agy de 12/10: 90 -> 249 eventos e 4,9 M -> 16,5 M tokens e uso novo de verdade, nao inflacao.
        #expect(UsageArchive.auditAnomaly(
            tool: "agy", previous: total(90, 4_896_120), current: total(249, 16_490_795)) == nil)
        // Inflacao do Codex (copia do pai): eventos +5%, tokens +83%: a media por evento dispara.
        let inflado = UsageArchive.auditAnomaly(
            tool: "codex", previous: total(184_392, 25_082_304_769), current: total(194_017, 46_025_822_119))
        #expect(inflado?.contains("subiu") == true)
        #expect(inflado?.contains("media por evento") == true)
    }

    @Test func quedaESaltoSaoAnotados() {
        let drop = UsageArchive.auditAnomaly(tool: "codex", previous: total(100, 1_000_000), current: total(99, 1_000_000))
        #expect(drop?.contains("caiu") == true)
        let tokens = UsageArchive.auditAnomaly(tool: "codex", previous: total(100, 10_000_000), current: total(100, 9_000_000))
        #expect(tokens?.contains("caiu") == true)
        let jump = UsageArchive.auditAnomaly(tool: "codex", previous: total(100, 10_000_000), current: total(300, 40_000_000))
        #expect(jump?.contains("subiu") == true)
        // Ferramenta pequena ou nova nao dispara salto.
        #expect(UsageArchive.auditAnomaly(tool: "grok", previous: total(1, 1_000), current: total(10, 100_000)) == nil)
    }

    @Test func alertaConferidoNaoAcendeMasUmNovoAcende() throws {
        try fixture.fixture { _, archive, _ in
            var events = [TokenEvent(
                date: Date(timeIntervalSince1970: 1_700_000_001), tool: .codex, model: "m",
                input: 10_000_000, output: 0, total: 10_000_000, sourceEventID: "k1")]
            try UsageArchive.save(fixture.snapshot(events, saved: 10), at: archive)
            events.append(TokenEvent(
                date: Date(timeIntervalSince1970: 1_700_000_002), tool: .codex, model: "m",
                input: 30_000_000, output: 0, total: 30_000_000, sourceEventID: "k2"))
            try UsageArchive.save(fixture.snapshot(events, saved: 20), at: archive)
            #expect(try UsageArchive.auditAlerts(at: archive).count == 1)
            try UsageArchive.acknowledgeAuditAlerts(at: archive)
            #expect(try UsageArchive.auditAlerts(at: archive).isEmpty)
            // Conferir nao apaga o historico.
            let historico = try UsageArchive.withDatabase(archive, writing: false) { database, _ in
                var statement: OpaquePointer?
                sqlite3_prepare_v2(database, "SELECT count(*) FROM usage_audit_alerts", -1, &statement, nil)
                defer { sqlite3_finalize(statement) }
                sqlite3_step(statement)
                return Int(sqlite3_column_int64(statement, 0))
            }
            #expect(historico == 1)
            events.append(TokenEvent(
                date: Date(timeIntervalSince1970: 1_700_000_003), tool: .codex, model: "m",
                input: 200_000_000, output: 0, total: 200_000_000, sourceEventID: "k3"))
            try UsageArchive.save(fixture.snapshot(events, saved: 30), at: archive)
            let novo = try UsageArchive.auditAlerts(at: archive)
            #expect(novo.count == 1)
            #expect(novo.first?.contains("subiu") == true)
        }
    }

    @Test func saltoSaiDeAbertoNaGravacaoSeguinteEComHoraNoTexto() throws {
        try fixture.fixture { _, archive, _ in
            var events = [TokenEvent(
                date: Date(timeIntervalSince1970: 1_700_000_001), tool: .codex, model: "m",
                input: 10_000_000, output: 0, total: 10_000_000, sourceEventID: "j1")]
            try UsageArchive.save(fixture.snapshot(events, saved: 10), at: archive)
            events.append(TokenEvent(
                date: Date(timeIntervalSince1970: 1_700_000_002), tool: .codex, model: "m",
                input: 30_000_000, output: 0, total: 30_000_000, sourceEventID: "j2"))
            try UsageArchive.save(fixture.snapshot(events, saved: 20), at: archive)
            let aberto = try UsageArchive.auditAlerts(at: archive)
            #expect(aberto.count == 1)
            #expect(aberto.first?.contains("subiu") == true)
            #expect(aberto.first?.contains("(alerta de ") == true)
            events.append(TokenEvent(
                date: Date(timeIntervalSince1970: 1_700_000_003), tool: .codex, model: "m",
                input: 1_000, output: 0, total: 1_000, sourceEventID: "j3"))
            try UsageArchive.save(fixture.snapshot(events, saved: 30), at: archive)
            #expect(try UsageArchive.auditAlerts(at: archive).isEmpty)
        }
    }

    @Test func quedaSoSaiDeAbertoQuandoOTotalVoltaAoQueEra() throws {
        try fixture.fixture { _, archive, _ in
            func evento(_ numero: Int, tokens: Int) -> TokenEvent {
                TokenEvent(
                    date: Date(timeIntervalSince1970: 1_700_000_000 + Double(numero)), tool: .codex, model: "m",
                    input: tokens, output: 0, total: tokens, sourceEventID: "e\(numero)")
            }
            var events = (1...10).map { evento($0, tokens: 10_000_000) }  // 100 M
            try UsageArchive.save(fixture.snapshot(events, saved: 10), at: archive)
            try fixture.sql(archive, "UPDATE usage_events SET superseded_by='teste' WHERE source_event_id='e10'")
            try UsageArchive.save(fixture.snapshot(events, saved: 20), at: archive)  // queda para 90 M
            func emAberto() throws -> [String] { try UsageArchive.auditAlerts(at: archive) }
            #expect(try emAberto().count == 1)
            // Crescimento parcial (91 M, antes eram 100 M) NAO resolve a queda: a perda continua.
            events.append(evento(11, tokens: 1_000_000))
            try UsageArchive.save(fixture.snapshot(events, saved: 30), at: archive)
            #expect(try emAberto().count == 1)
            // O total volta ao que era antes da queda (100 M): so ai a queda deixa de estar em aberto.
            events.append(evento(12, tokens: 9_000_000))
            try UsageArchive.save(fixture.snapshot(events, saved: 40), at: archive)
            #expect(try emAberto().isEmpty)
            // E continua gravada como historico.
            let guardados = try UsageArchive.withDatabase(archive, writing: false) { database, _ in
                var statement: OpaquePointer?
                sqlite3_prepare_v2(database, "SELECT count(*) FROM usage_audit_alerts", -1, &statement, nil)
                defer { sqlite3_finalize(statement) }
                sqlite3_step(statement)
                return Int(sqlite3_column_int64(statement, 0))
            }
            #expect(guardados == 1)
        }
    }

    @Test func gravacaoRegistraTotaisEAlertaQuandoLinhaSomeDaContagem() throws {
        try fixture.fixture { _, archive, _ in
            let events = (1...3).map {
                TokenEvent(date: Date(timeIntervalSince1970: 1_700_000_000 + Double($0)), tool: .codex, model: "m",
                           input: $0 * 1_000_000, output: 0, total: $0 * 1_000_000, sourceEventID: "e\($0)")
            }
            try UsageArchive.save(fixture.snapshot(events, saved: 10), at: archive)
            try fixture.sql(archive, "UPDATE usage_events SET superseded_by='teste' WHERE source_event_id='e3'")
            try UsageArchive.save(fixture.snapshot(events, saved: 20), at: archive)
            let alerts = try UsageArchive.withDatabase(archive, writing: false) { database, _ in
                try UsageArchive.recentAuditAlerts(database)
            }
            #expect(alerts.count == 1)
            #expect(alerts.first?.contains("codex") == true)
            // Alerta de auditoria nao e falha da importacao legada: tem canal proprio.
            #expect(try UsageArchive.legacyWarnings(at: archive).isEmpty)
            #expect(try UsageArchive.auditAlerts(at: archive) == alerts)
        }
    }

    @Test func copiaSemanalCriaUmaVezPorSemanaSemSobrescreverECopiaSoBancoLegivel() throws {
        try fixture.fixture { root, archive, _ in
            let one = TokenEvent(date: Date(timeIntervalSince1970: 1_700_000_000), tool: .codex, model: "m",
                                 input: 1, output: 0, total: 1, sourceEventID: "a")
            let two = TokenEvent(date: Date(timeIntervalSince1970: 1_700_000_001), tool: .claude, model: "m",
                                 input: 1, output: 0, total: 1, sourceEventID: "b")
            let backup = root.appendingPathComponent("usage-backup.sqlite3")
            let first = root.appendingPathComponent("primeiro.sqlite3")
            let second = root.appendingPathComponent("segundo.sqlite3")
            try UsageArchive.save(fixture.snapshot([one], saved: 10), at: archive)
            try UsageArchive.backup(from: archive, to: first)
            try UsageArchive.save(fixture.snapshot([one, two], saved: 20), at: archive)
            try UsageArchive.backup(from: archive, to: second)
            try FileManager.default.copyItem(at: first, to: backup)
            let day = Date(timeIntervalSince1970: 1_791_000_000)
            UsageArchive.keepWeeklyCopy(of: backup, now: day)
            try FileManager.default.removeItem(at: backup)
            try FileManager.default.copyItem(at: second, to: backup)
            UsageArchive.keepWeeklyCopy(of: backup, now: day.addingTimeInterval(86_400))  // mesma semana
            func weekly() throws -> [String] {
                try FileManager.default.contentsOfDirectory(atPath: root.path).filter { $0.contains("-semana-") }
            }
            let copies = try weekly()
            #expect(copies.count == 1)
            // A copia da semana e a do primeiro dia (so codex), nao a atual.
            let copy = root.appendingPathComponent(try #require(copies.first))
            #expect(try UsageArchive.rowsByTool(at: restored(copy, in: root)) == ["codex": 1])
            // Comprimida de verdade: bem menor que o banco (so metade e margem larga para um banco minusculo).
            let sizes = try [copy, first].map { try FileManager.default.attributesOfItem(atPath: $0.path)[.size] as? Int ?? 0 }
            #expect(sizes[0] > 0 && sizes[0] < sizes[1])
            UsageArchive.keepWeeklyCopy(of: backup, now: day.addingTimeInterval(8 * 86_400))  // semana seguinte
            #expect(try weekly().count == 2)
            // Arquivo que nao e banco legivel nao ocupa o lugar da semana e nao deixa sobra parcial.
            let broken = root.appendingPathComponent("quebrado.sqlite3")
            try Data("nao e um banco".utf8).write(to: broken)
            UsageArchive.keepWeeklyCopy(of: broken, now: day)
            #expect(try FileManager.default.contentsOfDirectory(atPath: root.path).filter { $0.hasPrefix("quebrado-semana") }.isEmpty)
        }
    }

    @Test func gravacaoSemMudancaNaoRepeteALinhaDeAuditoriaEOAlertaExpiraEm24Horas() throws {
        try fixture.fixture { _, archive, _ in
            let events = (1...2).map {
                TokenEvent(date: Date(timeIntervalSince1970: 1_700_000_000 + Double($0)), tool: .codex, model: "m",
                           input: $0 * 2_000_000, output: 0, total: $0 * 2_000_000, sourceEventID: "e\($0)")
            }
            try UsageArchive.save(fixture.snapshot(events, saved: 10), at: archive)
            try UsageArchive.save(fixture.snapshot(events, saved: 20), at: archive)
            try fixture.sql(archive, "UPDATE usage_events SET superseded_by='teste' WHERE source_event_id='e2'")
            try UsageArchive.save(fixture.snapshot(events, saved: 30), at: archive)
            let (rows, recent, expired) = try UsageArchive.withDatabase(archive, writing: false) { database, _ in
                var statement: OpaquePointer?
                sqlite3_prepare_v2(database, "SELECT count(*) FROM usage_audit", -1, &statement, nil)
                defer { sqlite3_finalize(statement) }
                sqlite3_step(statement)
                let count = Int(sqlite3_column_int64(statement, 0))
                return (
                    count, try UsageArchive.recentAuditAlerts(database),
                    try UsageArchive.recentAuditAlerts(database, now: Date().addingTimeInterval(2 * 86_400)))
            }
            // Duas gravacoes com o mesmo total (so a primeira registra) e uma com queda (registra e alerta).
            #expect(rows == 2)
            #expect(recent.count == 1)
            #expect(expired.isEmpty)
        }
    }
}

private func restored(_ copy: URL, in root: URL) throws -> URL {
    let target = root.appendingPathComponent("restaurado-\(UUID().uuidString).sqlite3")
    try UsageArchive.restoreCompressedCopy(from: copy, to: target)
    return target
}
