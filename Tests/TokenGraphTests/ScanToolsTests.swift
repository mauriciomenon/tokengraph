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
}
