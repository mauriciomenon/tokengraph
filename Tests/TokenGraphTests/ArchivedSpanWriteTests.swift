import Foundation
import SQLite3
import Testing
@testable import TokenGraphCore

/// Gravacao incremental: o banco gravado reaproveitando trechos tem de ser
/// identico, coluna a coluna, ao gravado pelo caminho completo.
struct ArchivedSpanWriteTests {
    private let fixture = ArchiveMigrationTests()

    private func event(_ tool: ToolID, _ id: String?, total: Int, day: Double = 0) -> TokenEvent {
        TokenEvent(
            date: Date(timeIntervalSince1970: 1_700_000_000 + day * 60), tool: tool, model: "modelo",
            input: total, output: 0, total: total, sourceEventID: id)
    }

    private func dump(_ url: URL) throws -> [String] {
        var database: OpaquePointer?
        guard sqlite3_open_v2(url.path, &database, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else {
            throw UsageArchive.Failure.sqlite("abrir")
        }
        defer { sqlite3_close(database) }
        var rows: [String] = []
        for sql in ["SELECT * FROM usage_events ORDER BY event_key", "SELECT generation,legacy_source FROM import_state"] {
            var statement: OpaquePointer?
            sqlite3_prepare_v2(database, sql, -1, &statement, nil)
            defer { sqlite3_finalize(statement) }
            while sqlite3_step(statement) == SQLITE_ROW {
                let columns = (0..<sqlite3_column_count(statement)).map { index -> String in
                    sqlite3_column_text(statement, index).map { String(cString: $0) } ?? "NULL"
                }
                rows.append(columns.joined(separator: "|"))
            }
        }
        return rows
    }

    private func expectSame(_ archive: URL, _ control: URL) throws {
        let incremental = try dump(archive)
        let complete = try dump(control)
        #expect(incremental == complete)
    }

    /// Conta UPDATEs que regravam metadata_json: o caminho completo regrava, o
    /// incremental so mexe em active_order.
    private func countMetadataRewrites(_ url: URL) throws {
        try fixture.sql(url, """
            CREATE TABLE IF NOT EXISTS probe_rewrites(event_key TEXT);
            CREATE TRIGGER IF NOT EXISTS probe_rewrite AFTER UPDATE OF metadata_json ON usage_events
            BEGIN INSERT INTO probe_rewrites VALUES(new.event_key); END;
            DELETE FROM probe_rewrites;
            """)
    }

    private func rewrites(_ url: URL) throws -> Int {
        var database: OpaquePointer?
        sqlite3_open_v2(url.path, &database, SQLITE_OPEN_READONLY, nil)
        defer { sqlite3_close(database) }
        var statement: OpaquePointer?
        sqlite3_prepare_v2(database, "SELECT count(*) FROM probe_rewrites", -1, &statement, nil)
        defer { sqlite3_finalize(statement) }
        guard sqlite3_step(statement) == SQLITE_ROW else { return -1 }
        return Int(sqlite3_column_int64(statement, 0))
    }

    /// Grava `base`, depois `next` duas vezes a partir do mesmo banco: com os
    /// trechos (copia A) e sem trechos (copia B). Devolve os dois bancos.
    private func writeBoth(
        base: [TokenEvent], next: [TokenEvent], spans: [UsageSnapshot.ArchivedSpan],
        body: (URL, URL) throws -> Void
    ) throws {
        try fixture.fixture { root, archive, _ in
            try UsageArchive.save(fixture.snapshot(base, saved: 10), at: archive)
            let control = root.appendingPathComponent("control.sqlite3")
            try FileManager.default.copyItem(at: archive, to: control)
            try countMetadataRewrites(archive)
            try countMetadataRewrites(control)
            var incremental = fixture.snapshot(next, saved: 20)
            incremental.archivedSpans = spans
            try UsageArchive.save(incremental, at: archive)
            try UsageArchive.save(fixture.snapshot(next, saved: 20), at: control)
            try body(archive, control)
        }
    }

    private var base: [TokenEvent] {
        [event(.claude, "a", total: 1), event(.claude, "b", total: 2),
         event(.codex, "c1", total: 3), event(.codex, "c2", total: 4),
         event(.codex, nil, total: 5, day: 1), event(.codex, "c4", total: 6)]
    }

    @Test func trechoDeslocadoGravaIgualAoCaminhoCompleto() throws {
        // O Codex ganha um evento na frente: as linhas dele deslocam uma posicao dentro da ferramenta.
        let next = [base[0], base[1], event(.codex, "c0", total: 7)] + base[2...5]
        try writeBoth(base: base, next: next, spans: [.init(archived: 2..<6, current: 3..<7)]) { archive, control in
            try expectSame(archive, control)
            let loadedA = try UsageArchive.load(at: archive)?.events; let loadedB = try UsageArchive.load(at: control)?.events; #expect(loadedA == loadedB)
            // Incremental: so o evento novo do Codex passa pelo upsert com metadata.
            let fast = try rewrites(archive); let full = try rewrites(control); #expect(fast < full)
        }
    }

    @Test func eventoNovoNoFimDeUmaFerramentaNaoMudaALinhaDasSeguintes() throws {
        // Claude ganha um evento: a chave de ordem do Codex nao depende de quantos eventos o Claude tem,
        // entao nenhuma linha do Codex e reposicionada nem regravada.
        let next = [base[0], base[1], event(.claude, "d", total: 7)] + base[2...5]
        try writeBoth(base: base, next: next, spans: [.init(archived: 2..<6, current: 3..<7)]) { archive, control in
            try expectSame(archive, control)
            let fast = try rewrites(archive); let full = try rewrites(control)
            #expect(fast == 0 && full == 0)
            let before = UsageArchive.orderKeys(for: base)
            let after = UsageArchive.orderKeys(for: next)
            #expect(Array(before[2...5]) == Array(after[3...6]))
        }
    }

    @Test func chavesDeOrdemCrescemEForaDaOrdemDasFerramentasViramPosicao() {
        let ordered = UsageArchive.orderKeys(for: base)
        #expect(ordered == ordered.sorted() && Set(ordered).count == ordered.count)
        // Codex antes do Claude: fora da ordem das ferramentas, a chave e a posicao.
        let swapped = [base[2], base[3], base[0], base[1]]
        #expect(UsageArchive.orderKeys(for: swapped) == [0, 1, 2, 3])
    }

    @Test func milharesDeFaixasDeslocadasGravamIgualAoCaminhoCompleto() throws {
        // Um evento novo a cada dois: 1.500 faixas com deslocamentos diferentes. Um UPDATE com uma
        // clausula por faixa estourava o limite de profundidade de expressao do SQLite.
        let old = (0..<3000).map { event(.codex, "c\($0)", total: $0 + 1) }
        var next: [TokenEvent] = []
        var spans: [UsageSnapshot.ArchivedSpan] = []
        for pair in 0..<1500 {
            next.append(event(.codex, "n\(pair)", total: 9_000 + pair))
            spans.append(.init(archived: (pair * 2)..<(pair * 2 + 2), current: next.count..<(next.count + 2)))
            next.append(old[pair * 2])
            next.append(old[pair * 2 + 1])
        }
        try writeBoth(base: old, next: next, spans: spans) { archive, control in
            try expectSame(archive, control)
            let loaded = try UsageArchive.load(at: archive)?.events
            #expect(loaded?.count == 4500)
            let fast = try rewrites(archive); let full = try rewrites(control); #expect(fast < full)
            #expect(loaded == (try UsageArchive.load(at: control)?.events))
        }
    }

    @Test func trechoQueNaoConfereVoltaAoCaminhoCompleto() throws {
        let next = [base[0], base[1], event(.claude, "d", total: 7)] + base[2...5]
        // Posicoes antigas erradas (aponta para o Claude): a conferencia recusa.
        try writeBoth(base: base, next: next, spans: [.init(archived: 0..<4, current: 3..<7)]) { archive, control in
            try expectSame(archive, control)
            let fast = try rewrites(archive); let full = try rewrites(control); #expect(fast == full)
        }
    }

    private func supersededBy(_ url: URL, sourceID: String) throws -> String? {
        var database: OpaquePointer?
        sqlite3_open_v2(url.path, &database, SQLITE_OPEN_READONLY, nil)
        defer { sqlite3_close(database) }
        var statement: OpaquePointer?
        sqlite3_prepare_v2(database, "SELECT superseded_by FROM usage_events WHERE source_event_id=?", -1, &statement, nil)
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_text(statement, 1, sourceID, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self))
        guard sqlite3_step(statement) == SQLITE_ROW, let text = sqlite3_column_text(statement, 0) else { return nil }
        return String(cString: text)
    }

