import Foundation
import Testing
@testable import TokenGraphCore

struct DevinStampsTests {
    @Test func devinStampsInvalidamCacheAnterior() {
        // Regressao do 0.36: sessions.db ficava sem stamp (extensao db fora da
        // lista do devin) e canReuseTool comparava vazio com vazio, reusando
        // para sempre os eventos da primeira leitura bem sucedida.
        let fixture = URL(fileURLWithPath: "/fixture/devin/sessions.db")
        #expect(UsageSources.extensions(for: .devin).contains("db"))
        #expect(UsageSources.extensions(for: .devin).contains("vscdb"))
        #expect(UsageSources.accepts(fixture, tool: .devin, in: fixture))
        let vscdb = URL(fileURLWithPath: "/fixture/Devin/state.vscdb")
        #expect(UsageSources.accepts(vscdb, tool: .devin, in: vscdb))

        let sessions = ToolID.devin.sessionRoots[0]
        let stamp = FileStamp(path: sessions.path, size: 10, mtime: 1, walSize: 5, walMtime: 1)
        let snapshot = UsageSnapshot(savedAt: Date(), stamps: [:], events: [])
        #expect(!UsageCache.canReuseTool(
            .devin, snapshot: snapshot, stamps: [sessions.path: stamp], now: Date()
        ))
        #expect(UsageCache.canReuseTool(.devin, snapshot: snapshot, stamps: [:], now: Date()))
    }

    @Test func carimbosDoDevinIgnoramOsBancosDasGUIs() {
        // As GUIs so guardam estado de extensoes: mudar uma delas nao pode reler o consumo.
        let roots = UsageSources.stampRoots(for: .devin).map(\.lastPathComponent)
        #expect(roots == ["sessions.db"])
        #expect(ToolID.devin.sessionRoots.contains { $0.lastPathComponent == "state.vscdb" })
    }
}

extension DevinStampsTests {
    @Test func currentStampsColetamRaizArquivoDeBancoSemDependerDoCatalogo() throws {
        // Raiz-arquivo declarada e sempre stampavel pela extensao: um banco
        // fora do catalogo de accepts da ferramenta nao pode mais congelar o
        // cache (foi o bug do Devin em 0.30-0.35).
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("tgstamps-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let database = dir.appendingPathComponent("sessions.db")
        try Data().write(to: database)
        let stamps = try UsageCache.currentStamps(roots: { _ in [database] })
        #expect(stamps[database.path] != nil)
        #expect(stamps[database.path]?.walSize == nil)
    }
}
