import Foundation
import Testing
@testable import TokenGraphCore

/// Procura de ferramentas com intervalo nos Ajustes (dia, semanas, meses): entre uma procura e outra o app
/// usa a ultima salva e nao varre o Mac de novo; "a cada abertura" (0) mantem o comportamento antigo.
struct ToolDetectionScheduleTests {
    @Test func intervaloInvalidoOuAusenteVoltaParaCadaAbertura() throws {
        var ajustes = AppSettings()
        #expect(ajustes.toolDetectionDays == 0)
        ajustes.toolDetectionDays = 7
        let lido = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(ajustes))
        #expect(lido.toolDetectionDays == 7)
        ajustes.toolDetectionDays = 5
        #expect(ajustes.toolDetectionDays == 0)
    }

    @Test @MainActor func vencimentoSegueOIntervaloEscolhido() {
        var ajustes = AppSettings()
        ajustes.toolDetectionDays = 7
        let store = UsageStore(settings: ajustes, installedTools: [])
        let agora = Date()
        #expect(store.isToolDetectionDue(now: agora))  // nunca procurou
        store.lastToolDetection = agora.addingTimeInterval(-2 * 86_400)
        #expect(!store.isToolDetectionDue(now: agora))
        store.lastToolDetection = agora.addingTimeInterval(-8 * 86_400)
        #expect(store.isToolDetectionDue(now: agora))
        store.lastToolDetection = agora.addingTimeInterval(3_600)  // relogio voltou
        #expect(store.isToolDetectionDue(now: agora))
        store.settings.toolDetectionDays = 0
        store.lastToolDetection = agora
        #expect(store.isToolDetectionDue(now: agora))
    }

    @Test @MainActor func aberturaDentroDoPrazoUsaAProcuraSalvaSemVarrer() async throws {
        let pasta = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: pasta, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: pasta) }
        let arquivo = pasta.appendingPathComponent("deteccao.json")

        var ajustes = AppSettings()
        ajustes.toolDetectionDays = 7
        let primeira = UsageStore(settings: ajustes, installedTools: [])
        primeira.toolDetectionURL = arquivo
        await primeira.refreshToolDetection {
            [ToolDetection(tool: .agy, dataPaths: [], programPaths: ["/fixture/bin/agy"])]
        }
        #expect(FileManager.default.fileExists(atPath: arquivo.path))

        let varreduras = Contador()
        let segunda = UsageStore(settings: ajustes, installedTools: [])
        segunda.toolDetectionURL = arquivo
        segunda.detectionScan = { varreduras.somar(); return [] }
        await segunda.refreshToolDetectionIfDue(now: Date().addingTimeInterval(86_400))
        #expect(varreduras.valor == 0)
        #expect(segunda.isToolInstalled(.agy))

        await segunda.refreshToolDetectionIfDue(now: Date().addingTimeInterval(8 * 86_400))
        #expect(varreduras.valor == 1)
        #expect(!segunda.isToolInstalled(.agy))
    }
}

private final class Contador: @unchecked Sendable {
    private let trava = NSLock()
    private var total = 0
    var valor: Int { trava.withLock { total } }
    func somar() { trava.withLock { total += 1 } }
}
