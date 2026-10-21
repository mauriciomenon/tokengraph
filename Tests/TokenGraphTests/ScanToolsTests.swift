import Foundation
import Testing
@testable import TokenGraphCore

struct ScanToolsTests {
    @Test @MainActor func scanForToolsRodaDeteccaoEmRecargaLeve() async {
        // O item de menu Procurar ferramentas instaladas chama scanForTools:
        // precisa varrer instalacoes mesmo em recarga leve por stamps.
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        var injected = UsageRefreshIO()
        injected.loadCache = { nil }
        injected.stamps = { _ in .empty }
        injected.save = { _ in }
        injected.size = { 0 }
        injected.load = { tool, _, _, _, _ in
            UsageLoadResult(
                events: [],
                status: ToolStatus(tool: tool, available: false, eventCount: 0),
                fileRanges: [:]
            )
        }
        store.refreshIO = injected
        store.detectionScan = { [
            ToolDetection(tool: .dsh, dataPaths: ["/fixture/.dsh"], programPaths: ["/fixture/bin/dsh"]),
            ToolDetection(tool: .qcoder, dataPaths: ["/fixture/.qoder"], programPaths: [])
        ] }
        store.unsupportedScan = { [] }
        await store.refreshFromDisk(force: false)
        #expect(store.toolDetections.count == 2)
        #expect(store.isToolInstalled(.dsh))
        #expect(store.diskTools.contains(.qcoder))

        // Recarga leve sem mudanca nao re-varre; scanForTools varre de novo.
        await store.refreshFromDisk(force: false)
        #expect(store.toolDetections.count == 2)
        store.detectionScan = { [] }
        await store.scanForTools()
        #expect(store.toolDetections.isEmpty)
        #expect(!store.isToolInstalled(.dsh))
    }

    /// Cada janela roda seu laco de atualizacao automatica no mesmo store: no mesmo
    /// intervalo so a primeira chamada recarrega; passado o intervalo, recarrega de novo.
    @Test @MainActor func atualizacaoAutomaticaDeVariasJanelasRecarregaUmaVezPorIntervalo() async {
        var settings = AppSettings()
        settings.autoRefreshMinutes = 60
        let store = UsageStore(settings: settings, installedTools: [])
        let contador = Contador()
        var injected = UsageRefreshIO()
        injected.loadCache = { nil }
        injected.stamps = { _ in .empty }
        injected.save = { _ in }
        injected.size = { 0 }
        injected.load = { tool, _, _, _, _ in
            UsageLoadResult(
                events: [], status: ToolStatus(tool: tool, available: false, eventCount: 0), fileRanges: [:])
        }
        injected.beforeRun = { await contador.somar() }
        store.refreshIO = injected
        store.detectionScan = { [] }
        store.unsupportedScan = { [] }
        let agora = Date()
        await store.runAutoRefresh(now: agora)
        await store.runAutoRefresh(now: agora.addingTimeInterval(5 * 60))
        #expect(await contador.valor == 1)
        await store.runAutoRefresh(now: agora.addingTimeInterval(60 * 60))
        #expect(await contador.valor == 2)
        // Relogio atrasado pelo usuario: nao pode suprimir a recarga ate o relogio alcancar.
        await store.runAutoRefresh(now: agora.addingTimeInterval(-3 * 3600))
        #expect(await contador.valor == 3)
    }
}

private actor Contador {
    var valor = 0
    func somar() { valor += 1 }
}
