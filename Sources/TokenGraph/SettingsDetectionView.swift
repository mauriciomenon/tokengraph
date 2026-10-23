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
                                + " Dados encontrados não comprovam instalação.")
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
                                        ? "Não detectado"
                                        : detection.programPaths.joined(separator: "\n")
                                )
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            GridRow {
                                Text("Dados").foregroundStyle(.secondary)
                                Text(
                                    verbatim: detection.dataPaths.isEmpty
                                        ? "Não detectados"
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
                        Text("Encontrados sem integração")
                            .fontWeight(.medium)
                        Text(verbatim: store.unsupportedAgents.joined(separator: ", "))
                            .foregroundStyle(.secondary)
                        Text("Programas de agente conhecidos, instalados, sem leitura de histórico no TokenGraph.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Divider()
                }
                leituraCompletaDeSkills
            }
            .textSelection(.enabled)
            .lineLimit(nil)
            .fixedSize(horizontal: false, vertical: true)
            .padding()
        }
        // Abrir a secao respeita o intervalo da procura; "Reverificar programas" forca uma nova.
        .task {
            await store.refreshToolDetectionIfDue()
            await store.loadLastSkillDeepScan()
        }
    }

    /// Opcao discreta: leitura de skills fora do fluxo normal, so por pedido.
    private var leituraCompletaDeSkills: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Leitura completa de skills").fontWeight(.medium)
            Text(
                """
                Relê do zero todas as fontes de skill e abre as que a leitura normal deixa de fora por \
                serem grandes: o rollout do Zcode (dezenas de GB, só o começo de cada sessão) e as \
                transcrições do Cursor. Pode levar alguns minutos e não roda sozinha.
                """
            )
            .font(.caption)
            .foregroundStyle(.secondary)
            HStack(spacing: 8) {
                Button(store.skillDeepScanRunning ? "Lendo…" : "Ler tudo agora") {
                    Task { await store.runSkillDeepScan() }
                }
                .disabled(store.skillDeepScanRunning)
                if store.skillDeepScanRunning { ProgressView().controlSize(.small) }
            }
            if let relatorio = store.skillDeepScanReport {
                Text(Self.resumo(relatorio))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    static func resumo(_ relatorio: SkillDeepScanReport) -> String {
        let quando = relatorio.date.formatted(.dateTime.day().month(.twoDigits).hour().minute())
        let novas = relatorio.novas
            .map { "\(ToolID(rawValue: $0.tool == "mimocode" ? "mimo" : $0.tool)?.title ?? $0.tool) \($0.count)" }
        let achados = novas.isEmpty ? "nenhuma chamada nova" : "chamadas novas: " + novas.joined(separator: ", ")
        return "Última leitura completa: \(quando), \(Int(relatorio.seconds.rounded())) s; \(achados)."
    }
}
