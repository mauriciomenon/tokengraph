import Foundation
import Testing
@testable import TokenGraphCore

struct CursorLoaderTests {
    private let header =
        "Date,Model,Input (w/ Cache Write),Input (w/o Cache Write),Cache Read,Output Tokens,Total Tokens"

    @Test func csvCountsCachedInputAndReportsMissingTokens() throws {
        let csv =
            header
            + "\n2026-09-06T10:00:00Z,auto,10,20,30,4,64"
            + "\n2026-09-06T11:00:00Z,auto,,,,,\n2026-09-06T12:00:00Z,auto,0,0,0,0,0"
        let export = try CursorLoader.parseCSV(csv)
        #expect(export.events.count == 1)
        #expect(export.events.first?.input == 60)
        #expect(export.events.first?.total == 64)
        #expect(export.missingTokens == 1)
        #expect(export.detail != nil)
    }

    @Test func csvSupportsEscapedQuotesMultilineAndCRLF() throws {
        let csv = header + "\r\n2026-09-06T10:00:00Z,\"modelo \"\"A\"\"\nB\",10,20,30,4,64\r\n"
        let export = try CursorLoader.parseCSV(csv)
        // O campo com quebra de linha e lido como UMA linha do CSV (um evento); como nome de modelo ele e
        // descartado pelo filtro de `TokenEvent` (modelo nao tem quebra de linha).
        #expect(export.events.count == 1)
        #expect(export.events.first?.model.isEmpty == true)
        let aspas = header + "\r\n2026-09-06T10:00:00Z,\"modelo \"\"A\"\" B\",10,20,30,4,64\r\n"
        #expect(try CursorLoader.parseCSV(aspas).events.first?.model == "modelo \"A\" B")
    }

    @Test func csvAcceptsBOMBeforeQuotedHeader() throws {
        let csv = "\u{feff}\"Date\",Model,Tokens\r\n2026-09-06T10:00:00Z,auto,10"
        #expect(try CursorLoader.parseCSV(csv).events.first?.total == 10)
    }

    @Test func oldCacheIsReadableForFailureRecoveryButCannotBeReused() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("tg-cache-\(UUID().uuidString).json")
        defer {
            do { try FileManager.default.removeItem(at: url) } catch { Issue.record(error) }
        }
        let now = Date()
        var snapshot = UsageSnapshot(savedAt: now, stamps: [:], events: [
            TokenEvent(date: now, tool: .cursor, input: 10, output: 0, total: 10)
        ])
        snapshot.version = 4
        try JSONEncoder().encode(snapshot).write(to: url)
        let restored = try #require(UsageCache.load(sources: [url]))
        #expect(restored.events == snapshot.events)
        #expect(!UsageCache.canReuse(restored, stamps: [:]))
        #expect(!UsageCache.canReuseTool(.codex, snapshot: restored, stamps: [:], now: now))
        // Snapshot de versao antiga: nao e reutilizado, mas o conteudo volta
        // intacto do disco. A ferramenta marcada como falha viaja no arquivo e
        // bloqueia a reutilizacao do cache dela (a preservacao dos eventos mora
        // no RefreshState).
        var comFalha = snapshot
        comFalha.failedTools = ["cursor"]
        try JSONEncoder().encode(comFalha).write(to: url)
        let recuperado = try #require(UsageCache.load(sources: [url]))
        #expect(recuperado.failedTools == ["cursor"], "a marca de falha nao sobreviveu ao arquivo")

        // Com a versao ATUAL, o que barra a reutilizacao e a ferramenta marcada
        // como falha: sem isso o cache de uma leitura falha seria aceito.
        var atual = snapshot
        atual.version = UsageSnapshot.currentVersion
        atual.failedTools = ["codex"]
        #expect(!UsageCache.canReuseTool(.codex, snapshot: atual, stamps: [:], now: now))
    }

    @Test func invalidResponsesNeverBecomeSuccessfulEmptyExports() throws {
        let url = URL(string: "https://cursor.com/export")!
        for mime in ["text/html", "application/json"] {
            let response = HTTPURLResponse(
                url: url, statusCode: 200, httpVersion: nil, headerFields: ["Content-Type": mime])
            #expect(throws: (any Error).self) {
                try CursorLoader.validatedExport(data: Data("<html>login</html>".utf8), response: response)
            }
        }
        for csv in [
            "", "<html>login</html>", "error,message\nexpired,login",
            header + "\ninvalid,auto,0,1,0,0,1",
            header + "\n2026-09-06T10:00:00Z,\"incomplete",
            header + "\n2026-09-06T10:00:00Z,auto,5,0,0,0,1"
        ] {
            #expect(throws: (any Error).self) { try CursorLoader.parseCSV(csv) }
        }
        #expect(try CursorLoader.parseCSV(header).events.isEmpty)
    }

    @Test func summaryRejectsOverflowAndKeepsSourceDiscrepancyVisible() throws {
        let now = Date()
        let huge = TokenEvent(date: now, tool: .cursor, input: Int.max, output: 0, total: Int.max)
        #expect(throws: (any Error).self) { try UsageLoaders.summarize(.cursor, events: [huge, huge]) }
        let unclassified = TokenEvent(date: now, tool: .cursor, input: 1, output: 2, total: 4)
        let summary = try UsageLoaders.summarize(.cursor, events: [unclassified], detail: "Fonte parcial")
        #expect(summary.total == 4)
        #expect(summary.input == 1)
        #expect(summary.output == 2)
        #expect(summary.detail?.contains("Fonte parcial") == true)
        #expect(summary.detail?.contains("1 tokens") == true)
        #expect(summary.warning == nil)
        let invalid = TokenEvent(date: now, tool: .cursor, input: -1, output: 0, total: 2)
        #expect(throws: (any Error).self) { try UsageLoaders.summarize(.cursor, events: [invalid]) }
    }

    @Test func remoteExpiryDoesNotInvalidateUnchangedLocalTool() {
        let now = Date(timeIntervalSince1970: 10000)
        let snapshot = UsageSnapshot(savedAt: now, stamps: [:], events: [], cursorSavedAt: now.addingTimeInterval(-301))
        // Recarga de fundo reaproveita o snapshot inteiro com o Cursor vencido;
        // so a ferramenta Cursor, isolada, exige o export fresco.
        #expect(UsageCache.canReuse(snapshot, stamps: [:]))
        #expect(!UsageCache.canReuseTool(.cursor, snapshot: snapshot, stamps: [:], now: now))
        #expect(UsageCache.canReuseTool(.codex, snapshot: snapshot, stamps: [:], now: now))
        var fresh = snapshot
        fresh.cursorSavedAt = now.addingTimeInterval(-10)
        #expect(UsageCache.canReuse(fresh, stamps: [:]))
        fresh.failedTools = [ToolID.cursor.rawValue]
        #expect(!UsageCache.canReuse(fresh, stamps: [:]))
        #expect(!UsageCache.canReuseTool(.cursor, snapshot: fresh, stamps: [:], now: now))
    }
}
