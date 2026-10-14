import Foundation
import SQLite3
import Testing
@testable import TokenGraphCore

/// Recarga do Devin pelas marcas das sessoes: so relê o que mudou, e o resultado e igual ao da leitura completa.
struct DevinDeltaLoadTests {
    private let inicio = Date(timeIntervalSince1970: 1_790_000_000)

    private func withDatabase(_ body: (URL, OpaquePointer) throws -> Void) throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("tg-devin-delta-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appendingPathComponent("sessions.db")
        var pointer: OpaquePointer?
        guard sqlite3_open(url.path, &pointer) == SQLITE_OK, let connection = pointer else {
            throw LoaderError.message("Falha ao abrir fixture Devin")
        }
        defer { sqlite3_close(connection) }
        try run(connection, """
            CREATE TABLE sessions(id TEXT PRIMARY KEY,model TEXT,working_directory TEXT,agent_mode TEXT,
              backend_type TEXT,last_activity_at INTEGER);
            INSERT INTO sessions VALUES('a','modelo','/x','normal','local',100);
            INSERT INTO sessions VALUES('b','modelo','/y','normal','local',100);
            CREATE TABLE message_nodes(row_id INTEGER PRIMARY KEY AUTOINCREMENT,session_id TEXT,node_id INTEGER,
              parent_node_id INTEGER,chat_message TEXT,created_at INTEGER,metadata TEXT);
            """)
        for index in 1...3 { try insert(connection, session: "a", message: "a\(index)", tokens: index) }
        for index in 1...3 { try insert(connection, session: "b", message: "b\(index)", tokens: 10 + index) }
        try body(url, connection)
    }

    private func run(_ connection: OpaquePointer, _ sql: String) throws {
        guard sqlite3_exec(connection, sql, nil, nil, nil) == SQLITE_OK else {
            throw LoaderError.message("Falha SQL na fixture Devin: \(String(cString: sqlite3_errmsg(connection)))")
        }
    }

    private func insert(_ connection: OpaquePointer, session: String, message: String, tokens: Int) throws {
        try run(connection, """
            INSERT INTO message_nodes(session_id,node_id,parent_node_id,chat_message,created_at) VALUES('\(session)',
            (SELECT COUNT(*) FROM message_nodes),NULL,
            '{"role":"assistant","message_id":"\(message)","metadata":{"request_id":"req-\(message)",
            "metrics":{"input_tokens":\(tokens),"output_tokens":1}}}',1789481219);
            """)
    }

    private func touch(_ connection: OpaquePointer, session: String, activity: Int) throws {
        try run(connection, "UPDATE sessions SET last_activity_at=\(activity) WHERE id='\(session)'")
    }

    private func slim(_ events: [TokenEvent]) -> [TokenEvent] {
        events.map { event in
            var copy = event
            copy.dropRawEvidence()
            return copy
        }
    }

    private func cache(from loaded: DevinLoader.Loaded) -> UsageSnapshot {
        var snapshot = UsageSnapshot(savedAt: Date(timeIntervalSince1970: 1), stamps: [:], events: slim(loaded.events))
        snapshot.devinRows = loaded.rows
        return snapshot
    }

    private func expectDeltaMatchesFull(_ url: URL, cache: UsageSnapshot, now: Date) throws {
        let full = try DevinLoader.loadIncremental(database: url, previous: nil, now: now)
        let delta = try DevinLoader.loadIncremental(database: url, previous: cache, now: now)
        #expect(slim(delta.events) == slim(full.events))
        #expect(delta.detail == full.detail)
        #expect(DevinLoader.withoutMarks(delta.rows) == DevinLoader.withoutMarks(full.rows))
    }

    @Test func trechosIguaisAoCacheViramReaproveitamentoEEventoRefeitoNao() throws {
        try withDatabase { url, connection in
            let first = try DevinLoader.loadIncremental(database: url, previous: nil, now: inicio)
            let previous = cache(from: first)
            try insert(connection, session: "b", message: "b4", tokens: 14)
            try touch(connection, session: "b", activity: 200)
            let delta = try DevinLoader.loadIncremental(
                database: url, previous: previous, now: inicio.addingTimeInterval(60))
            let spans = DevinLoader.unchangedSpans(delta.events, previous: previous, tool: .devin, minimum: 1)
            // Linhas sem mudanca (de A e as antigas de B) vem do cache e formam trecho; a linha nova nao.
            #expect(!spans.isEmpty)
            for span in spans {
                #expect(Array(delta.events[span.current]) == Array(previous.events[span.archived]))
                #expect(!delta.events[span.current].contains { $0.sourceEventID == "b:message:b4" })
            }
            #expect(spans.reduce(0) { $0 + $1.current.count } == previous.events.count)
            #expect(delta.events.count == previous.events.count + 1)
        }
    }

    @Test func primeiraLeituraGuardaAsMarcasDeCadaSessao() throws {
        try withDatabase { url, _ in
            let first = try DevinLoader.loadIncremental(database: url, previous: nil, now: inicio)
            let state = try #require(DevinLoader.SourceState(first.rows))
            #expect(state.maxRowID == 6 && state.nodeCount == 6 && Set(state.sessions.keys) == ["a", "b"])
            #expect(DevinLoader.withoutMarks(first.rows).count == 6)
        }
    }

