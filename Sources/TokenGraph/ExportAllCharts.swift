import AppKit
import SwiftUI
import TokenGraphCore

/// "Exportar todos os gráficos" (menu Gráfico): cada painel aberto vira PNG com
/// o tema atual e sem tema (transparente) e, se pedido, em todos os temas. Tudo
/// e renderizado fora da tela: o tema do PNG vai por ambiente e a janela nao muda.
@MainActor
enum ExportAllCharts {
    static func perguntarEExportar(store: UsageStore) {
        let painel = NSOpenPanel()
        painel.canChooseDirectories = true
        painel.canChooseFiles = false
        painel.canCreateDirectories = true
        painel.prompt = "Exportar"
        painel.message = "A pasta tokengraph-<data e hora> com os PNGs será criada aqui."
        painel.directoryURL = ExportNaming.defaultBase()
        let todosOsTemas = NSButton(checkboxWithTitle: "Exportar em todos os temas", target: nil, action: nil)
        painel.accessoryView = todosOsTemas
        painel.isAccessoryViewDisclosed = true
        guard painel.runModal() == .OK, let base = painel.url else { return }
        let marcado = todosOsTemas.state == .on
        Task {
            do {
                let pasta = try await exportar(store: store, base: base, todosOsTemas: marcado)
                NSWorkspace.shared.activateFileViewerSelecting([pasta])
            } catch {
                NSAlert(error: error).runModal()
            }
        }
    }

    /// Grava os PNGs numa pasta nova dentro de `base` e devolve a pasta.
    /// `presetGlobal`: periodo no lugar do global, para paineis sem periodo proprio.
    @discardableResult
    static func exportar(
        store: UsageStore, base: URL, todosOsTemas: Bool, presetGlobal: PeriodPreset? = nil, nomePasta: String? = nil
    ) async throws -> URL {
        await store.ensureSkillEvents()
        let pasta = base.appendingPathComponent(nomePasta ?? ExportNaming.folderName(), isDirectory: true)
        let esquema = esquemaAtual
        var alvos = [
            Alvo(subpasta: "com-tema", tema: store.settings.theme, modo: .themed),
            Alvo(subpasta: "sem-tema", tema: store.settings.theme, modo: .transparent)
        ]
        if todosOsTemas {
            alvos += AppTheme.allCases.map { Alvo(subpasta: "temas/\($0.rawValue)", tema: $0, modo: .themed) }
        }
        let agora = Date()
        // Tema e modo ja renderizados (o tema atual aparece em com-tema e de novo entre todos os temas):
        // os PNGs sao copiados em vez de desenhados outra vez.
        var feitos: [String: URL] = [:]
        for alvo in alvos {
            let destino = pasta.appendingPathComponent(alvo.subpasta, isDirectory: true)
            let chave = "\(alvo.tema.rawValue)|\(alvo.modo)"
            if let origem = feitos[chave] {
                try FileManager.default.createDirectory(
                    at: destino.deletingLastPathComponent(), withIntermediateDirectories: true)
                try FileManager.default.copyItem(at: origem, to: destino)
                continue
            }
            feitos[chave] = destino
            try FileManager.default.createDirectory(at: destino, withIntermediateDirectories: true)
            for (indice, painel) in store.panels.enumerated() {
                let view = PanelExportView(store: store, panel: painel, presetGlobal: presetGlobal, now: agora)
                guard let dados = png(view, tema: alvo.tema, modo: alvo.modo, esquema: esquema) else {
                    throw CocoaError(.fileWriteUnknown)
                }
                let nome = ExportNaming.panelFile(index: indice + 1, title: painel.title)
                try dados.write(to: destino.appendingPathComponent(nome))
                // Cede a vez a cada PNG: com todos os temas sao centenas de imagens.
                await Task.yield()
            }
        }
        return pasta
    }

    /// Uma subpasta do export: tema e modo (com o fundo do tema ou transparente).
    private struct Alvo {
        var subpasta: String
        var tema: AppTheme
        var modo: ExportMode
    }

    static var esquemaAtual: ColorScheme {
        NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? .dark : .light
    }

    /// PNG de uma view na largura de `ExportCanvas`, no tema e modo pedidos.
    static func png(_ view: some View, tema: AppTheme, modo: ExportMode, esquema: ColorScheme) -> Data? {
        let conteudo =
            view
            .frame(width: ExportCanvas.width - ExportCanvas.padding * 2)
            .padding(ExportCanvas.padding)
            .background(ExportCanvas.background(theme: tema, mode: modo) ?? Color.clear)
            .environment(\.colorScheme, ExportCanvas.scheme(theme: tema, current: esquema))
            .environment(\.temaDoGrafico, tema)
            .environment(\.exportTransparente, modo == .transparent)
        let renderer = ImageRenderer(content: conteudo)
        renderer.scale = 2
        renderer.isOpaque = modo == .themed
        // PNG direto do CGImage: sem NSImage e TIFF intermediarios (duas copias a menos do bitmap por grafico).
        guard let image = renderer.cgImage else { return nil }
        let bitmap = NSBitmapImageRep(cgImage: image)
        let escala = renderer.scale
        bitmap.size = NSSize(width: CGFloat(image.width) / escala, height: CGFloat(image.height) / escala)
        return bitmap.representation(using: .png, properties: [:])
    }

    /// Varredura de conferencia (TG_VARREDURA_EXPORT=pasta ao abrir o app): todos
    /// os periodos do seletor, com e sem tema, uma subpasta por periodo.
    static func varrerPeriodos(store: UsageStore, base: URL) async throws {
        for preset in PeriodPreset.allCases where preset != .custom {
            try await exportar(
                store: store, base: base, todosOsTemas: false, presetGlobal: preset, nomePasta: preset.rawValue)
        }
    }
}
