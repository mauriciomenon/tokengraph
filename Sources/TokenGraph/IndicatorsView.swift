import SwiftUI
import TokenGraphCore

/// Janela Indicadores (aberta pelo menu Ajuda): os indicadores que antes
/// ocupavam o rodape da barra lateral, com a mesma informacao.
struct IndicatorsView: View {
    @Bindable var store: UsageStore

    var body: some View {
        Form {
            Section("Indicadores") {
                let totals = store.periodTotals
                VStack(alignment: .leading, spacing: 4) {
                    Text("Tokens das ferramentas ligadas")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    HStack(spacing: 12) {
                        labeledMetric("IN", totals.input)
                        labeledMetric("OUT", totals.output)
                        labeledMetric("TOTAL", totals.total)
                    }
                }
                LabeledContent("Fonte") {
                    Text(store.loadedFromCache ? "cache" : "disco e APIs")
                }
                LabeledContent("Última leitura") {
                    Text(store.lastDiskRead?.formatted(date: .abbreviated, time: .shortened) ?? "nenhuma")
                }
                LabeledContent("Duração") {
                    Text(scanDurationCaption)
                }
                LabeledContent("Cache") {
                    Text(cacheSizeCaption)
                }
                LabeledContent("Próxima leitura") {
                    Text(nextReadCaption)
                }
                if store.warningStatuses.isEmpty {
                    LabeledContent("Avisos") {
                        Text("nenhum")
                    }
                } else {
                    DisclosureGroup {
                        ForEach(store.warningStatuses, id: \.tool) { status in
                            DisclosureGroup(status.tool.title) {
                                VStack(alignment: .leading, spacing: 4) {
                                    let message = status.detail ?? status.warning ?? ""
                                    let prefix = status.tool.title + ": "
                                    Text(message.hasPrefix(prefix) ? String(message.dropFirst(prefix.count)) : message)
                                    if let warning = status.warning, status.detail != nil, warning != status.detail {
                                        Text(warning)
                                    }
                                }
                                .textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    } label: {
                        HStack {
                            Text(store.statuses.contains { $0.warning != nil } ? "Avisos" : "Detalhes")
                            Spacer()
                            Text("\(store.warningStatuses.count)")
                                .monospacedDigit()
                        }
                    }
                    .foregroundStyle(.secondary)
                }
                if let error = store.lastError {
                    DisclosureGroup("Falha na leitura") {
                        Text(error).textSelection(.enabled)
                    }
                }
                if store.isRefreshingDisk {
                    Text("Lendo disco e APIs em segundo plano...")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 420, minHeight: 380)
    }

    private var scanDurationCaption: String {
        guard let duration = store.lastScanDuration else { return "nenhuma" }
        let source = store.lastScanUsedCache ? "cache" : "disco"
        if duration < 1 {
            return "\(Int((duration * 1000).rounded())) ms (\(source))"
        }
        return String(format: "%.1f s (%@)", duration, source)
    }

    private var cacheSizeCaption: String {
        if store.cacheByteCount <= 0 {
            return "vazio"
        }
        return store.cacheByteCount.formatted(.byteCount(style: .file))
    }

    private var nextReadCaption: String {
        if store.isRefreshingDisk {
            return "em andamento"
        }
        if store.lastDiskRead == nil {
            return "disco completo"
        }
        return "alteracoes locais e Cursor"
    }

    private func labeledMetric(_ title: String, _ value: Int) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(compact(value))
                .font(.headline.monospacedDigit())
        }
    }
}
