import Foundation
import SQLite3

/// Sessao filha do Codex (fork ou subagente) copia o historico do pai no inicio,
/// com os horarios reescritos. Leituras antigas gravaram essa copia como consumo
/// novo (um unico acumulado de 1,3 B tokens contado por sessao filha). O leitor
/// atual descarta a copia e informa as identidades; aqui as linhas ja gravadas
/// com elas saem da contagem (`superseded_by`), sem apagar o registro.
///
/// As identidades informadas ficam numa tabela do proprio banco (`usage_replayed_ids`)
/// na mesma transacao: o que ainda nao foi aposentado (gravacao que nao foi a mais recente,
/// app fechado antes) continua pendente e e aposentado na proxima gravacao, sem depender de o
/// Codex ser relido.
extension UsageArchiveWriter {
    static let replayMarker = "codex-replay"

    func retireReplayedRecords() throws {
        guard legacyImport == nil else { return }
        try UsageArchive.execute(database, """
            CREATE TABLE IF NOT EXISTS usage_replayed_ids(source_event_id TEXT PRIMARY KEY) WITHOUT ROWID
            """)
        if !snapshot.replayedCodexIDs.isEmpty {
            let record = try UsageArchive.prepare(
                database, "INSERT OR IGNORE INTO usage_replayed_ids(source_event_id) VALUES(?)")
            defer { sqlite3_finalize(record) }
            for id in Set(snapshot.replayedCodexIDs) {
                try Task.checkCancellation()
                UsageArchive.reset(record)
                UsageArchive.bindText(record, 1, id)
                try UsageArchive.stepDone(database, record)
            }
        }
        guard latest else { return }
        // A marca nao e definitiva: linha marcada que o leitor atual volta a trazer como consumo real
        // (mudanca de regra do leitor) volta a contar, e a identidade sai da lista de copias.
        try UsageArchive.execute(database, """
            UPDATE usage_events SET superseded_by=NULL
            WHERE superseded_by='\(Self.replayMarker)' AND tool='codex'
              AND event_key IN (SELECT event_key FROM current_keys);
            DELETE FROM usage_replayed_ids WHERE source_event_id IN (
              SELECT source_event_id FROM usage_events WHERE tool='codex'
                AND event_key IN (SELECT event_key FROM current_keys) AND source_event_id IS NOT NULL);
            """)
        try UsageArchive.execute(database, """
            UPDATE usage_events SET superseded_by='\(Self.replayMarker)'
            WHERE tool='codex' AND superseded_by IS NULL
              AND source_event_id IN (SELECT source_event_id FROM usage_replayed_ids)
              AND NOT EXISTS(SELECT 1 FROM current_keys WHERE current_keys.event_key=usage_events.event_key)
            """)
    }
}
