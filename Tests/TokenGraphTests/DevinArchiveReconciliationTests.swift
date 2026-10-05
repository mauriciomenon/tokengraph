import Foundation
import SQLite3
import Testing
@testable import TokenGraphCore

struct DevinArchiveReconciliationTests {
    @Test(arguments: [10.0, 100.0])
    func copiasHistoricasDeclaradasViramUmaChamadaEmSeisPassadas(currentDate: Double) throws {
        try LegacyCacheFailureTests().fixture { _, archive, _ in
            let historical = [event(at: 10), event(at: 10), event(at: 20), event(at: 20)]
            try save(historical, at: archive, stage: 1)
            #expect(try SQLite.query(archive, sql: "SELECT event_key FROM usage_events").count == 4)
            var canonical = event(at: currentDate, id: "s:message:m")
            canonical.metadata?.supersededLegacyFingerprints = try Array(Set(historical.map {
                try UsageIdentity.fingerprint($0)
            }))
            for stage in 2...7 {
                try save([canonical], at: archive, stage: stage)
                #expect(try UsageArchive.events(at: archive) == [canonical])
                #expect(try SQLite.query(archive, sql: "SELECT event_key FROM usage_events").count == 5)
                let retired = try SQLite.query(archive,
                    sql: "SELECT superseded_by FROM usage_events WHERE source_event_id IS NULL")
                #expect(retired.count == 4)
                #expect(retired.allSatisfy { $0["superseded_by"] == "devin:id:s:message:m" })
                #expect(try SQLite.query(archive, sql: "PRAGMA integrity_check").first?["integrity_check"] == "ok")
            }
        }
    }

    @Test(arguments: ["path", "session", "request", "unknown-request", "unknown-path",
                      "unknown-session", "thread", "turn", "target-request"])
    func copiaSemProvaCompletaOuComConflitoPermanece(field: String) throws {
        try LegacyCacheFailureTests().fixture { _, archive, _ in
            let valid = event(at: 10)
            var preserved = valid
            var canonical = event(at: 100, id: "s:message:m")
            switch field {
            case "path": preserved.metadata?.sourcePath = "/fixture/other.db"
            case "session": preserved.metadata?.sessionID = "other"
            case "request": preserved.metadata?.requestID = "other"
            case "unknown-request": preserved.metadata?.requestID = nil
            case "unknown-path": preserved.metadata?.sourcePath = nil
            case "unknown-session": preserved.metadata?.sessionID = nil
            case "thread": preserved.metadata?.threadID = "other"
            case "turn": preserved.metadata?.turnID = "other"
            default: canonical.metadata?.requestID = nil
            }
            try save([valid, preserved], at: archive, stage: 1)
            canonical.metadata?.supersededLegacyFingerprints = [try UsageIdentity.fingerprint(valid)]
            for stage in 2...7 {
                try save([canonical], at: archive, stage: stage)
                let visible = try UsageArchive.events(at: archive)
                #expect(visible.contains(canonical) && visible.contains(preserved))
                #expect(visible.count == (field == "target-request" ? 3 : 2))
                #expect(try SQLite.query(archive, sql: "SELECT event_key FROM usage_events").count == 3)
            }
        }
    }

    @Test func anonimoAtualFicaProtegidoMesmoComFingerprintDeclarado() throws {
        try LegacyCacheFailureTests().fixture { _, archive, _ in
            let anonymous = event(at: 10)
            try save([anonymous, anonymous], at: archive, stage: 1)
            var canonical = event(at: 100, id: "s:message:m")
            canonical.metadata?.supersededLegacyFingerprints = [try UsageIdentity.fingerprint(anonymous)]
            for stage in 2...7 {
                try save([canonical, anonymous], at: archive, stage: stage)
                let visible = try UsageArchive.events(at: archive)
                #expect(visible.count == 2 && visible.contains(anonymous) && visible.contains(canonical))
                #expect(try SQLite.query(archive, sql: "SELECT event_key FROM usage_events").count == 3)
                #expect(try UsageArchive.load(at: archive)?.events.count == 2)
            }
        }
    }

