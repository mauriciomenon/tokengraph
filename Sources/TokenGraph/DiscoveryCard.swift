import SwiftUI
import TokenGraphCore

/// Aviso da primeira procura de fontes neste Mac: nao bloqueia nada, o app ja pode ser usado. View
/// propria para que so ela acompanhe o progresso (os paineis nao redesenham a cada passada).
struct DiscoveryCard: View {
    let store: UsageStore

    var body: some View {
        if store.showsDiscoveryCard {
            let progress = store.discovery
            HStack(alignment: .top, spacing: 12) {
                ProgressView().controlSize(.small)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Procurando ferramentas e históricos neste Mac").font(.headline)
                    Text(
                        "Você já pode usar o app. A procura continua em segundo plano, mesmo com a janela "
                            + "fechada, e é retomada se o app for encerrado. Só nomes de arquivos são lidos. "
                            + "O macOS pode pedir acesso a Mesa, Documentos e Downloads; se negar, a procura "
                            + "segue sem elas."
                    )
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    Text(detail(progress))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                Spacer(minLength: 12)
                Button("Ocultar") { store.dismissDiscoveryCard() }
                    .help("Esconde este aviso; a procura continua")
                Button("Parar") { store.stopDiscovery() }
                    .help("Para a procura; o que já foi visto fica salvo e continua na próxima abertura")
            }
            .padding(12)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
            .accessibilityElement(children: .contain)
        }
    }

    private func detail(_ progress: UsageDeepScan.Progress?) -> String {
        guard let progress else { return "Começando pelas pastas conhecidas das ferramentas." }
        let count = progress.findings.count
        let fontes = count == 1 ? "1 fonte encontrada" : "\(count) fontes encontradas"
        return "\(progress.visited.formatted()) pastas e arquivos vistos, \(fontes)."
    }
}
