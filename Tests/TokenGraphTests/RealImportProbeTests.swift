import Foundation
import Testing
@testable import TokenGraphCore

/// Sonda opt-in (TG_REAL_IMPORT=1): roda cada carregador real, so leitura,
/// contra as fontes do Mac e imprime eventos/TOTAL/aviso por ferramenta.
/// Serve para provar que a importacao funciona antes de recriar o banco.
@Test(.enabled(if: ProcessInfo.processInfo.environment["TG_REAL_IMPORT"] == "1"))
func realImportProbe() {
    for tool in ToolID.allCases {
        let result = UsageLoaders.load(tool)
        let total = result.events.reduce(0) { $0 + $1.total }
        print("PROBE|\(tool.rawValue)|\(result.events.count)|\(total)|\(result.status.warning ?? "-")")
    }
}