    /// c2 aposenta c1. Grava o banco base, aplica `tamper` e depois grava `next` com e sem trechos.
    private func writeReplacing(tamper: String?, body: (URL, URL) throws -> Void) throws {
        var linked = base
        var metadata = UsageMetadata()
        metadata.supersededSourceEventIDs = ["c1"]
        linked[3].metadata = metadata
        let next = [linked[0], linked[1], event(.codex, "c0", total: 7)] + linked[2...5]
        try fixture.fixture { root, archive, _ in
            try UsageArchive.save(fixture.snapshot(linked, saved: 10), at: archive)
            if let tamper { try fixture.sql(archive, tamper) }
            let control = root.appendingPathComponent("control.sqlite3")
            try FileManager.default.copyItem(at: archive, to: control)
            try countMetadataRewrites(archive)
            try countMetadataRewrites(control)
            var incremental = fixture.snapshot(next, saved: 20)
            incremental.archivedSpans = [.init(archived: 2..<6, current: 3..<7)]
            try UsageArchive.save(incremental, at: archive)
            try UsageArchive.save(fixture.snapshot(next, saved: 20), at: control)
            try body(archive, control)
        }
    }

    @Test func eventoQueJaAposentouAOutraLinhaEReaproveitadoSemRegravar() throws {
        try writeReplacing(tamper: nil) { archive, control in
            try expectSame(archive, control)
            let retired = try supersededBy(archive, sourceID: "c1")
            #expect(retired != nil)
            // Reaproveitado: nenhuma linha do trecho foi regravada (o caminho completo regrava as que mudam de posicao).
            let fast = try rewrites(archive); let full = try rewrites(control); #expect(fast == 0 && full > 0)
            #expect(retired == (try supersededBy(control, sourceID: "c1")))
        }
    }

