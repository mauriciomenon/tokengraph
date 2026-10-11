import Darwin
import Foundation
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
        try withDatabase(url, writing: true, timeout: timeout) { database, deadline in
            try execute(database, "BEGIN IMMEDIATE")
            var committed = false
            defer { if !committed { rollback(database) } }
            let writer = try UsageArchiveWriter(
                database: database, deadline: deadline, snapshot: snapshot, options: options)
            try writer.prepareStatements()
            try writer.reuseArchivedSpans()
            AppLog.cache.notice("""
                Gravacao: \(writer.reused.count, privacy: .public) de \(snapshot.events.count, privacy: .public) \
                eventos reaproveitados; \(snapshot.archivedSpans.count, privacy: .public) trechos oferecidos
                """)
            try writer.appendEvents()
            try writer.retireUnverifiedCursorRows()
            try writer.retireLegacyEvents()
            try writer.retireReplayedRecords()
            try writer.replaceSourceIdentities()
            try writer.replaceLegacyFingerprints()
            if writer.modernRepresentation { try reconcileLegacyScopes(database) }
            try writer.updateDescriptor()
            try writer.validateTotals()
            try writer.recordLegacyImport()
            _ = try annotateModelResolutions(database, deadline: deadline)
            try beforeCommit?()
            try Task.checkCancellation()
            try execute(database, "COMMIT")
            committed = true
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
