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
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = ExportNaming.fileName(name)
        panel.canCreateDirectories = true
        if panel.runModal() == .OK, let url = panel.url {
            do {
                // Desenha so depois do OK: cancelar o dialogo nao paga o render.
                guard let data = ExportAllCharts.png(view, tema: theme, modo: mode, esquema: scheme) else {
                    throw CocoaError(.fileWriteUnknown)
                }
                try data.write(to: url)
            } catch {
                NSAlert(error: error).runModal()
            }
        }
    }
}