    @Test func soSessaoComAtividadeNovaEReLidaEOResultadoEIgualAoCompleto() throws {
        try withDatabase { url, connection in
            let first = try DevinLoader.loadIncremental(database: url, previous: nil, now: inicio)
            var previous = cache(from: first)
            // O cache da sessao A e marcado: se aparecer no resultado, A nao foi relida.
            for index in previous.events.indices where previous.events[index].sourceEventID?.hasPrefix("a:") == true {
                previous.events[index].model = "adulterado"
            }
            try insert(connection, session: "b", message: "b4", tokens: 14)
            try touch(connection, session: "b", activity: 200)
            let delta = try DevinLoader.loadIncremental(
                database: url, previous: previous, now: inicio.addingTimeInterval(60))
            #expect(delta.events.filter { $0.model == "adulterado" }.count == 3)
            #expect(delta.events.contains { $0.sourceEventID == "b:message:b4" })
            #expect(delta.events.count == 7)
            for index in previous.events.indices { previous.events[index].model = first.events[index].model }
            try expectDeltaMatchesFull(url, cache: previous, now: inicio.addingTimeInterval(60))
        }
    }

    @Test func linhaNovaSemMudarAtividadeEntraPeloMaiorId() throws {
        try withDatabase { url, connection in
            let previous = cache(from: try DevinLoader.loadIncremental(database: url, previous: nil, now: inicio))
            try insert(connection, session: "a", message: "a4", tokens: 4)
            let delta = try DevinLoader.loadIncremental(
                database: url, previous: previous, now: inicio.addingTimeInterval(60))
            #expect(delta.events.contains { $0.sourceEventID == "a:message:a4" })
            try expectDeltaMatchesFull(url, cache: previous, now: inicio.addingTimeInterval(60))
        }
    }

    @Test func mudancaNoModeloDaSessaoRefazSoAsLinhasDela() throws {
        try withDatabase { url, connection in
            let previous = cache(from: try DevinLoader.loadIncremental(database: url, previous: nil, now: inicio))
            try run(connection, "UPDATE sessions SET model='outro' WHERE id='a'")
            try expectDeltaMatchesFull(url, cache: previous, now: inicio.addingTimeInterval(60))
        }
    }

    @Test func linhaApagadaVoltaALeituraCompleta() throws {
        try withDatabase { url, connection in
            let previous = cache(from: try DevinLoader.loadIncremental(database: url, previous: nil, now: inicio))
            try run(connection, "DELETE FROM message_nodes WHERE row_id=2")
            let agora = inicio.addingTimeInterval(60)
            let delta = try DevinLoader.loadIncremental(database: url, previous: previous, now: agora)
            #expect(delta.events.count == 5)
            #expect(!delta.events.contains { $0.sourceEventID == "a:message:a2" })
            // Leitura completa: as marcas foram refeitas (contagem nova e hora da leitura completa).
            let state = try #require(DevinLoader.SourceState(delta.rows))
            #expect(state.nodeCount == 5 && state.fullAt == agora.timeIntervalSince1970)
            try expectDeltaMatchesFull(url, cache: previous, now: agora)
        }
    }

    @Test func mensagemDeSessaoSemRegistroDesligaOCaminhoIncremental() throws {
        try withDatabase { url, connection in
            try insert(connection, session: "orfa", message: "o1", tokens: 5)
            let first = try DevinLoader.loadIncremental(database: url, previous: nil, now: inicio)
            #expect(DevinLoader.SourceState(first.rows) == nil)
            #expect(first.events.contains { $0.sourceEventID == "orfa:message:o1" })
        }
    }

    @Test func linhaAntigaEditadaSemMexerNaAtividadeEPegaNaProximaRecarga() throws {
        try withDatabase { url, connection in
            var previous = cache(from: try DevinLoader.loadIncremental(database: url, previous: nil, now: inicio))
            try run(connection, """
                UPDATE message_nodes SET chat_message=json_set(chat_message,'$.metadata.metrics.input_tokens',77)
                WHERE row_id=1
                """)
            for index in previous.events.indices { previous.events[index].model = "adulterado" }
            let dentro = try DevinLoader.loadIncremental(
                database: url, previous: previous, now: inicio.addingTimeInterval(60))
            // So a linha editada foi relida; as outras 5 seguem do cache.
            #expect(dentro.events.contains { $0.sourceEventID == "a:message:a1" && $0.total == 78 })
            #expect(dentro.events.filter { $0.model == "adulterado" }.count == 5)
            let fullAtSeguiu = DevinLoader.SourceState(dentro.rows)?.fullAt == inicio.timeIntervalSince1970
            #expect(fullAtSeguiu)
        }
    }

    @Test func edicaoQueNaoMudaOQueSeLeResultaIgualAoCompleto() throws {
        try withDatabase { url, connection in
            let previous = cache(from: try DevinLoader.loadIncremental(database: url, previous: nil, now: inicio))
            try run(connection, """
                UPDATE message_nodes SET chat_message=json_set(chat_message,'$.texto_qualquer','x') WHERE row_id=2
                """)
            try expectDeltaMatchesFull(url, cache: previous, now: inicio.addingTimeInterval(60))
        }
    }

