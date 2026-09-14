import AppKit
import SwiftUI

enum ChartExport {
    @MainActor
    static func png(from view: some View, name: String) {
        let renderer = ImageRenderer(
            content: view.frame(width: 1280).padding(24).background(Color.black.opacity(0.001)))
        renderer.scale = 2
        guard let image = renderer.nsImage else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = "\(name).png"
        panel.canCreateDirectories = true
        if panel.runModal() == .OK, let url = panel.url {
            guard let tiff = image.tiffRepresentation, let bitmap = NSBitmapImageRep(data: tiff),
                let data = bitmap.representation(using: .png, properties: [:])
            else {
                return
            }
            try? data.write(to: url)
        }
    }
}
