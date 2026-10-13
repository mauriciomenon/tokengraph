import Foundation
import SQLite3

/// Alertas da auditoria que ainda pedem atencao. A regra de "em aberto" nao pode esconder perda:
///   - queda (menos eventos ou menos tokens que a gravacao anterior): continua aberta ate o total voltar ao
///     que era antes da queda; crescimento parcial depois dela nao a resolve;
///   - salto: a gravacao seguinte da ferramenta (o total so e gravado na auditoria quando muda) mostra que
///     o total seguiu variando e ja foi conferido por quem leu o alerta.
/// O alerta continua em `usage_audit_alerts` como historico, e dentro da janela de 24 h.
extension UsageArchive {
    private struct AuditRow {
        var events: Int
        var tokens: Int
    }

    private struct OpenCandidate {
        var moment: Double
        var tool: String
        var detail: String
    }

    static func recentAuditAlerts(_ database: OpaquePointer, now: Date = Date()) throws -> [String] {
        guard try tableExists(database, "usage_audit_alerts") else { return [] }
        let acknowledged = try tableExists(database, "usage_audit_ack")
            ? "AND seq NOT IN (SELECT alert_seq FROM usage_audit_ack)" : ""
        // Alerta que o usuario marcou como conferido (`acknowledgeAuditAlerts`) nao volta a acender.
        let statement = try prepare(database, """
            SELECT at, tool, detail FROM usage_audit_alerts
            WHERE at>=? \(acknowledged) ORDER BY seq
            """)
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_double(statement, 1, now.timeIntervalSince1970 - auditAlertWindow)
        var found: [OpenCandidate] = []
        while true {
            let result = sqlite3_step(statement)
            if result == SQLITE_DONE { break }
            guard result == SQLITE_ROW else { throw databaseError(database) }
            if let tool = text(statement, 1), let detail = text(statement, 2) {
                found.append(OpenCandidate(moment: sqlite3_column_double(statement, 0), tool: tool, detail: detail))
            }
        }
        var open: [String] = []
        for alert in found where try isOpen(database, tool: alert.tool, moment: alert.moment) {
            // A hora torna distintas duas ocorrencias com o mesmo texto (nova queda do mesmo tamanho).
            open.append("\(alert.detail) (alerta de \(label(alert.moment)))")
        }
        return open
    }

    /// O usuario conferiu os alertas atuais: ficam no historico (`usage_audit_alerts`), mas deixam de acender
    /// o indicador. Alerta novo, de outra gravacao, volta a acender normalmente.
    static func acknowledgeAuditAlerts(at url: URL) throws {
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        try withDatabase(url, writing: true) { database, _ in
            guard try tableExists(database, "usage_audit_alerts") else { return }
            try execute(database, """
                CREATE TABLE IF NOT EXISTS usage_audit_ack(alert_seq INTEGER PRIMARY KEY);
                INSERT OR IGNORE INTO usage_audit_ack(alert_seq) SELECT seq FROM usage_audit_alerts;
                """)
        }
    }

    private static func isOpen(_ database: OpaquePointer, tool: String, moment: Double) throws -> Bool {
        let current = try auditRows(
            database, "SELECT events,tokens FROM usage_audit WHERE tool=?1 AND at=?2 LIMIT 1",
            tool: tool, moment: moment)
        let previous = try auditRows(
            database,
            "SELECT events,tokens FROM usage_audit WHERE tool=?1 AND at<?2 ORDER BY seq DESC LIMIT 1",
            tool: tool, moment: moment)
        let later = try auditRows(
            database, "SELECT events,tokens FROM usage_audit WHERE tool=?1 AND at>?2 ORDER BY seq",
            tool: tool, moment: moment)
        // Sem como avaliar (linha da auditoria ausente): continua aberto, nunca some por falta de dado.
        guard let now = current.first, let before = previous.first, !later.isEmpty else { return true }
        let wasDrop = now.events < before.events || now.tokens < before.tokens
        guard wasDrop else { return false }
        return !later.contains { $0.events >= before.events && $0.tokens >= before.tokens }
    }

    private static func auditRows(
        _ database: OpaquePointer, _ sql: String, tool: String, moment: Double
    ) throws -> [AuditRow] {
        let statement = try prepare(database, sql)
        defer { sqlite3_finalize(statement) }
        bindText(statement, 1, tool)
        sqlite3_bind_double(statement, 2, moment)
        var rows: [AuditRow] = []
        while true {
            let result = sqlite3_step(statement)
            if result == SQLITE_DONE { return rows }
            guard result == SQLITE_ROW else { throw databaseError(database) }
            rows.append(AuditRow(
                events: Int(sqlite3_column_int64(statement, 0)), tokens: Int(sqlite3_column_int64(statement, 1))))
        }
    }

    private static func label(_ moment: Double) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "pt_BR")
        formatter.dateFormat = "dd/MM HH:mm"
        return formatter.string(from: Date(timeIntervalSince1970: moment))
    }
}
