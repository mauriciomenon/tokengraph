import Foundation
import SQLite3
import Testing
@testable import TokenGraphCore

struct PersistenceTests {
    private func withDatabase(_ body: (URL, OpaquePointer) throws -> Void) throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer {
            do { try FileManager.default.removeItem(at: directory) } catch { Issue.record(error) }
        }
        let url = directory.appendingPathComponent("usage.db")
        var connection: OpaquePointer?
        #expect(sqlite3_open(url.path, &connection) == SQLITE_OK)
        let database = try #require(connection)
        defer { sqlite3_close(database) }
        try body(url, database)
    }

    @Test func walCommitInvalidatesCacheWithoutChangingMainDatabase() throws {
        try withDatabase { url, database in
            #expect(
                sqlite3_exec(
                    database,
                    "PRAGMA journal_mode=WAL; PRAGMA wal_autocheckpoint=0; CREATE TABLE usage(tokens INTEGER);", nil,
                    nil, nil) == SQLITE_OK)
            let before = try #require(UsageCache.stamp(for: url))
            #expect(sqlite3_exec(database, "INSERT INTO usage VALUES(100);", nil, nil, nil) == SQLITE_OK)
            let after = try #require(UsageCache.stamp(for: url))
            #expect(before.size == after.size)
            #expect(before.mtime == after.mtime)
            #expect(before != after)
            let snapshot = UsageSnapshot(savedAt: Date(), stamps: [url.path: before], events: [])
            #expect(!UsageCache.canReuse(snapshot, stamps: [url.path: after]))
            #expect(sqlite3_exec(database, "PRAGMA wal_checkpoint(TRUNCATE);", nil, nil, nil) == SQLITE_OK)
            #expect(UsageCache.stamp(for: url) != after)
        }
    }

    @Test func backupStopsOnPersistentLockAndWorksAfterUnlock() throws {
        try withDatabase { url, database in
            #expect(
                sqlite3_exec(
                    database, "CREATE TABLE usage(tokens INTEGER); INSERT INTO usage VALUES(100); BEGIN EXCLUSIVE;",
                    nil, nil, nil) == SQLITE_OK)
            let start = ContinuousClock.now
            do {
                _ = try SQLite.onlineBackup(of: url, timeout: .milliseconds(100))
                Issue.record("Backup deveria falhar com bloqueio persistente")
            } catch SQLiteError.timeout {
                #expect(start.duration(to: .now) >= .milliseconds(100))
            }
            #expect(start.duration(to: .now) < .seconds(2))
            #expect(sqlite3_exec(database, "ROLLBACK;", nil, nil, nil) == SQLITE_OK)
            let backup = try SQLite.onlineBackup(of: url)
            defer {
                do { try FileManager.default.removeItem(at: backup.deletingLastPathComponent()) } catch {
                    Issue.record(error)
                }
            }
            #expect(try SQLite.query(backup, sql: "SELECT tokens FROM usage").first?["tokens"] == "100")
        }
    }

    @Test func settingsWriteFailureIsReportedWithoutTouchingRealSettings() throws {
        try withDatabase { url, _ in
            let destination = url.deletingLastPathComponent().appendingPathComponent("settings-test.json")
            var settings = AppSettings()
            settings.modelBarLimit = 8
            try SettingsStore.save(settings, to: destination)
            let written = try Data(contentsOf: destination)
            let restored = try JSONDecoder().decode(AppSettings.self, from: written)
            #expect(restored.modelBarLimit == 8)
            // Aviso de edicao manual como primeiro campo, ignorado na leitura.
            #expect(String(decoding: written, as: UTF8.self).hasPrefix("{\"_aviso\":\"Arquivo gravado pelo TokenGraph."))
            #expect(SettingsStore.load(from: destination) == restored)
            #expect(throws: (any Error).self) {
                try SettingsStore.save(settings, to: url.appendingPathComponent("invalid.json"))
            }
        }
    }

    @Test func cacheWriteFailureIsReportedAndOtherDestinationStillWritten() throws {
        try withDatabase { url, _ in
            let good = url.deletingLastPathComponent().appendingPathComponent("cache.json")
            let bad = url.appendingPathComponent("invalid.json")
            let snapshot = UsageSnapshot(savedAt: Date(), stamps: [:], events: [])
            #expect(throws: (any Error).self) {
                try UsageCache.save(snapshot, destinations: [bad, good])
            }
            let decoded = try #require(UsageCache.load(sources: [good]))
            #expect(decoded.version == UsageSnapshot.currentVersion)
        }
    }
}

