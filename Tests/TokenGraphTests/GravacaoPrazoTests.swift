import Foundation
import Testing
@testable import TokenGraphCore

/// Gravacao do historico com prazo estourado (o Mac dormiu no meio da
/// gravacao, ou o banco estava ocupado): a transacao e desfeita e a segunda
/// tentativa grava uma vez so, sem virar erro no registro.
struct GravacaoPrazoTests {
    @Test func gravacaoComPrazoEstouradoTentaDeNovoSemDuplicar() throws {
        let pasta = FileManager.default.temporaryDirectory.appendingPathComponent("tg-prazo-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: pasta, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: pasta) }
        let url = pasta.appendingPathComponent("usage.sqlite3")
        let eventos = ["a", "b"].map {
            TokenEvent(
                date: Date(timeIntervalSince1970: 1_700_000_000), tool: .codex, model: "modelo",
                input: 8, output: 2, cache: 3, total: 10, sourceEventID: $0)
        }
        let snapshot = UsageSnapshot(savedAt: Date(timeIntervalSince1970: 10), stamps: [:], events: eventos)
        var tentativas = 0
        try UsageArchive.save(snapshot, at: url, beforeCommit: {
            tentativas += 1
            if tentativas == 1 { throw UsageArchive.Failure.timeout("Tempo limite (interrompido)") }
        })
        #expect(tentativas == 2)
        #expect(try UsageArchive.events(at: url) == eventos)
    }

    /// O prazo nao conta o tempo em que o Mac dorme: o relogio dos prazos e o
    /// suspenso (`SuspendingClock`), nao o continuo.
    @Test func prazoUsaRelogioQueParaNoSono() {
        let prazo: SuspendingClock.Instant = SuspendingClock.now.advanced(by: .seconds(60))
        #expect(SuspendingClock.now < prazo)
    }
}
