import Foundation
import SQLite3

/// Trilha de auditoria do banco: a cada gravacao guarda o total ativo por ferramenta quando ele muda
/// e confere contra o anterior. O banco e a unica copia do historico depois que as fontes forem
/// apagadas, entao uma queda (linhas ou tokens que somem) ou um salto (inflacao, como a copia do
/// historico do pai nas sessoes do Codex) nao pode passar despercebido.
extension UsageArchive {
    /// Salto a partir do qual a gravacao e anotada como suspeita (so ferramenta com mais de 1 M de tokens).
    /// Qualquer queda de tokens ou de eventos e suspeita, sem limiar: o historico so cresce.
    static let auditJumpFraction = 0.25
    /// Quanto tempo um alerta aparece nos erros do app.
    static let auditAlertWindow: TimeInterval = 86_400

    struct AuditTotal: Equatable {
        var events: Int
        var tokens: Int
    }

    /// Mensagem em linguagem de gente para uma variacao suspeita; nil se a variacao e normal.
    static func auditAnomaly(tool: String, previous: AuditTotal, current: AuditTotal) -> String? {
        let lostEvents = previous.events - current.events
        let jump = previous.tokens > 1_000_000 ? Double(current.tokens - previous.tokens) / Double(previous.tokens) : 0
        if lostEvents > 0 || current.tokens < previous.tokens {
            return "O total de \(tool) caiu nesta gravacao: \(previous.events) eventos e \(previous.tokens) tokens "
                + "para \(current.events) eventos e \(current.tokens) tokens. As linhas continuam no banco "
                + "(sao marcadas como substituidas, nunca apagadas); conferir se foi uma correcao esperada."
        }
        if jump > auditJumpFraction {
            return "O total de \(tool) subiu \(Int((jump * 100).rounded()))% em uma gravacao: "
                + "\(previous.tokens) para \(current.tokens) tokens. Conferir se nao ha contagem em dobro."
        }
        return nil
    }

    /// Chamado dentro da transacao de gravacao. Devolve as variacoes suspeitas (tambem gravadas em
    /// `usage_audit_alerts`, que os erros do app leem por 24 h).
    @discardableResult
    static func recordAudit(_ database: OpaquePointer, now: Date = Date()) throws -> [String] {
        try execute(database, """
            CREATE TABLE IF NOT EXISTS usage_audit(
              seq INTEGER PRIMARY KEY AUTOINCREMENT,at REAL NOT NULL,tool TEXT NOT NULL,
              events INTEGER NOT NULL,tokens INTEGER NOT NULL);
            CREATE INDEX IF NOT EXISTS usage_audit_tool ON usage_audit(tool,seq);
            CREATE TABLE IF NOT EXISTS usage_audit_alerts(
              seq INTEGER PRIMARY KEY AUTOINCREMENT,at REAL NOT NULL,tool TEXT NOT NULL,detail TEXT NOT NULL);
            """)
        var latest: [String: AuditTotal] = [:]
        let last = try prepare(database, """
            SELECT tool,events,tokens FROM usage_audit
            WHERE seq IN (SELECT max(seq) FROM usage_audit GROUP BY tool)
            """)
        defer { sqlite3_finalize(last) }
        while true {
            let result = sqlite3_step(last)
            if result == SQLITE_DONE { break }
            // Consulta interrompida (prazo, cancelamento) nao pode virar baseline parcial.
            guard result == SQLITE_ROW else { try Task.checkCancellation(); throw databaseError(database) }
            if let tool = text(last, 0) {
                latest[tool] = AuditTotal(events: Int(sqlite3_column_int64(last, 1)), tokens: Int(sqlite3_column_int64(last, 2)))
            }
        }
        let current = try prepare(database, """
            SELECT tool,COUNT(*),COALESCE(SUM(total_tokens),0) FROM usage_events
            WHERE superseded_by IS NULL GROUP BY tool
            """)
        defer { sqlite3_finalize(current) }
        var totals: [String: AuditTotal] = [:]
        while true {
            let result = sqlite3_step(current)
            if result == SQLITE_DONE { break }
            guard result == SQLITE_ROW else { try Task.checkCancellation(); throw databaseError(database) }
            if let tool = text(current, 0) {
                totals[tool] = AuditTotal(events: Int(sqlite3_column_int64(current, 1)), tokens: Int(sqlite3_column_int64(current, 2)))
            }
        }
        // Ferramenta que tinha total e some do resultado tambem e queda.
        for tool in latest.keys where totals[tool] == nil { totals[tool] = AuditTotal(events: 0, tokens: 0) }
        let insert = try prepare(database, "INSERT INTO usage_audit(at,tool,events,tokens) VALUES(?,?,?,?)")
        defer { sqlite3_finalize(insert) }
        let alert = try prepare(database, "INSERT INTO usage_audit_alerts(at,tool,detail) VALUES(?,?,?)")
        defer { sqlite3_finalize(alert) }
        var anomalies: [String] = []
        for (tool, total) in totals.sorted(by: { $0.key < $1.key }) where latest[tool] != total {
            reset(insert)
            sqlite3_bind_double(insert, 1, now.timeIntervalSince1970)
            bindText(insert, 2, tool)
            sqlite3_bind_int64(insert, 3, Int64(total.events))
            sqlite3_bind_int64(insert, 4, Int64(total.tokens))
            try stepDone(database, insert)
            guard let before = latest[tool], let message = auditAnomaly(tool: tool, previous: before, current: total)
            else { continue }
            reset(alert)
            sqlite3_bind_double(alert, 1, now.timeIntervalSince1970)
            bindText(alert, 2, tool)
            bindText(alert, 3, message)
            try stepDone(database, alert)
            anomalies.append(message)
        }
        return anomalies
    }

    /// Alertas de auditoria ainda em aberto, para os erros do app: dentro da janela de 24 h e sem uma
    /// gravacao posterior daquela ferramenta (o total so e gravado na auditoria quando muda; uma
    /// linha mais nova sem alerta e a prova de que o total voltou a variar normalmente). O alerta
    /// continua na tabela como historico.
    static func recentAuditAlerts(_ database: OpaquePointer, now: Date = Date()) throws -> [String] {
        guard try tableExists(database, "usage_audit_alerts") else { return [] }
        let statement = try prepare(
            database, """
            SELECT detail FROM usage_audit_alerts AS alert
            WHERE at>=? AND NOT EXISTS(
              SELECT 1 FROM usage_audit AS later WHERE later.tool=alert.tool AND later.at>alert.at)
            ORDER BY seq
            """)
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_double(statement, 1, now.timeIntervalSince1970 - auditAlertWindow)
        var alerts: [String] = []
        while true {
            let result = sqlite3_step(statement)
            if result == SQLITE_DONE { return alerts }
            guard result == SQLITE_ROW else { throw databaseError(database) }
            if let detail = text(statement, 0) { alerts.append(detail) }
        }
    }
}