extension PersistenceTests {
    @Test func stampDoesNotReuseURLResourceValues() throws {
        try withDatabase { url, _ in
            let file = url.deletingLastPathComponent().appendingPathComponent("session.jsonl")
            try Data("one".utf8).write(to: file)
            let enumerated = try #require(
                FileWalker.filesChecked(in: file.deletingLastPathComponent(), extensions: ["jsonl"]).first)
            _ = try enumerated.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
            let before = try #require(UsageCache.stamp(for: enumerated))
            try Data("longer content".utf8).write(to: file)
            let after = try #require(UsageCache.stamp(for: enumerated))
            #expect(before.size != after.size)
            #expect(after.size == 14)
        }
    }

    @Test func stampsSkipSourceRemovedAfterEnumeration() throws {
        try withDatabase { database, _ in
            let root = database.deletingLastPathComponent().resolvingSymlinksInPath()
            let removed = root.appendingPathComponent("removed.jsonl")
            let kept = root.appendingPathComponent("kept.jsonl")
            try Data("removed".utf8).write(to: removed)
            try Data("kept".utf8).write(to: kept)
            var reads = 0
            let stamps = try UsageCache.currentStamps(roots: { $0 == .codex ? [root] : [] }, readStamp: { file in
                reads += 1
                if file.lastPathComponent == removed.lastPathComponent {
                    try FileManager.default.removeItem(at: file)
                }
                return try UsageCache.checkedStamp(for: file)
            })
            #expect(reads == 2)
            #expect(Set(stamps.keys.map { URL(fileURLWithPath: $0).resolvingSymlinksInPath().path })
                == [kept.resolvingSymlinksInPath().path])
            #expect(stamps.values.first?.size == 4)
            #expect(UsageCache.stamp(for: removed) == nil)
        }
    }

    @Test(.enabled(if: geteuid() != 0, "Requer usuario sem privilegios de root."))
    func stampsPropagateRealPermissionFailureAfterEnumeration() throws {
        try withDatabase { database, _ in
            let root = database.deletingLastPathComponent().appendingPathComponent("restricted")
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            defer {
                do {
                    try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: root.path)
                } catch { Issue.record(error) }
            }
            let file = root.appendingPathComponent("session.jsonl")
            try Data("test".utf8).write(to: file)
            var reads = 0
            do {
                _ = try UsageCache.currentStamps(roots: { $0 == .codex ? [root] : [] }, readStamp: { source in
                    reads += 1
                    try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: root.path)
                    return try UsageCache.checkedStamp(for: source)
                })
                Issue.record("Permissao negada deve propagar erro de leitura")
            } catch {
                let failure = error as NSError
                #expect(failure.domain == NSCocoaErrorDomain)
                #expect(failure.code == CocoaError.fileReadNoPermission.rawValue)
            }
            #expect(reads == 1)
            #expect(UsageCache.stamp(for: file) == nil)
        }
    }

    @Test func stampsExcludeUnconsumedFilesAndIncludeDatabaseWAL() throws {
        try withDatabase { database, _ in
            let root = database.deletingLastPathComponent().resolvingSymlinksInPath()
            for name in [
                "session.jsonl", "settings.json", "opencode-main.db", "other.db", "state.db", "state.db-wal",
                "db.sqlite", "db.sqlite-wal"
            ] {
                try Data("test".utf8).write(to: root.appendingPathComponent(name))
            }
            // Agy: a varredura ve o INDICE de conversas do CLI do Antigravity (o
            // transcript de cada conversa fica em pasta oculta, lido direto pelo
            // caminho pelo loader dedicado).
            let agy = root.appendingPathComponent("conversation_summaries.db")
            try Data("test".utf8).write(to: agy)
            let codex = try UsageCache.currentStamps { $0 == .codex ? [root] : [] }
            #expect(
                Set(codex.keys.map { URL(fileURLWithPath: $0).resolvingSymlinksInPath().path }) == [
                    root.appendingPathComponent("session.jsonl").path
                ])
            let open = try UsageCache.currentStamps { $0 == .opencode ? [root] : [] }
            #expect(
                Set(open.keys.map { URL(fileURLWithPath: $0).resolvingSymlinksInPath().path }) == [
                    root.appendingPathComponent("opencode-main.db").path
                ])
            let hermes = try UsageCache.currentStamps { $0 == .hermes ? [root.appendingPathComponent("state.db")] : [] }
            #expect(hermes.count == 1)
            #expect(hermes.values.first?.walSize == 4)
            let zcode = try UsageCache.currentStamps { $0 == .zcode ? [root.appendingPathComponent("db.sqlite")] : [] }
            #expect(zcode.count == 1)
            #expect(zcode.values.first?.walSize == 4)
            let extra = try UsageCache.currentStamps { $0 == .agy ? [root] : [] }
            #expect(
                Set(extra.keys.map { URL(fileURLWithPath: $0).resolvingSymlinksInPath().path }) == [
                    root.appendingPathComponent("conversation_summaries.db").path
                ])
        }
    }

    @Test func qwenAndGrokStampsMatchDedicatedSources() throws {
        try withDatabase { database, _ in
            let root = database.deletingLastPathComponent().resolvingSymlinksInPath()
            let names = [
                "qwen/usage/token-usage-a.jsonl", "qwen/usage/ignored.jsonl",
                "qwen/projects/p/chats/a.jsonl", "qwen/projects/p/ignored.jsonl",
                "qwen/other/chats/a.jsonl", "qwen/settings.json",
                "grok/sessions/s/updates.jsonl", "grok/sessions/s/history.jsonl",
                "grok/memtrace/s/updates.jsonl"
            ]
            for name in names {
                let file = root.appendingPathComponent(name)
                try FileManager.default.createDirectory(
                    at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
                try Data("test".utf8).write(to: file)
            }
            let stamps = try UsageCache.currentStamps { tool in
                switch tool {
                case .qwen: [root.appendingPathComponent("qwen")]
                case .grok: [root.appendingPathComponent("grok/sessions"), root.appendingPathComponent("grok/memtrace")]
                default: []
                }
            }
            #expect(Set(stamps.keys.map { URL(fileURLWithPath: $0).resolvingSymlinksInPath().path }) == Set([
                "qwen/usage/token-usage-a.jsonl", "qwen/projects/p/chats/a.jsonl",
                "grok/sessions/s/updates.jsonl"
            ].map { root.appendingPathComponent($0).path }))
        }
    }

    @Test func binaryCachePreservesEventsMetadataAndLegacyJSON() throws {
        try withDatabase { url, _ in
            let directory = url.deletingLastPathComponent()
            let binary = directory.appendingPathComponent("cache.plist")
            let legacy = directory.appendingPathComponent("cache.json")
            let date = Date(timeIntervalSince1970: 1_700_000_000.125)
            let events = [
                TokenEvent(
                    date: date, tool: .codex, model: "modelo-\"\\\n", input: Int.max, output: 0, cache: 7,
                    total: Int.max),
                TokenEvent(date: date.addingTimeInterval(0.25), tool: .zcode, model: "", input: 1, output: 2, total: 5)
            ]
            let stamp = FileStamp(path: "session", size: 1024, mtime: 12.125, walSize: 128, walMtime: 13.25)
            let snapshot = UsageSnapshot(savedAt: date, stamps: ["session": stamp], events: events,
                failedTools: ["cursor"],
                statuses: [ToolStatus(tool: .cursor, available: false, eventCount: 0, warning: "falha")],
                                         fileRanges: ["session": 0..<1, "empty": 1..<1])
            try UsageCache.save(snapshot, destinations: [binary])
            #expect(try Data(contentsOf: binary).starts(with: Data("bplist00".utf8)))
            try JSONEncoder().encode(snapshot).write(to: legacy)
            for source in [binary, legacy] {
                let restored = try #require(UsageCache.load(sources: [source]))
                #expect(restored.events == events)
                #expect(restored.stamps == snapshot.stamps)
                #expect(restored.fileRanges == snapshot.fileRanges)
                #expect(restored.hasValidFileRanges)
                #expect(restored.failedTools == snapshot.failedTools)
                #expect(restored.statuses?.first?.warning == "falha")
                #expect(restored.savedAt == date)
            }
            try UsageCache.save(UsageSnapshot(savedAt: date, stamps: [:], events: []), destinations: [binary])
            #expect(UsageCache.load(sources: [binary, legacy])?.events.isEmpty == true)
        }
    }

    @Test func invalidBinaryFallsBackToLegacyWithoutOverwritingIt() throws {
        try withDatabase { url, _ in
            let binary = url.deletingLastPathComponent().appendingPathComponent("cache.plist")
            let legacy = url.deletingLastPathComponent().appendingPathComponent("cache.json")
            let snapshot = UsageSnapshot(savedAt: Date(), stamps: [:], events: [])
            let data = try JSONEncoder().encode(snapshot)
            try data.write(to: legacy)
            try Data("bplist00truncated".utf8).write(to: binary)
            #expect(UsageCache.load(sources: [binary, legacy])?.savedAt == snapshot.savedAt)
            #expect(try Data(contentsOf: legacy) == data)
            #expect(UsageCache.load(sources: [binary]) == nil)
        }
    }

    /// settings.json invalido nao pode virar reset silencioso: o codigo REAL de
    /// carga copia o arquivo para `settings.corrupt-<carimbo>.json` antes de
    /// seguir com os padroes.
    @Test func settingsCorrompidoEhPreservadoAntesDoResetPadrao() throws {
        let pasta = FileManager.default.temporaryDirectory
            .appendingPathComponent("tg-settings-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: pasta, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: pasta) }
        let arquivo = pasta.appendingPathComponent("settings.json")
        // JSON ESTRUTURALMENTE invalido (o caso que gera copia de seguranca); um
        // enum desconhecido nao invalida mais o arquivo inteiro (o decode ficou
        // tolerante campo a campo, coberto em outro teste).
        let invalido = Data("{ isto nao e json".utf8)
        try invalido.write(to: arquivo)

        let settings = SettingsStore.load(from: arquivo)
        // Voltou aos padroes...
        #expect(settings.theme == AppSettings().theme)
        // ...e o arquivo invalido foi guardado com carimbo, sem sobrescrever.
        let copias = try FileManager.default.contentsOfDirectory(atPath: pasta.path)
            .filter { $0.hasPrefix("settings.corrupt-") }
        #expect(copias.count == 1)
        let copia = pasta.appendingPathComponent(try #require(copias.first))
        #expect(try Data(contentsOf: copia) == invalido)
    }

    /// Enum desconhecido NAO pode derrubar o arquivo inteiro: o campo cai no
    /// padrao e o resto das preferencias continua valendo.
    @Test func valorDesconhecidoNaoResetaAsOutrasPreferencias() throws {
        let pasta = FileManager.default.temporaryDirectory
            .appendingPathComponent("tg-settings-tol-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: pasta, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: pasta) }
        let arquivo = pasta.appendingPathComponent("settings.json")
        let json = #"{"theme":"tema-que-nao-existe","toolVisibleCount":9,"modelBarLimit":7,"heatmapHoverTop":5}"#
        try Data(json.utf8).write(to: arquivo)
        let settings = SettingsStore.load(from: arquivo)
        #expect(settings.theme == AppSettings().theme)
        #expect(settings.toolVisibleCount == 9)
        #expect(settings.modelBarLimit == 7)
        #expect(settings.heatmapHoverTop == 5)
        // Sem copia de corrupcao: o arquivo e valido, so tem valor fora do catalogo.
        let copias = try FileManager.default.contentsOfDirectory(atPath: pasta.path)
            .filter { $0.hasPrefix("settings.corrupt-") }
        #expect(copias.isEmpty)
    }
}
