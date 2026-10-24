import AppKit
import SwiftUI
import TokenGraphCore

/// Janela separada com todas as ferramentas suportadas: as instaladas
/// normalmente e as que tem suporte mas nao estao instaladas, esmaecidas.
/// Tambem concentra as origens adicionais indicadas pelo usuario.
struct ToolsWindow: View {
    @Bindable var store: UsageStore
    @Environment(\.colorScheme) private var colorScheme
    @State private var newTool: ToolID = .devin
    @State private var newPath = ""
    @State private var validation: SourceValidation?
    @State private var validating = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                toolsSection
                Divider()
                sourcesSection
                Divider()
                deepScanSection
                if !store.unsupportedAgents.isEmpty {
                    Divider()
                    unsupportedSection
                }
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(minWidth: 760, minHeight: 560)
    }

    private var toolsSection: some View {
        let groups = store.toolGroups(range: store.range)
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Ferramentas").font(.headline)
                Spacer(minLength: 12)
                Button("Reverificar programas") {
                    Task { await store.refreshToolDetection() }
                }
                .controlSize(.small)
            }
            Text(

                """
                Instaladas aparecem normalmente. As demais tem suporte do TokenGraph e ficam \
                esmaecidas ate o programa ser detectado.
                """

            )
            .font(.caption)
            .foregroundStyle(.secondary)
            if store.toolDetections.isEmpty {
                ProgressView("Verificando caminhos...")
            }
            ForEach(groups.installed) { tool in
                toolRow(tool, installed: true)
            }
            if !groups.other.isEmpty {
                Text("Com suporte, sem instalação detectada")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.top, 6)
                ForEach(groups.other) { tool in
                    toolRow(tool, installed: false)
                }
            }
        }
    }

    private func toolRow(_ tool: ToolID, installed: Bool) -> some View {
        let enabled = store.isToolEnabled(tool)
        // Regra unica de cor (Palette.toolColors): mesma cor da sidebar e dos graficos.
        let color = Palette.toolColors(for: [tool], mode: .brand, settings: store.settings, scheme: colorScheme)[tool]
            ?? Palette.color(for: tool, settings: store.settings)
        let period = store.periodInventoryByTool[tool] ?? TokenTotals()
        return HStack(spacing: 12) {
            Toggle(
                "Ligar \(tool.title)",
                isOn: Binding(
                    get: { enabled },
                    set: { store.setToolEnabled(tool, enabled: $0) }
                )
            )
            .labelsHidden()
            .toggleStyle(.switch)
            .controlSize(.mini)
            .tint(color)
            // Historico em disco sem programa instalado tambem pode ser
            // desligado: antes a linha ficava esmaecida e travada, e o usuario
            // nao conseguia tirar a ferramenta dos paineis.
            // Trava pelo que NAO esta disponivel (sem programa e sem historico):
            // depender do periodo escolhido travava a linha so por nao ter uso
            // hoje, mesmo com historico em disco.
            .disabled(!installed && !store.isToolAvailable(tool))
            Text(tool.title)
                .frame(width: 150, alignment: .leading)
            Text("TOTAL \(compact(period.total))")
                .font(.subheadline.monospacedDigit().weight(.medium))
                .frame(width: 120, alignment: .leading)
            Text("IN \(compact(period.input))  |  OUT \(compact(period.output))")
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
            Spacer(minLength: 0)
            Text(installed ? "Instalada" : "Não instalada")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .opacity(installed && period.total > 0 ? 1 : 0.45)
        .help(
            installed
                ? "\(store.statuses.first { $0.tool == tool }?.eventCount ?? 0) eventos no disco"
                : "Sem programa detectado neste Mac")
    }

    private var sourcesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Origens adicionais").font(.headline)
            Text(

                """
                Aponte uma pasta ou arquivo com historico de uma ferramenta suportada. A validacao \
                usa as mesmas regras da varredura: caminho existente, leitura permitida e arquivos \
                de uso reconhecidos.
                """

            )
            .font(.caption)
            .foregroundStyle(.secondary)
            if store.settings.customSources.isEmpty {
                Text("Nenhuma origem adicional.").foregroundStyle(.secondary)
            }
            ForEach(store.settings.customSources) { source in
                HStack(spacing: 12) {
                    Text(source.tool.title).frame(width: 150, alignment: .leading)
                    Text(verbatim: source.path)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .textSelection(.enabled)
                    Spacer(minLength: 0)
                    Button(role: .destructive) {
                        remove(source)
                    } label: {
                        Image(systemName: "trash")
                    }
                    .buttonStyle(.borderless)
                    .help("Remover origem")
                }
            }
            HStack(spacing: 10) {
                Picker("Ferramenta", selection: $newTool) {
                    ForEach(ToolID.allCases) { tool in
                        Text(tool.title).tag(tool)
                    }
                }
                .frame(width: 230)
                TextField("Pasta ou arquivo", text: $newPath, prompt: Text("~/.ferramenta/sessions"))
                    .textFieldStyle(.roundedBorder)
                Button("Escolher") { choosePath() }
                    .help("Escolhe a pasta ou o arquivo de histórico da ferramenta")
                Button("Validar") { validate() }
                    .disabled(validating)
                Button("Adicionar e reler") { add() }
                    .disabled(validation?.isValid != true)
            }
            .disabled(validating)
            if validating {
                ProgressView("Validando \(newPath)...")
                    .controlSize(.small)
            } else if let validation {
                Label {
                    Text(validationMessage(validation))
                } icon: {
                    Image(systemName: validation.isValid ? "checkmark.circle" : "exclamationmark.triangle")
                }
                .font(.caption)
                .foregroundStyle(validation.isValid ? .secondary : store.settings.theme.errorColor)
            }
        }
        .onChange(of: newTool) { _, _ in validation = nil }
        .onChange(of: newPath) { _, _ in validation = nil }
    }

    private var unsupportedSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Agentes sem integração").font(.headline)
            Text(verbatim: store.unsupportedAgents.joined(separator: ", "))
                .foregroundStyle(.secondary)
            Text("Programas de agente instalados sem leitura de histórico no TokenGraph.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func validationMessage(_ validation: SourceValidation) -> String {
        if let problem = validation.problem { return problem }
        let files =
            validation.usageFileCount == 1
            ? "1 arquivo de uso reconhecido"
            : "\(validation.usageFileCount) arquivos de uso reconhecidos"
        return "Origem válida: \(files)."
    }

    private func validate() {
        validating = true
        let tool = newTool
        let path = newPath
        Task {
            let result = await Task.detached(priority: .userInitiated) {
                SourceScanner.validate(path, tool: tool)
            }.value
            validation = result
            validating = false
        }
    }

    private func add() {
        guard let validation, validation.isValid else { return }
        store.settings.customSources.append(CustomSource(tool: validation.tool, path: validation.path))
        self.validation = nil
        newPath = ""
        Task { await store.refreshFromDisk(force: true, refreshRemote: false) }
    }

    private func remove(_ source: CustomSource) {
        store.settings.customSources.removeAll { $0.id == source.id }
        Task { await store.refreshFromDisk(force: true, refreshRemote: false) }
    }
}

