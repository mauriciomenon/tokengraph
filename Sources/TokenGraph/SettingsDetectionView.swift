import SwiftUI
import TokenGraphCore

struct SettingsDetectionView: View {
    var store: UsageStore
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Caminhos detectados, somente leitura. Selecione para copiar.")
                        .foregroundStyle(.secondary)
                        .help(
                            """
                            Programas: PATH, locais comuns e Applications. Dados: raizes conhecidas de \
                            historico e configuracao.
                            """
                                + " Dados encontrados nao comprovam instalacao.")
                    Spacer(minLength: 12)
                    Button("Ferramentas e origens...") {
                        openWindow(id: "tools")
                    }
                    .help("Abre a janela com todas as ferramentas suportadas e as origens adicionais")
                }
                if store.toolDetections.isEmpty {
                    ProgressView("Verificando caminhos...")
                }
                ForEach(store.toolDetections) { detection in
                    HStack(alignment: .top, spacing: 16) {
                        Text(detection.tool.title)
                            .fontWeight(.medium)
                            .frame(width: 130, alignment: .leading)
                        Grid(alignment: .topLeading, horizontalSpacing: 12, verticalSpacing: 6) {
                            GridRow {
                                Text("Programa").foregroundStyle(.secondary)
                                Text(
                                    verbatim: detection.programPaths.isEmpty
                                        ? "Nao detectado"
                                        : detection.programPaths.joined(separator: "\n")
                                )
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            GridRow {
                                Text("Dados").foregroundStyle(.secondary)
                                Text(
                                    verbatim: detection.dataPaths.isEmpty
                                        ? "Nao detectados"
                                        : detection.dataPaths.joined(separator: "\n")
                                )
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Divider()
                }
                if !store.unsupportedAgents.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Encontrados sem integracao")
                            .fontWeight(.medium)
                        Text(verbatim: store.unsupportedAgents.joined(separator: ", "))
                            .foregroundStyle(.secondary)
                        Text("Programas de agente conhecidos, instalados, sem leitura de historico no TokenGraph.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Divider()
                }
            }
            .textSelection(.enabled)
            .lineLimit(nil)
            .fixedSize(horizontal: false, vertical: true)
            .padding()
        }
        .task {
            await store.refreshToolDetection()
        }
    }

}
