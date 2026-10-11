import Foundation
import SQLite3

/// Gravacao incremental: trechos que a recarga copiou intactos de um snapshot
/// igual ao banco nao passam de novo pelo caminho completo (validacao,
/// identidade, upsert com fusao de metadata). O gravador confere no banco que
/// as linhas daquele trecho sao exatamente aqueles eventos, reposiciona as
/// linhas para a ordem nova e as marca como atuais. Trecho que nao confere
/// volta inteiro para o caminho completo, que continua sendo a referencia.
extension UsageArchiveWriter {
    /// Trecho conferido, na chave de ordem do banco (`UsageArchive.orderKeys`).
    private struct KeyedSpan {
        let span: UsageSnapshot.ArchivedSpan
        let old: Range<Int64>
        let new: Range<Int64>
    }

    func reuseArchivedSpans() throws {
        guard latest, options.legacyImport == nil, !options.legacyReplay, !snapshot.archivedSpans.isEmpty,
              try !hasActiveLegacyRows() else { return }
        try prepareAnonymousTools()
        let candidates = snapshot.archivedSpans.flatMap(reusableParts).sorted { $0.current.lowerBound < $1.current.lowerBound }
        var covered = IndexSet()
        for span in candidates { covered.insert(integersIn: span.current) }
        // Evento reprocessado com a mesma identidade de um evento do trecho mudaria
        // qual copia fica com a linha: esse trecho vai pelo caminho completo.
        var processedKeys = Set<String>()
        for (order, event) in snapshot.events.enumerated() where !covered.contains(order) {
            if let id = event.sourceEventID { processedKeys.insert("\(event.tool.rawValue):id:\(id)") }
        }
        let storedKeys = try activeOrderKeys()
        var accepted: [KeyedSpan] = []
        var archivedTaken = IndexSet()
        var currentTaken = IndexSet()
        for span in candidates {
            try Task.checkCancellation()
            guard let keyed = keyed(span, storedKeys: storedKeys),
                  !archivedTaken.intersects(integersIn: span.archived),
                  !currentTaken.intersects(integersIn: span.current),
                  !snapshot.events[span.current].contains(where: { event in
                      // A identidade do evento ou uma que ele substitui chega por evento reprocessado:
                      // a relacao (quem aposenta quem) so o caminho completo resolve.
                      let own = event.sourceEventID.map { processedKeys.contains("\(event.tool.rawValue):id:\($0)") }
                      let replaced = (event.metadata?.supersededSourceEventIDs ?? [])
                          .contains { processedKeys.contains("\(event.tool.rawValue):id:\($0)") }
                      return own == true || replaced
                  }),
                  try archivedRowsMatch(keyed)
            else { continue }
            accepted.append(keyed)
            archivedTaken.insert(integersIn: span.archived)
            currentTaken.insert(integersIn: span.current)
        }
        // Trechos recusados tambem voltam ao caminho completo: se um deles repete a identidade de um
        // evento de trecho aceito, o upsert sobrescreveria a linha reaproveitada sem a checagem de
        // duplicata. Esse trecho aceito tambem volta, ate o conjunto ficar estavel.
        var changed = true
        while changed {
            changed = false
            var reprocessed = Set<String>()
            for (order, event) in snapshot.events.enumerated() where !currentTaken.contains(order) {
                if let id = event.sourceEventID { reprocessed.insert("\(event.tool.rawValue):id:\(id)") }
            }
            accepted.removeAll { keyed in
                let collides = snapshot.events[keyed.span.current].contains { event in
                    let own = event.sourceEventID.map { reprocessed.contains("\(event.tool.rawValue):id:\($0)") }
                    let replaced = (event.metadata?.supersededSourceEventIDs ?? [])
                        .contains { reprocessed.contains("\(event.tool.rawValue):id:\($0)") }
                    return own == true || replaced
                }
                if collides {
                    currentTaken.remove(integersIn: keyed.span.current)
                    archivedTaken.remove(integersIn: keyed.span.archived)
                    changed = true
                }
                return collides
            }
        }
        guard !accepted.isEmpty else { return }
        try moveArchivedRows(accepted)
        reused = currentTaken
    }

    /// Chave de ordem de todas as linhas ativas, na ordem do banco: a posicao `n` do
    /// snapshot que foi lido do banco e a `n`-esima chave.
    private func activeOrderKeys() throws -> [Int64] {
        let statement = try UsageArchive.prepare(
            database, "SELECT active_order FROM usage_events WHERE active_generation=? ORDER BY active_order")
        defer { sqlite3_finalize(statement) }
        UsageArchive.bindText(statement, 1, generation)
        var keys: [Int64] = []
        while true {
            let result = sqlite3_step(statement)
            if result == SQLITE_DONE { return keys }
            guard result == SQLITE_ROW else { throw UsageArchive.databaseError(database) }
            keys.append(sqlite3_column_int64(statement, 0))
        }
    }

