import AppKit
import Charts
import SwiftUI
import TokenGraphCore

struct AboutView: View {
    @Environment(\.dismiss) private var dismiss

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "desenvolvimento"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("TokenGraph")
                .font(.title.weight(.semibold))
            Text("Versao \(version)")
                .foregroundStyle(.secondary)
            Text(
                """
                Gráficos de uso de tokens das ferramentas de código neste Mac. Leitura local, cache em \
                ~/Library/Application Support/TokenGraph e cópia portátil em ~/.tokengraph.
                """
            )
            .foregroundStyle(.secondary)
            HStack(spacing: 16) {
                if let url = URL(string: "https://github.com/mauriciomenon/tokengraph") {
                    Link("GitHub", destination: url)
                }
                if let url = URL(string: "https://gitlab.com/mauricio.menon/tokengrafos") {
                    Link("GitLab", destination: url)
                }
            }
            .font(.caption)
            Spacer()
        }
        .padding(24)
        .frame(width: 440, height: 240)
        // O "Sobre" abre como SHEET (menu Sobre TokenGraph), e sheet do macOS
        // nao traz botao de fechar: sem este X so fechava pelo menu. O Esc
        // (cancelAction) acompanha o padrao das folhas do sistema.
        .overlay(alignment: .topTrailing) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .semibold))
            }
            .buttonStyle(.borderless)
            .keyboardShortcut(.cancelAction)
            .help("Fechar")
            .accessibilityLabel("Fechar")
            .padding(12)
        }
    }
}
