import Foundation
import Testing
@testable import TokenGraphCore

/// Exportar todos os graficos: pasta com carimbo ISO, arquivos na ordem dos
/// paineis e destino padrao em Downloads com volta para a pasta pessoal.
struct ExportarTodosTests {
    @Test func pastaEArquivosTemNomePortavel() throws {
        var calendario = Calendar(identifier: .gregorian)
        calendario.timeZone = .current
        let componentes = DateComponents(year: 2026, month: 10, day: 21, hour: 11, minute: 22, second: 58)
        let data = try #require(calendario.date(from: componentes))
        #expect(ExportNaming.folderName(at: data) == "tokengraph-2026-10-21T112258")
        #expect(ExportNaming.panelFile(index: 3, title: "Mapa de calor") == "03-Mapa_de_calor.png")
        #expect(ExportNaming.panelFile(index: 12, title: "Skills por chamada") == "12-Skills_por_chamada.png")
    }

    @Test func destinoPadraoEDownloadsOuAPastaPessoal() throws {
        let casa = FileManager.default.temporaryDirectory.appendingPathComponent("casa-\(UUID())", isDirectory: true)
        try FileManager.default.createDirectory(at: casa, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: casa) }
        // Sem Downloads (apagada): a pasta pessoal.
        #expect(ExportNaming.defaultBase(home: casa).standardizedFileURL == casa.standardizedFileURL)
        let downloads = casa.appendingPathComponent("Downloads", isDirectory: true)
        try FileManager.default.createDirectory(at: downloads, withIntermediateDirectories: true)
        #expect(ExportNaming.defaultBase(home: casa).standardizedFileURL == downloads.standardizedFileURL)
    }
}