    /// O trecho em chaves do banco, ou nil se as chaves dele nao forem consecutivas
    /// (nos dois lados): so trecho consecutivo pode ser reposicionado de uma vez.
    private func keyed(_ span: UsageSnapshot.ArchivedSpan, storedKeys: [Int64]) -> KeyedSpan? {
        guard span.archived.lowerBound >= 0, span.archived.upperBound <= storedKeys.count,
              span.current.lowerBound >= 0, span.current.upperBound <= orderKeys.count, !span.current.isEmpty
        else { return nil }
        let count = Int64(span.current.count)
        let oldStart = storedKeys[span.archived.lowerBound]
        let newStart = orderKeys[span.current.lowerBound]
        guard storedKeys[span.archived.upperBound - 1] - oldStart == count - 1,
              orderKeys[span.current.upperBound - 1] - newStart == count - 1
        else { return nil }
        return KeyedSpan(span: span, old: oldStart..<(oldStart + count), new: newStart..<(newStart + count))
    }

    private func hasActiveLegacyRows() throws -> Bool {
        let statement = try UsageArchive.prepare(
            database,
            "SELECT EXISTS(SELECT 1 FROM usage_events WHERE legacy_import IS NOT NULL AND superseded_by IS NULL)")
        defer { sqlite3_finalize(statement) }
        guard sqlite3_step(statement) == SQLITE_ROW else { throw UsageArchive.databaseError(database) }
        return sqlite3_column_int(statement, 0) != 0
    }

    /// Pedacos do trecho que podem ser reaproveitados: de uma ferramenta so e
    /// sem eventos que aposentam ou reativam outras linhas (esses efeitos
    /// dependem do caminho completo). O trecho e cortado nesses eventos, que
    /// seguem pelo caminho completo; os pedacos continuam sendo copias exatas.
    private func reusableParts(_ span: UsageSnapshot.ArchivedSpan) -> [UsageSnapshot.ArchivedSpan] {
        guard !span.current.isEmpty, span.archived.count == span.current.count,
              span.archived.lowerBound >= 0, span.current.lowerBound >= 0,
              span.current.upperBound <= snapshot.events.count
        else { return [] }
        let shift = span.archived.lowerBound - span.current.lowerBound
        var parts: [UsageSnapshot.ArchivedSpan] = []
        var start: Int?
        func close(at end: Int) {
            if let begin = start, begin < end {
                parts.append(.init(archived: (begin + shift)..<(end + shift), current: begin..<end))
            }
            start = nil
        }
        for index in span.current {
            let event = snapshot.events[index]
            // Copias legadas (sem identidade) so existem em algumas ferramentas: sem elas a relacao
            // nao tem o que aposentar. As identidades listadas (`supersededSourceEventIDs`) nao cortam
            // o trecho: `archivedRowsMatch` confere no banco que a aposentadoria ja foi feita.
            let hasLegacyCounterpart = anonymousTools?.contains(event.tool) ?? true
            let linked = event.metadata.map {
                (hasLegacyCounterpart
                    && ($0.supersededLegacyFingerprints != nil || $0.supersededLegacySourcePaths != nil))
                    || $0.reconciledResidual != nil
            } ?? false
            if let begin = start, snapshot.events[begin].tool != event.tool { close(at: index) }
            if linked {
                close(at: index)
            } else if start == nil {
                start = index
            }
        }
        close(at: span.current.upperBound)
        return parts
    }

    /// As linhas ativas nas chaves antigas sao exatamente os eventos do trecho,
    /// na mesma ordem: chave, ferramenta, identidade e tokens.
    private func archivedRowsMatch(_ keyed: KeyedSpan) throws -> Bool {
        let span = keyed.span
        let statement = try UsageArchive.prepare(
            database,
            """
            SELECT active_order,tool,source_event_id,input_tokens,output_tokens,cache_tokens,total_tokens,event_key,reference_date,model
            FROM usage_events WHERE active_generation=? AND active_order BETWEEN ? AND ? ORDER BY active_order
            """)
        defer { sqlite3_finalize(statement) }
        // A linha trocada por outra (`supersededSourceEventIDs`) ja esta aposentada por este evento e nao
        // aposenta ninguem por conta propria? Entao regravar o evento nao mudaria nada no banco.
        let pending = try UsageArchive.prepare(
            database,
            """
            SELECT EXISTS(SELECT 1 FROM usage_events AS replaced
              WHERE replaced.tool=?1 AND replaced.source_event_id=?2 AND replaced.event_key!=?3
                AND (replaced.superseded_by IS NOT ?3
                  OR EXISTS(SELECT 1 FROM usage_events AS hidden WHERE hidden.superseded_by=replaced.event_key)))
            """)
        defer { sqlite3_finalize(pending) }
        UsageArchive.bindText(statement, 1, generation)
        sqlite3_bind_int64(statement, 2, keyed.old.lowerBound)
        sqlite3_bind_int64(statement, 3, keyed.old.upperBound - 1)
        var offset = 0
        while true {
            let result = sqlite3_step(statement)
            if result == SQLITE_DONE { return offset == span.current.count }
            guard result == SQLITE_ROW else { throw UsageArchive.databaseError(database) }
            guard offset < span.current.count,
                  sqlite3_column_int64(statement, 0) == keyed.old.lowerBound + Int64(offset)
            else { return false }
            let event = snapshot.events[span.current.lowerBound + offset]
            guard UsageArchive.text(statement, 1) == event.tool.rawValue,
                  UsageArchive.text(statement, 2) == event.sourceEventID,
                  sqlite3_column_int64(statement, 3) == Int64(event.input),
                  sqlite3_column_int64(statement, 4) == Int64(event.output),
                  sqlite3_column_int64(statement, 5) == Int64(event.cache),
                  sqlite3_column_int64(statement, 6) == Int64(event.total),
                  abs(sqlite3_column_double(statement, 8) - event.date.timeIntervalSinceReferenceDate) <= 0.000002,
                  UsageArchive.text(statement, 9) == event.model
            else { return false }
            for replaced in event.metadata?.supersededSourceEventIDs ?? [] where replaced != event.sourceEventID {
                guard let key = UsageArchive.text(statement, 7) else { return false }
                UsageArchive.reset(pending)
                UsageArchive.bindText(pending, 1, event.tool.rawValue)
                UsageArchive.bindText(pending, 2, replaced)
                UsageArchive.bindText(pending, 3, key)
                guard sqlite3_step(pending) == SQLITE_ROW else { throw UsageArchive.databaseError(database) }
                if sqlite3_column_int(pending, 0) != 0 { return false }
            }
            offset += 1
        }
    }