extension ToolsWindow {
    /// Varredura profunda: fontes candidatas encontradas no sistema, com a
    /// ferramenta reconhecida (ou desconhecida) e o caminho completo.
    private var deepScanSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Varredura do sistema").font(.headline)
                Spacer(minLength: 12)
                if store.isDeepScanning {
                    ProgressView().controlSize(.small)
                    Button("Parar") { store.stopDiscovery() }
                        .controlSize(.small)
                } else {
                    Button(store.discovery?.isComplete == false ? "Continuar" : "Varredura do sistema") {
                        store.runDiscovery()
                    }
                    .controlSize(.small)
                }
            }
            Text(
                "Procura históricos de consumo na pasta do usuário, no Application Support e nas raízes "
                    + "XDG, inclusive de ferramentas desinstaladas. Só nomes de arquivos: nada é aberto. "
                    + "Fica de fora: Library (exceto Application Support), iCloud e links. O macOS pode pedir "
                    + "acesso a Mesa, Documentos e Downloads; negado, a procura segue sem elas. Tem prazo, "
                    + "tenta de novo com mais tempo quando uma pasta demora e roda sozinha na primeira abertura "
                    + "e a cada semana."
            )
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            if let progress = store.discovery {
                Text(discoveryStatus(progress))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            // Calculado uma vez por desenho (junta e ordena os achados da procura atual e da anterior).
            let findings = store.deepScanFindings
            if findings.isEmpty {
                Text("Nenhuma varredura executada ainda, ou nada encontrado.")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(findings) { finding in
                    HStack(spacing: 12) {
                        Text(finding.tool?.title ?? "Desconhecida")
                            .frame(width: 150, alignment: .leading)
                        Text(finding.path)
                            .font(.system(.caption, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .textSelection(.enabled)
                    }
                }
            }
        }
    }

    private func discoveryStatus(_ progress: UsageDeepScan.Progress) -> String {
        let vistas = "\(progress.visited.formatted()) pastas e arquivos vistos"
        let cortadas = progress.truncated.isEmpty
            ? "" : "; \(progress.truncated.count) pasta(s) grande(s) vista(s) só em parte"
        guard let finished = progress.finishedAt else { return "Procura em andamento: \(vistas)\(cortadas)." }
        let data = finished.formatted(date: .numeric, time: .shortened)
        return "Última procura completa em \(data): \(vistas)\(cortadas)."
    }

    /// Seletor do macOS: mostra pastas ocultas, onde as ferramentas costumam guardar o historico.
    private func choosePath() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = false
        panel.showsHiddenFiles = true
        panel.prompt = "Escolher"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        newPath = url.path
        validation = nil
    }
}