    @Test(arguments: ["devin", "zcode", "session-with-message"])
    func identidadesNaoCanonicasMantemReconciliacaoUmAUm(scenario: String) throws {
        try LegacyCacheFailureTests().fixture { _, archive, _ in
            var anonymous = event(at: 10)
            var target = event(at: 100, id: scenario == "devin" ? "s:42" : "s:message:m")
            if scenario == "zcode" {
                anonymous.tool = .zcode
                target.tool = .zcode
            } else if scenario == "session-with-message" {
                anonymous.metadata?.sessionID = "s:message:m"
                target.metadata?.sessionID = "s:message:m"
                target.sourceEventID = "s:message:m:42"
            }
            try save([anonymous, anonymous], at: archive, stage: 1)
            target.metadata?.supersededLegacyFingerprints = [try UsageIdentity.fingerprint(anonymous)]
            for stage in 2...7 {
                try save([target], at: archive, stage: stage)
                let visible = try UsageArchive.events(at: archive)
                #expect(visible.count == 2 && visible.contains(anonymous) && visible.contains(target))
                #expect(try SQLite.query(archive, sql: "SELECT event_key FROM usage_events").count == 3)
            }
        }
    }

    @Test func aliasNodeEMensagemNaoFormamCiclo() throws {
        try LegacyCacheFailureTests().fixture { _, archive, _ in
            var node = event(at: 10, id: "s:42")
            var canonical = event(at: 100, id: "s:message:m")
            canonical.metadata?.supersededSourceEventIDs = ["s:42"]
            try save([node], at: archive, stage: 1)
            for stage in 2...7 {
                let current: TokenEvent
                if stage.isMultiple(of: 2) {
                    current = canonical
                } else {
                    node.metadata?.supersededSourceEventIDs = ["s:message:m"]
                    current = node
                }
                try save([current], at: archive, stage: stage)
                #expect(try UsageArchive.events(at: archive) == [current])
                #expect(try SQLite.query(archive, sql: "SELECT event_key FROM usage_events").count == 2)
                #expect(try SQLite.query(archive, sql: "PRAGMA integrity_check").first?["integrity_check"] == "ok")
            }
        }
    }

    @Test func indiceDeOrigemAtualizaSchemaDoisEConsultaRequestSemVarreduraAmpla() throws {
        try LegacyCacheFailureTests().fixture { _, archive, _ in
            try save([event(at: 10)], at: archive, stage: 1)
            try UsageArchive.withDatabase(archive, writing: true) { database, _ in
                try UsageArchive.execute(database, "DROP INDEX usage_devin_scope")
                try UsageArchive.prepareSchema(database, version: 2)
                try UsageArchive.prepareSchema(database, version: 2)
                try UsageArchive.execute(database,
                    "CREATE TEMP TABLE current_keys(event_key TEXT PRIMARY KEY,reconciled_residual INTEGER NOT NULL)")
                let plan = try UsageArchive.prepare(database, "EXPLAIN QUERY PLAN " + UsageArchiveWriter.devinCopiesSQL)
                defer { sqlite3_finalize(plan) }
                var details: [String] = []
                while true {
                    let step = sqlite3_step(plan)
                    if step == SQLITE_DONE { break }
                    guard step == SQLITE_ROW else { throw UsageArchive.databaseError(database) }
                    if let detail = UsageArchive.text(plan, 3) { details.append(detail) }
                }
                #expect(details.contains {
                    $0.contains("SEARCH old USING INDEX usage_devin_scope")
                        && $0.components(separatedBy: "<expr>=?").count == 4
                })
            }
            #expect(try SQLite.query(archive, sql: "PRAGMA user_version").first?["user_version"] == "2")
            #expect(try UsageArchive.events(at: archive).count == 1)
        }
    }

    private func event(at seconds: Double, id: String? = nil) -> TokenEvent {
        var metadata = UsageMetadata()
        metadata.sessionID = "s"
        metadata.requestID = "r"
        metadata.sourcePath = "/fixture/sessions.db"
        metadata.threadID = "thread"
        metadata.turnID = "turn"
        return TokenEvent(date: Date(timeIntervalSince1970: seconds), tool: .devin, model: "modelo",
                          input: 10, output: 7, total: 17, sourceEventID: id, metadata: metadata)
    }

    private func save(_ events: [TokenEvent], at archive: URL, stage: Int) throws {
        try UsageArchive.save(UsageSnapshot(savedAt: Date(timeIntervalSince1970: Double(stage)),
                                           stamps: [:], events: events), at: archive)
    }
}