    /// Marca as linhas como atuais e as leva para a chave nova. Trechos vizinhos
    /// com o mesmo deslocamento viram uma faixa; faixa sem deslocamento nao e
    /// tocada (cada linha carrega a metadata inteira, reescrever custa). As faixas
    /// deslocadas mudam num unico UPDATE (faixas em tabela temporaria), avaliado sobre a chave original
    /// de cada linha: nenhuma linha e movida duas vezes.
    private func moveArchivedRows(_ spans: [KeyedSpan]) throws {
        var runs: [(old: Range<Int64>, new: Range<Int64>)] = []
        for span in spans.sorted(by: { $0.old.lowerBound < $1.old.lowerBound }) {
            if let last = runs.last, last.old.upperBound == span.old.lowerBound,
               last.new.upperBound == span.new.lowerBound {
                runs[runs.count - 1] = (
                    last.old.lowerBound..<span.old.upperBound, last.new.lowerBound..<span.new.upperBound)
            } else {
                runs.append((span.old, span.new))
            }
        }
        let mark = try UsageArchive.prepare(
            database,
            """
            INSERT INTO current_keys SELECT event_key,0 FROM usage_events
            WHERE active_generation=? AND active_order BETWEEN ? AND ?
            """)
        defer { sqlite3_finalize(mark) }
        for run in runs {
            UsageArchive.reset(mark)
            UsageArchive.bindText(mark, 1, generation)
            sqlite3_bind_int64(mark, 2, run.old.lowerBound)
            sqlite3_bind_int64(mark, 3, run.old.upperBound - 1)
            try UsageArchive.stepDone(database, mark)
        }
        let shifted = runs.filter { $0.old.lowerBound != $0.new.lowerBound }
        guard !shifted.isEmpty else { return }
        // Faixas numa tabela temporaria (lo e a chave primaria): o UPDATE procura a faixa de cada linha
        // por chave, sem montar uma expressao com uma clausula por faixa (o SQLite recusa mais de 1000
        // niveis e a gravacao falharia a cada recarga).
        try UsageArchive.execute(database, """
            DROP TABLE IF EXISTS temp.order_moves;
            CREATE TEMP TABLE order_moves(lo INTEGER PRIMARY KEY,hi INTEGER NOT NULL,delta INTEGER NOT NULL);
            """)
        let insertMove = try UsageArchive.prepare(database, "INSERT INTO temp.order_moves VALUES(?,?,?)")
        do {
            defer { sqlite3_finalize(insertMove) }
            for run in shifted {
                UsageArchive.reset(insertMove)
                sqlite3_bind_int64(insertMove, 1, run.old.lowerBound)
                sqlite3_bind_int64(insertMove, 2, run.old.upperBound - 1)
                sqlite3_bind_int64(insertMove, 3, run.new.lowerBound - run.old.lowerBound)
                try UsageArchive.stepDone(database, insertMove)
            }
        }
        let move = try UsageArchive.prepare(
            database,
            """
            UPDATE usage_events SET active_order=active_order+(
              SELECT delta FROM temp.order_moves
              WHERE lo=(SELECT max(lo) FROM temp.order_moves WHERE lo<=usage_events.active_order)
                AND hi>=usage_events.active_order)
            WHERE active_generation=? AND EXISTS(
              SELECT 1 FROM temp.order_moves
              WHERE lo=(SELECT max(lo) FROM temp.order_moves WHERE lo<=usage_events.active_order)
                AND hi>=usage_events.active_order)
            """)
        do {
            defer { sqlite3_finalize(move) }
            UsageArchive.bindText(move, 1, generation)
            try UsageArchive.stepDone(database, move)
        }
        try UsageArchive.execute(database, "DROP TABLE temp.order_moves")
    }
}
