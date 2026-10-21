import AppKit
import SwiftUI
import TokenGraphCore

enum ChartExport {
    /// Exporta o painel em PNG.
    ///
    /// `scheme` e o esquema em uso no app: o `ImageRenderer` nao herda o da
    /// janela, e sem fixa-lo o texto dependente de esquema (titulo, eixos,
    /// legendas) sairia na cor do tema claro sobre o fundo escuro.
    @MainActor
    static func png(
        from view: some View, name: String, theme: AppTheme,
        mode: ExportMode = .themed, scheme: ColorScheme = .light
    ) {
        let png = ExportAllCharts.png(view, tema: theme, modo: mode, esquema: scheme)
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = ExportNaming.fileName(name)
        panel.canCreateDirectories = true
        if panel.runModal() == .OK, let url = panel.url {
            do {
                guard let data = png else { throw CocoaError(.fileWriteUnknown) }
                try data.write(to: url)
            } catch {
                NSAlert(error: error).runModal()
            }
        }
    }
}
