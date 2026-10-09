import Foundation
import SQLite3

/// Gravacao incremental: trechos que a recarga copiou intactos de um snapshot
/// igual ao banco nao passam de novo pelo caminho completo (validacao,
/// identidade, upsert com fusao de metadata). O gravador confere no banco que
/// as linhas daquele trecho sao exatamente aqueles eventos, reposiciona as
/// linhas para a ordem nova e as marca como atuais. Trecho que nao confere
/// volta inteiro para o caminho completo, que continua sendo a referencia.
extension UsageArchiveWriter {
    func reuseArchivedSpans() throws {
        guard latest, options.legacyImport == nil, !options.legacyReplay, !snapshot.archivedSpans.isEmpty,
              try !hasActiveLegacyRows() else { return }
        let candidates = snapshot.archivedSpans.flatMap(reusableParts).sorted { $0.current.lowerBound < $1.current.lowerBound }
        var covered = IndexSet()
        for span in candidates { covered.insert(integersIn: span.current) }
        // Evento reprocessado com a mesma identidade de um evento do trecho mudaria
        // qual copia fica com a linha: esse trecho vai pelo caminho completo.
        var processedKeys = Set<String>()
        for (order, event) in snapshot.events.enumerated() where !covered.contains(order) {
            if let id = event.sourceEventID { processedKeys.insert("\(event.tool.rawValue):id:\(id)") }
        }
        var accepted: [UsageSnapshot.ArchivedSpan] = []
        var archivedTaken = IndexSet()
        var currentTaken = IndexSet()
        for span in candidates {
            try Task.checkCancellation()
            guard !archivedTaken.intersects(integersIn: span.archived),
                  !currentTaken.intersects(integersIn: span.current),
                  !snapshot.events[span.current].contains(where: { event in
                      event.sourceEventID.map { processedKeys.contains("\(event.tool.rawValue):id:\($0)") } ?? false
                  }),
                  try archivedRowsMatch(span)
            else { continue }
            accepted.append(span)
            archivedTaken.insert(integersIn: span.archived)
            currentTaken.insert(integersIn: span.current)
        }
        guard !accepted.isEmpty else { return }
        try moveArchivedRows(accepted)
        reused = currentTaken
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
            let linked = event.metadata.map {
                $0.supersededSourceEventIDs != nil || $0.supersededLegacyFingerprints != nil
                    || $0.supersededLegacySourcePaths != nil || $0.reconciledResidual != nil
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

    /// As linhas ativas nas posicoes antigas sao exatamente os eventos do trecho,
    /// na mesma ordem: posicao, ferramenta, identidade e tokens.
    private func archivedRowsMatch(_ span: UsageSnapshot.ArchivedSpan) throws -> Bool {
        let statement = try UsageArchive.prepare(
            database,
            """
            SELECT active_order,tool,source_event_id,input_tokens,output_tokens,cache_tokens,total_tokens
            FROM usage_events WHERE active_generation=? AND active_order BETWEEN ? AND ? ORDER BY active_order
            """)
        defer { sqlite3_finalize(statement) }
        UsageArchive.bindText(statement, 1, generation)
        sqlite3_bind_int64(statement, 2, Int64(span.archived.lowerBound))
        sqlite3_bind_int64(statement, 3, Int64(span.archived.upperBound - 1))
        var offset = 0
        while true {
            let result = sqlite3_step(statement)
            if result == SQLITE_DONE { return offset == span.current.count }
            guard result == SQLITE_ROW else { throw UsageArchive.databaseError(database) }
            guard offset < span.current.count,
                  sqlite3_column_int64(statement, 0) == Int64(span.archived.lowerBound + offset)
            else { return false }
            let event = snapshot.events[span.current.lowerBound + offset]
            guard UsageArchive.text(statement, 1) == event.tool.rawValue,
                  UsageArchive.text(statement, 2) == event.sourceEventID,
                  sqlite3_column_int64(statement, 3) == Int64(event.input),
                  sqlite3_column_int64(statement, 4) == Int64(event.output),
                  sqlite3_column_int64(statement, 5) == Int64(event.cache),
                  sqlite3_column_int64(statement, 6) == Int64(event.total)
            else { return false }
            offset += 1
        }
    }

    /// Marca as linhas como atuais e as leva para a posicao nova. Trechos
    /// vizinhos com o mesmo deslocamento viram uma faixa; faixa sem deslocamento
    /// nao e tocada (cada linha carrega a metadata inteira, reescrever custa).
    /// As faixas deslocadas mudam num unico UPDATE com CASE, avaliado sobre a
    /// posicao original de cada linha: nenhuma linha e movida duas vezes.
    private func moveArchivedRows(_ spans: [UsageSnapshot.ArchivedSpan]) throws {
        var runs: [UsageSnapshot.ArchivedSpan] = []
        for span in spans.sorted(by: { $0.archived.lowerBound < $1.archived.lowerBound }) {
            if let last = runs.last, last.archived.upperBound == span.archived.lowerBound,
               last.current.upperBound == span.current.lowerBound {
                runs[runs.count - 1] = .init(
                    archived: last.archived.lowerBound..<span.archived.upperBound,
                    current: last.current.lowerBound..<span.current.upperBound)
            } else {
                runs.append(span)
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
            sqlite3_bind_int64(mark, 2, Int64(run.archived.lowerBound))
            sqlite3_bind_int64(mark, 3, Int64(run.archived.upperBound - 1))
            try UsageArchive.stepDone(database, mark)
        }
        let shifted = runs.filter { $0.archived.lowerBound != $0.current.lowerBound }
        guard !shifted.isEmpty else { return }
        let branches = Array(repeating: "WHEN active_order BETWEEN ? AND ? THEN active_order+?", count: shifted.count)
        let ranges = Array(repeating: "active_order BETWEEN ? AND ?", count: shifted.count)
        let move = try UsageArchive.prepare(
            database,
            """
            UPDATE usage_events SET active_order=CASE \(branches.joined(separator: " ")) END
            WHERE active_generation=? AND (\(ranges.joined(separator: " OR ")))
            """)
        defer { sqlite3_finalize(move) }
        var index: Int32 = 1
        func bind(_ value: Int) {
            sqlite3_bind_int64(move, index, Int64(value))
            index += 1
        }
        for run in shifted {
            bind(run.archived.lowerBound)
            bind(run.archived.upperBound - 1)
            bind(run.current.lowerBound - run.archived.lowerBound)
        }
        UsageArchive.bindText(move, index, generation)
        index += 1
        for run in shifted {
            bind(run.archived.lowerBound)
            bind(run.archived.upperBound - 1)
        }
        try UsageArchive.stepDone(database, move)
    }
}
