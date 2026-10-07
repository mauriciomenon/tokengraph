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
        let resolvido = ExportCanvas.scheme(theme: theme, current: scheme)
        let conteudo =
            view
            .frame(width: ExportCanvas.width - ExportCanvas.padding * 2)
            .padding(ExportCanvas.padding)
            .background(ExportCanvas.background(theme: theme, mode: mode) ?? Color.clear)
            .environment(\.colorScheme, resolvido)
        let renderer = ImageRenderer(content: conteudo)
        renderer.scale = 2
        renderer.isOpaque = mode == .themed
        guard let image = renderer.nsImage else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = ExportNaming.fileName(name)
        panel.canCreateDirectories = true
        if panel.runModal() == .OK, let url = panel.url {
            do {
                guard let tiff = image.tiffRepresentation, let bitmap = NSBitmapImageRep(data: tiff),
                    let data = bitmap.representation(using: .png, properties: [:])
                else {
                    throw CocoaError(.fileWriteUnknown)
                }
                try data.write(to: url)
            } catch {
                NSAlert(error: error).runModal()
            }
        }
    }
}
