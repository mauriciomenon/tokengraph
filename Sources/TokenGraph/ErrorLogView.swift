import SwiftUI
import TokenGraphCore

/// Titulo da barra: TokenGraph centralizado entre duas bolas do mesmo tamanho.
/// A da esquerda fica vermelha so quando ha erro ativo; a da direita reserva o
/// espaco para o titulo continuar no centro. O clique abre o registro de erros.
struct TitleStatusView: View {
    let store: UsageStore
    @State private var showingLog = false

    /// Leitura que falhou e conferencia do banco (total que variou) sao coisas diferentes.
    private var helpText: String {
        if store.activeErrors.isEmpty { return "Registro de erros" }
        if store.activeErrors.allSatisfy({ $0.source == ErrorLog.auditSource }) {
            return "Conferência do banco: clique para ver"
        }
        return "Erro na leitura de dados: clique para ver"
    }

    var body: some View {
        Button {
            showingLog.toggle()
        } label: {
            HStack(spacing: 8) {
                Circle()
                    .fill(store.activeErrors.isEmpty ? Color.clear : Color.red)
                    .frame(width: 9, height: 9)
                Text("TokenGraph")
                    .font(.headline)
                Circle()
                    .fill(Color.clear)
                    .frame(width: 9, height: 9)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(helpText)
        .accessibilityLabel(store.activeErrors.isEmpty
            ? "TokenGraph, registro de erros" : "TokenGraph, \(store.activeErrors.count) erro(s) ativo(s)")
        .popover(isPresented: $showingLog, arrowEdge: .bottom) {
            ErrorLogView(store: store)
        }
    }
}

struct ErrorLogView: View {
    let store: UsageStore

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Registro de erros").font(.headline)
            // Linha propria: no mesmo nivel do titulo, "Marcar como conferido" aparecia cortado.
            HStack {
                if store.activeErrors.contains(where: { $0.source == ErrorLog.auditSource }) {
                    Button("Marcar como conferido") { store.acknowledgeAuditAlerts() }
                }
                Button("Copiar tudo") { copyAll() }
                    .disabled(store.errorLog.entries.isEmpty)
                Button("Exportar…") { export() }
                    .disabled(store.errorLog.entries.isEmpty)
            }
            .fixedSize()
            if store.activeErrors.isEmpty && store.errorLog.entries.isEmpty {
                Text("Nenhum erro registrado.").foregroundStyle(.secondary)
            }
            if !store.activeErrors.isEmpty {
                Text("Agora").font(.subheadline.weight(.semibold))
                ForEach(store.activeErrors) { ErrorRow(entry: $0) }
            }
            if !store.errorLog.entries.isEmpty {
                Divider()
                Text("Histórico").font(.subheadline.weight(.semibold))
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 8) {
                        ForEach(store.errorLog.entries.reversed()) { ErrorRow(entry: $0) }
                    }
                }
                .frame(maxHeight: 320)
            }
        }
        .textSelection(.enabled)
        .padding(14)
        .frame(width: 440)
    }

    private func copyAll() {
        let board = NSPasteboard.general
        board.clearContents()
        board.setString(store.errorLog.exportText(), forType: .string)
    }

    private func export() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.plainText]
        panel.nameFieldStringValue = "TokenGraph-erros-\(Date.now.formatted(.iso8601.year().month().day())).txt"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try store.errorLog.exportText().write(to: url, atomically: true, encoding: .utf8)
        } catch {
            NSAlert(error: error).runModal()
        }
    }
}

private struct ErrorRow: View {
    let entry: ErrorLogEntry

    /// Interface em pt-BR: a data nao segue o idioma do sistema ("12 Oct 2026 at 16:15").
    static let dateStyle = Date.FormatStyle(date: .abbreviated, time: .shortened)
        .locale(Locale(identifier: "pt_BR"))

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(entry.source).font(.callout.weight(.semibold))
                Spacer()
                Text(entry.date.formatted(Self.dateStyle))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Text(entry.message).fixedSize(horizontal: false, vertical: true)
            DisclosureGroup("Detalhe técnico") {
                Text(entry.detail)
                    .font(.caption.monospaced())
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
    }
}

/// O titulo do sistema repetiria "TokenGraph" ao lado do titulo centralizado.
struct HideSystemTitle: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 15.0, *) {
            content.toolbar(removing: .title)
        } else {
            content
        }
    }
}
