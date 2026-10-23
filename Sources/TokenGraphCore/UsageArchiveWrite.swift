import Darwin
import Foundation
import os
import SQLite3

extension UsageArchive {
    static func enrichUnknown(
        _ database: OpaquePointer, statement: OpaquePointer, event: TokenEvent,
        identity: UsageArchiveWriter.EventIdentity, encoder: JSONEncoder
    ) throws {
        reset(statement)
        bindText(statement, 1, event.provider)
        bindText(statement, 2, event.qualifiedModel)
        if let fallback = event.modelFallback {
            sqlite3_bind_int(statement, 3, fallback ? 1 : 0)
        } else {
            sqlite3_bind_null(statement, 3)
        }
        let metadata = try event.metadata.map { try jsonString($0, encoder: encoder) }
        for index in 4...10 { bindText(statement, Int32(index), metadata) }
        bindText(statement, 11, identity.key)
        bindText(statement, 12, identity.fingerprint)
        try stepValidatedEvent(database, statement, decoder: JSONDecoder())
    }

    static func save(
        _ snapshot: UsageSnapshot, at url: URL, beforeCommit: (() throws -> Void)? = nil,
        legacyImport: (String, FileStamp)? = nil, retiredLegacyScopes: Set<String> = [],
        unverifiedLegacyScopes: Set<String> = [], legacyWarning: String? = nil,
        unverifiedLegacyFingerprints: Set<String> = [], legacyContent: Data? = nil, legacyReplay: Bool = false
    ) throws {
        try Task.checkCancellation()
        guard legacyImport != nil || (legacyContent == nil && !legacyReplay) else {
            throw Failure.sqlite("Conteudo legado sem identidade de origem")
        }
        guard legacyContent.map({ $0.count <= Int(Int32.max) }) ?? true else {
            throw Failure.sqlite("Cache legado excede limite de armazenamento SQLite")
        }
        let options = WriteOptions(
            legacyImport: legacyImport, retiredLegacyScopes: retiredLegacyScopes,
            unverifiedLegacyScopes: unverifiedLegacyScopes, legacyWarning: legacyWarning,
            unverifiedLegacyFingerprints: unverifiedLegacyFingerprints, legacyContent: legacyContent,
            legacyReplay: legacyReplay)
        // 60 s mais 1 ms por evento: a regravacao completa do historico Codex
        // (~250 mil eventos) estourava o prazo fixo e nunca era gravada.
        let timeout = Duration.seconds(60) + .milliseconds(snapshot.events.count)
        // Prazo estourado vira segunda tentativa: a transacao abaixo e desfeita
        // inteira quando falha, entao repetir nao duplica nada. Cancelamento nao repete.
        try UsageLoaders.withTimeoutRetry("Historico (gravacao)") {
            try writeSnapshot(snapshot, at: url, timeout: timeout, options: options, beforeCommit: beforeCommit)
        }
    }

    /// Identidade do banco logo apos a ultima gravacao deste processo, por caminho (`contentIdentity`
    /// muda a cada gravacao, pelo `savedAt`). O cache do Claude confirma contra ela.
    static let writtenIdentities = OSAllocatedUnfairLock<[String: UInt64]>(initialState: [:])

    static func writtenIdentity(at url: URL) -> UInt64? { writtenIdentities.withLock { $0[url.path] } }

    private static func writeSnapshot(
        _ snapshot: UsageSnapshot, at url: URL, timeout: Duration, options: WriteOptions,
        beforeCommit: (() throws -> Void)?
    ) throws {
        try withDatabase(url, writing: true, timeout: timeout) { database, deadline in
            let clock = SuspendingClock()
            var mark = clock.now
            var phases: [String] = []
            func lap(_ name: String) {
                let parts = mark.duration(to: clock.now).components
                phases.append("\(name) \(String(format: "%.1f", Double(parts.seconds) + Double(parts.attoseconds) / 1e18))")
                mark = clock.now
            }
            try execute(database, "BEGIN IMMEDIATE")
            var committed = false
            defer { if !committed { rollback(database) } }
            // Sob o lock compartilhado (troca e recuperacao pedem exclusivo) e com a gravacao reservada:
            // ninguem troca o arquivo nem grava entre esta conferencia e o commit.
            if let expected = snapshot.expectedArchive, contentIdentity(at: url) != expected {
                AppLog.cache.notice("Banco trocado durante a recarga; gravacao descartada")
                throw CancellationError()
            }
            let writer = try UsageArchiveWriter(
                database: database, deadline: deadline, snapshot: snapshot, options: options)
            try writer.prepareStatements()
            lap("preparar")
            try writer.reuseArchivedSpans()
            lap("reaproveitar")
            AppLog.cache.notice("""
                Gravacao: \(writer.reused.count, privacy: .public) de \(snapshot.events.count, privacy: .public) \
                eventos reaproveitados; \(snapshot.archivedSpans.count, privacy: .public) trechos oferecidos
                """)
            try writer.appendEvents()
            lap("eventos")
            try writer.retireUnverifiedCursorRows()
            try writer.retireLegacyEvents()
            try writer.retireReplayedRecords()
            lap("aposentar")
            try writer.replaceSourceIdentities()
            try writer.replaceLegacyFingerprints()
            lap("identidades")
            if writer.modernRepresentation { try reconcileLegacyScopes(database) }
            lap("escopos legados")
            try writer.updateDescriptor()
            lap("descritor")
            try writer.validateTotals()
            lap("totais")
            try writer.recordLegacyImport()
            _ = try annotateModelResolutions(database, deadline: deadline)
            _ = try annotateUsageOrigins(database, deadline: deadline)
            lap("modelos")
            // A auditoria e uma conferencia: falha nela (tabela danificada) nao pode impedir a gravacao do
            // historico. Cancelamento e prazo seguem como erro da gravacao.
            var anomalies: [String] = []
            try execute(database, "SAVEPOINT auditoria")
            do {
                anomalies = try recordAudit(database)
                try execute(database, "RELEASE auditoria")
            } catch let failure as Failure {
                try execute(database, "ROLLBACK TO auditoria")
                try execute(database, "RELEASE auditoria")
                if case .timeout = failure { throw failure }
                AppLog.cache.error("Auditoria nao gravada: \(failure.localizedDescription, privacy: .public)")
            }
            lap("auditoria")
            try beforeCommit?()
            try Task.checkCancellation()
            try execute(database, "COMMIT")
            committed = true
            // Ainda sob o lock compartilhado: ninguem trocou o arquivo entre o commit e esta leitura.
            let written = contentIdentity(at: url)
            writtenIdentities.withLock { $0[url.path] = written }
            lap("commit")
            for message in anomalies { AppLog.cache.error("Auditoria: \(message, privacy: .public)") }
            AppLog.cache.notice("Gravacao fases (s): \(phases.joined(separator: ", "), privacy: .public)")
        }
    }

    struct WriteOptions {
        let legacyImport: (String, FileStamp)?
        let retiredLegacyScopes: Set<String>
        let unverifiedLegacyScopes: Set<String>
        let legacyWarning: String?
        let unverifiedLegacyFingerprints: Set<String>
        let legacyContent: Data?
        let legacyReplay: Bool
    }
}
