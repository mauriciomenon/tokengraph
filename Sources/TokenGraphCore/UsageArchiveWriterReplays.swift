import Foundation
import SQLite3

/// Sessao filha do Codex (fork ou subagente) copia o historico do pai no inicio,
/// com os horarios reescritos. Leituras antigas gravaram essa copia como consumo
/// novo (um unico acumulado de 1,3 B tokens contado por sessao filha). O leitor
/// atual descarta a copia e informa as identidades; aqui as linhas ja gravadas
/// com elas saem da contagem (`superseded_by`), sem apagar o registro.
extension UsageArchiveWriter {
    static let replayMarker = "codex-replay"

    func retireReplayedRecords() throws {
        guard latest, legacyImport == nil else { return }
        // A marca nao e definitiva: linha marcada que o leitor atual volta a trazer como consumo real
        // (mudanca de regra do leitor) volta a contar.
        try UsageArchive.execute(database, """
            UPDATE usage_events SET superseded_by=NULL
            WHERE superseded_by='codex-replay' AND tool='codex'
              AND event_key IN (SELECT event_key FROM current_keys)
            """)
        guard !snapshot.replayedCodexIDs.isEmpty else { return }
        let retire = try UsageArchive.prepare(
            database,
            """
            UPDATE usage_events SET superseded_by=?
            WHERE tool='codex' AND source_event_id=? AND superseded_by IS NULL
              AND NOT EXISTS(SELECT 1 FROM current_keys WHERE current_keys.event_key=usage_events.event_key)
            """)
        defer { sqlite3_finalize(retire) }
        for id in Set(snapshot.replayedCodexIDs) {
            try Task.checkCancellation()
            UsageArchive.reset(retire)
            UsageArchive.bindText(retire, 1, Self.replayMarker)
            UsageArchive.bindText(retire, 2, id)
            try UsageArchive.stepDone(database, retire)
        }
    }
}