    @Test func identidadeSubstituidaQueChegaAgoraVoltaOTrechoAoCaminhoCompleto() throws {
        // c2 declara que substitui c1, mas c1 so aparece agora (evento novo, fora do trecho). Se c2 fosse
        // pulado, ninguem aposentaria c1 e ele contaria em dobro com c2.
        var c2 = event(.codex, "c2", total: 4)
        var metadata = UsageMetadata()
        metadata.supersededSourceEventIDs = ["c1"]
        c2.metadata = metadata
        let old = [base[0], base[1], c2]
        let next = [base[0], base[1], event(.codex, "c1", total: 3), c2]
        try writeBoth(base: old, next: next, spans: [.init(archived: 2..<3, current: 3..<4)]) { archive, control in
            try expectSame(archive, control)
            #expect(try supersededBy(archive, sourceID: "c1") != nil)
        }
    }

    @Test func linhaDoBancoComModeloOuDataDiferentesNaoEReaproveitada() throws {
        for tamper in ["model='outro'", "reference_date=reference_date+60"] {
            try writeReplacing(tamper: "UPDATE usage_events SET \(tamper) WHERE source_event_id='c2'") { archive, control in
                // Se o trecho fosse reaproveitado, a linha adulterada ficaria como esta; o caminho completo a restaura.
                try expectSame(archive, control)
            }
        }
    }