    @Test func linhaApagadaEOutraInseridaComIdBaixoVoltaALeituraCompleta() throws {
        try withDatabase { url, connection in
            let previous = cache(from: try DevinLoader.loadIncremental(database: url, previous: nil, now: inicio))
            // Mesma contagem, mas a linha 3 sumiu e entrou outra no lugar dela (id reaproveitado).
            try run(connection, "DELETE FROM message_nodes WHERE row_id=3")
            try run(connection, """
                INSERT INTO message_nodes(row_id,session_id,node_id,chat_message,created_at) VALUES(3,'a',99,
                '{"role":"assistant","message_id":"novo","metadata":{"request_id":"req-novo",
                "metrics":{"input_tokens":5,"output_tokens":1}}}',1789481219)
                """)
            try expectDeltaMatchesFull(url, cache: previous, now: inicio.addingTimeInterval(60))
        }
    }

    @Test func cacheSemImpressaoDigitalNaoEIncremental() throws {
        try withDatabase { url, _ in
            let first = cache(from: try DevinLoader.loadIncremental(database: url, previous: nil, now: inicio))
            var antigo = first
            antigo.devinRows = antigo.devinRows?.filter { !$0.key.hasPrefix("\u{1F}fp:") }
            #expect(DevinLoader.SourceState(antigo.devinRows) == nil)
            try expectDeltaMatchesFull(url, cache: antigo, now: inicio.addingTimeInterval(60))
        }
    }

    @Test func leituraCompletaDeSegurancaPassadoOIntervalo() throws {
        try withDatabase { url, connection in
            var previous = cache(from: try DevinLoader.loadIncremental(database: url, previous: nil, now: inicio))
            try run(connection, """
                UPDATE message_nodes SET chat_message=json_set(chat_message,'$.metadata.metrics.input_tokens',77)
                WHERE row_id=1
                """)
            for index in previous.events.indices { previous.events[index].model = "adulterado" }
            let depois = try DevinLoader.loadIncremental(
                database: url, previous: previous,
                now: inicio.addingTimeInterval(DevinLoader.fullReadInterval + 1))
            // A leitura completa relê a fonte e refaz a linha cuja assinatura mudou; as demais seguem do cache.
            #expect(depois.events.contains { $0.sourceEventID == "a:message:a1" && $0.total == 78 })
            #expect(depois.events.filter { $0.model == "adulterado" }.count == 5)
            let state = try #require(DevinLoader.SourceState(depois.rows))
            #expect(state.fullAt == inicio.timeIntervalSince1970 + DevinLoader.fullReadInterval + 1)
        }
    }

    @Test func leituraDeSegurancaVencidaInvalidaOReaproveitamentoDoCache() throws {
        try withDatabase { url, _ in
            let snapshot = cache(from: try DevinLoader.loadIncremental(database: url, previous: nil, now: inicio))
            let fresco = inicio.addingTimeInterval(3_600)
            let vencido = inicio.addingTimeInterval(DevinLoader.fullReadInterval + 1)
            #expect(!DevinLoader.safetyReadDue(snapshot, now: fresco))
            #expect(DevinLoader.safetyReadDue(snapshot, now: vencido))
            #expect(UsageCache.canReuse(snapshot, stamps: snapshot.stamps, now: fresco))
            #expect(!UsageCache.canReuse(snapshot, stamps: snapshot.stamps, now: vencido))
            #expect(!UsageCache.canReuseTool(.devin, snapshot: snapshot, stamps: snapshot.stamps, now: vencido))
            // Cache sem marcas (banco sem as colunas): nada vence.
            var semMarcas = snapshot
            semMarcas.devinRows = DevinLoader.withoutMarks(snapshot.devinRows ?? [:])
            #expect(!DevinLoader.safetyReadDue(semMarcas, now: vencido))
        }
    }

    @Test func marcasNaoVazamParaOIndiceDeLinhas() throws {
        try withDatabase { url, _ in
            let first = try DevinLoader.loadIncremental(database: url, previous: nil, now: inicio)
            let again = try DevinLoader.loadIncremental(
                database: url, previous: cache(from: first), now: inicio.addingTimeInterval(60))
            #expect(DevinLoader.withoutMarks(again.rows) == DevinLoader.withoutMarks(first.rows))
            #expect(DevinLoader.SourceState(again.rows)?.fullAt == inicio.timeIntervalSince1970)
            // Direto no que sai: toda chave que nao e reservada e um row_id numerico, e as reservadas so sao
            // a marca geral, uma por sessao e as impressoes digitais (marcador + 1 pedaco): 6 linhas + 1 + 2 + 2.
            let proprias = again.rows.keys.filter { !$0.hasPrefix(DevinLoader.marksPrefix) }
            #expect(proprias.count == 6 && proprias.allSatisfy { Int($0) != nil })
            #expect(again.rows.count == 6 + 1 + 2 + 2)
        }
    }
}