    @Test func aposentadoriaPerdidaVoltaAoCaminhoCompletoERefeita() throws {
        // Alguem reativou c1 no banco: o evento que a aposenta nao pode ser pulado.
        try writeReplacing(tamper: "UPDATE usage_events SET superseded_by=NULL WHERE source_event_id='c1'") { archive, control in
            try expectSame(archive, control)
            #expect(try supersededBy(archive, sourceID: "c1") != nil)
        }
    }

    @Test func identidadeRepetidaForaDoTrechoDevolveOTrechoAoCaminhoCompleto() throws {
        // O evento novo repete a identidade c1, que esta no trecho reaproveitado.
        let next = [base[0], base[1], event(.codex, "c1", total: 3)] + base[2...5]
        try writeBoth(base: base, next: next, spans: [.init(archived: 2..<6, current: 3..<7)]) { archive, control in
            try expectSame(archive, control)
        }
    }

    /// Recarga real: cache lido do banco, Codex reaproveitado pelo carregador e
    /// Claude com um evento novo. O banco final e o mesmo da gravacao completa.
    @Test func recargaComCodexReaproveitadoGravaIgualAoCaminhoCompleto() throws {
        try fixture.fixture { root, archive, _ in
            try UsageArchive.save(fixture.snapshot(base, saved: 10), at: archive)
            let control = root.appendingPathComponent("control.sqlite3")
            try FileManager.default.copyItem(at: archive, to: control)
            try countMetadataRewrites(archive)
            try countMetadataRewrites(control)
            let cache = try #require(try UsageArchive.load(at: archive))
            #expect(cache.matchesArchive)
            let codex = [event(.codex, "c0", total: 7)] + Array(cache.events[2..<6])
            let claude = [base[0], base[1]]
            func run(_ url: URL, spans: Bool) -> RefreshOutcome {
                var io = UsageRefreshIO()
                io.size = { 0 }
                io.save = { try UsageArchive.save($0, at: url) }
                io.load = { tool, _, _, _, _ in
                    switch tool {
                    case .claude:
                        return UsageLoadResult(
                            events: claude, status: ToolStatus(tool: tool, available: true, eventCount: 2))
                    case .codex:
                        return UsageLoadResult(
                            events: codex, status: ToolStatus(tool: tool, available: true, eventCount: 5),
                            archivedSpans: spans ? [.init(archived: 2..<6, current: 1..<5)] : [])
                    default:
                        return UsageLoadResult(events: [], status: ToolStatus(tool: tool, available: false, eventCount: 0))
                    }
                }
                // Controle: cache marcado como diferente do banco forca o caminho completo.
                var previous = cache
                previous.matchesArchive = spans
                return UsageRefresh.run(
                    previous: previous, stamps: [:], force: true, refreshRemote: false,
                    now: Date(timeIntervalSince1970: 20), io: io)
            }
            let incremental = run(archive, spans: true)
            let complete = run(control, spans: false)
            #expect(incremental.persisted && complete.persisted)
            #expect(incremental.snapshot.matchesArchive)
            try expectSame(archive, control)
            // Incremental nao reescreve linha nenhuma (o evento novo e INSERT); o
            // completo reescreve as linhas do Codex que mudaram de posicao.
            let fast = try rewrites(archive)
            let full = try rewrites(control)
            #expect(fast == 0)
            #expect(full > 0)
        }
    }

    @Test func eventoQueSaiDoSnapshotViraHistoricoIgualAoCaminhoCompleto() throws {
        // Claude perde o evento "a": o Codex desloca para tras.
        let next = [base[1]] + base[2...5]
        try writeBoth(base: base, next: next, spans: [.init(archived: 2..<6, current: 1..<5)]) { archive, control in
            try expectSame(archive, control)
            let count = try UsageArchive.load(at: archive)?.events.count; #expect(count == 5)
        }
    }
}
