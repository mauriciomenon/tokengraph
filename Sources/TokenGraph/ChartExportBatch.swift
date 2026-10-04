import AppKit
import Charts
import SwiftUI
import TokenGraphCore

/// Um grafico renderizado para o export em lote: titulo, periodo e o chart
/// nas variantes sem ScrollView/material (mesma regra do export de painel).
struct ChartExportItemView: View {
    var store: UsageStore
    var kind: ChartKind
    var preset: PeriodPreset
    var mode: ExportMode = .themed
    var scheme: ColorScheme = .light

    var body: some View {
        let now = Date()
        let range = Aggregation.range(preset: preset, from: now, to: now, now: now)
        let panel = ChartPanel(
            title: kind.defaultPanelTitle, kind: kind, tools: store.sharedTools,
            colorMode: store.settings.defaultColorMode,
            logScale: kind == .modelsVertical || kind == .toolsVertical,
            hideZeroTools: store.settings.hideZeroTools
        )
        VStack(spacing: 12) {
            Text(panel.title).font(.title2.weight(.semibold))
            Text(Self.periodCaption(range))
                .font(.subheadline)
                .foregroundStyle(.secondary)
            ChartExportSwitch(
                store: store, panel: panel, range: range,
                intervaloDoLote: Self.intervaloDoLote(kind: kind, range: range))
        }
        // Largura UNICA do export (a margem fica so no `ChartExport`, que ja
        // aplica `ExportCanvas.padding`): com margem aqui tambem, o painel era
        // desenhado para a largura cheia dentro de uma area menor e as pontas da
        // grade saiam cortadas.
        // Largura UNICA do export: o mesmo numero alimenta o desenho dos
        // paineis no modo export e a moldura do PNG (antes eram 1160 dentro de
        // 1200 e o conteudo passava da moldura, cortando as bordas).
        .frame(width: ExportCanvas.width - ExportCanvas.padding * 2)
        .background(ExportCanvas.background(theme: store.settings.theme, mode: mode) ?? Color.clear)
        // Fixa o esquema no AMBIENTE: o renderizador nao tem cena para onde
        // propagar a preferencia de esquema da view, so o ambiente vale.
        .environment(\.colorScheme, ExportCanvas.scheme(theme: store.settings.theme, current: scheme))
    }

    /// Intervalo do lote por tipo: linhas seguem o automatico; barras usam a
    /// escada com a largura util do PNG (sem a calha do eixo); heatmap nil
    /// (automatico pela largura, como na tela).
    static func intervaloDoLote(kind: ChartKind, range: ClosedRange<Date>) -> SampleInterval? {
        guard kind.usesBars else {
            guard kind != .heatmap else { return nil }
            // Linha no PNG: mesma escada FINA da tela (o passo por duracao
            // desenhava reta entre poucos pontos diarios).
            return SampleInterval.automaticoParaLinha(
                range: range, largura: ExportCanvas.width - ExportCanvas.padding * 2 - 65)
        }
        let escolhido = SampleInterval.automatic(for: range)
        let ferramentas = kind == .bar ? 6 : 1
        return SampleInterval.legivelParaBarras(
            escolhido: escolhido,
            janela: range.upperBound.timeIntervalSince(range.lowerBound),
            ferramentas: ferramentas,
            largura: ExportCanvas.width - ExportCanvas.padding * 2 - 65,
            piso: kind == .bar ? 3.3 : 4.3)
    }

    static func periodCaption(_ range: ClosedRange<Date>) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        formatter.timeStyle = .short
        return "Período: \(formatter.string(from: range.lowerBound)) → \(formatter.string(from: range.upperBound))"
    }
}

/// Switch de export compartilhado: variantes isExport para heatmap e
/// verticais (sem ScrollView/material), demais direto.
struct ChartExportSwitch: View {
    var store: UsageStore
    var panel: ChartPanel
    var range: ClosedRange<Date>
    /// Intervalo do lote (mesma conta do painel sobre a largura do EXPORT).
    var intervaloDoLote: SampleInterval? = nil

    var body: some View {
        switch panel.kind {
        case .heatmap:
            HeatmapView(
                store: store, range: range, tools: store.plottedTools(in: panel, range: range),
                colorMode: panel.colorMode, settings: store.settings,
                intervalo: intervaloDoLote, isExport: true)
        case .modelsVertical:
            VerticalModelBarChart(store: store, panel: panel, range: range, isExport: true)
        case .toolsVertical:
            VerticalToolBarChart(store: store, panel: panel, range: range, isExport: true)
        case .skillUsage, .skillByTool, .skillByModel:
            SkillUsageChart(store: store, panel: panel, range: range, isExport: true)
        default:
            PanelChartBody(store: store, panel: panel, range: range, intervaloEfetivo: intervaloDoLote)
        }
    }
}

/// Corpo de grafico de painel reutilizavel (o mesmo switch do PanelCard,
/// exposto para o exportador em lote).
struct PanelChartBody: View {
    var store: UsageStore
    var panel: ChartPanel
    var range: ClosedRange<Date>
    /// Intervalo EFETIVO decidido pelo painel (escada de legibilidade ja
    /// aplicada); nil = os graficos usam a propria escolha.
    var intervaloEfetivo: SampleInterval? = nil

    @ViewBuilder var body: some View {
        switch panel.kind {
        case .heatmap:
            HeatmapView(
                store: store, range: range, tools: store.plottedTools(in: panel, range: range),
                colorMode: panel.colorMode, settings: store.settings, intervalo: intervaloEfetivo)
        case .line:
            SeriesChart(store: store, panel: panel, range: range, mark: .line, intervaloEfetivo: intervaloEfetivo)
        case .bar:
            SeriesChart(store: store, panel: panel, range: range, mark: .bar, intervaloEfetivo: intervaloEfetivo)
        case .cumulative:
            CumulativeChart(store: store, panel: panel, range: range, intervaloEfetivo: intervaloEfetivo)
        case .stackedTools:
            StackedToolChart(store: store, panel: panel, range: range, intervaloEfetivo: intervaloEfetivo)
        case .models:
            ModelBarChart(store: store, panel: panel, range: range)
        case .modelsVertical:
            VerticalModelBarChart(store: store, panel: panel, range: range)
        case .toolsVertical:
            VerticalToolBarChart(store: store, panel: panel, range: range)
        case .modelLines:
            ModelLineChart(store: store, panel: panel, range: range, intervaloEfetivo: intervaloEfetivo)
        case .stackedModels:
            StackedModelChart(store: store, panel: panel, range: range, intervaloEfetivo: intervaloEfetivo)
        case .skillUsage, .skillByTool, .skillByModel:
            SkillUsageChart(store: store, panel: panel, range: range)
        }
    }
}

/// Janela "Exportar graficos": linhas com checkbox, nome longo do grafico,
/// periodo, destino (arquivo ou grupo) e nome do grupo. Mesmo formato da
/// janela de origens das ferramentas, com rolagem quando cresce.
struct ExportChartsWindow: View {
    @Bindable var store: UsageStore
    @State private var status: String?
    @State private var editingGroup: UUID?
    @State private var exportMode: ExportMode = .themed
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                Divider()
                columnLabels
                ForEach(store.settings.exportRows) { row in
                    rowView(row)
                }
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(minWidth: 760, minHeight: 420, idealHeight: 520)
        .navigationTitle("Exportar gráficos")
        .background(store.settings.theme.background)
        // Janela propria nao herda o esquema da principal: sem isto o texto
        // resolvia pelo esquema do macOS (tema claro com macOS escuro = texto
        // branco sobre fundo claro). Fixado no ambiente, como no render.
        .environment(
            \.colorScheme, ExportCanvas.scheme(theme: store.settings.theme, current: colorScheme))
    }

    private var header: some View {
        HStack(spacing: 12) {
            Button(allEnabled ? "Desmarcar todos" : "Marcar todos") {
                var rows = store.settings.exportRows
                let target = !allEnabled
                for index in rows.indices { rows[index].enabled = target }
                store.settings.exportRows = rows
                store.saveSettings()
            }
            Button("Adicionar linha") {
                store.settings.exportRows.append(
                    ChartExportRow(kind: .line, preset: .last7d))
                store.saveSettings()
            }
            Spacer(minLength: 12)
            Picker("Exportar com", selection: $exportMode) {
                ForEach(ExportMode.allCases) { modo in
                    Text(modo.title).tag(modo)
                }
            }
            .frame(width: 260)
            .help("Com o tema usa o fundo do tema; sem o tema o PNG sai transparente")
            Button("Exportar…") {
                Task { @MainActor in
                    await store.ensureSkillEvents()
                    export()
                }
            }
                .buttonStyle(.borderedProminent)
        }
    }

    private var allEnabled: Bool {
        !store.settings.exportRows.isEmpty && store.settings.exportRows.allSatisfy(\.enabled)
    }

    private var columnLabels: some View {
        HStack(spacing: 12) {
            Text("").frame(width: 22)
            Text("Gráfico").frame(width: 200, alignment: .leading)
            Text("Período").frame(width: 135, alignment: .leading)
            Text("Saída").frame(width: 85, alignment: .leading)
            Text("Grupo").frame(width: 165, alignment: .leading)
            Text("").frame(width: 26)
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(.secondary)
    }

    /// Proximos nomes numerados livres (grupo1, grupo2, ...) — listados sem
    /// cabecalho: o pedido foi nao EXIBIR o texto "Sugestoes", nao tirar os
    /// grupos da lista.
    private var suggestedGroups: [String] {
        var suggestions: [String] = []
        var number = 1
        let used = Set(groupsInUse)
        while suggestions.count < 3 {
            let candidate = "grupo\(number)"
            if !used.contains(candidate) { suggestions.append(candidate) }
            number += 1
        }
        return suggestions
    }

    /// Grupos ja usados em outras linhas (sem vazios), para o menu listar.
    private var groupsInUse: [String] {
        Array(Set(store.settings.exportRows.map(\.group).filter { !$0.isEmpty })).sorted()
    }

    /// Coluna Grupo: menu com grupos em uso e sugestoes; "Outro nome..."
    /// abre digitacao livre para aquela linha.
    private func groupField(_ row: ChartExportRow) -> some View {
        Group {
            if editingGroup == row.id {
                TextField("Grupo", text: rowBinding(row.id, \.group))
                    .onSubmit { editingGroup = nil }
            } else {
                Menu {
                    Button("Nenhum") { setGroup("", on: row.id) }
                    if !row.group.isEmpty {
                        Button(row.group) { setGroup(row.group, on: row.id) }
                    }
                    ForEach(suggestedGroups.filter { $0 != row.group }, id: \.self) { name in
                        Button(name) { setGroup(name, on: row.id) }
                    }
                    if !groupsInUse.isEmpty {
                        Section("Em uso") {
                            ForEach(groupsInUse.filter { $0 != row.group }, id: \.self) { name in
                                Button(name) { setGroup(name, on: row.id) }
                            }
                        }
                    }
                    Divider()
                    Button("Personalizado…") { editingGroup = row.id }
                } label: {
                    HStack {
                        Text(row.group.isEmpty ? "Nenhum" : row.group)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                }
                .frame(width: 165)
                .disabled(!row.grouped)
                .opacity(row.grouped ? 1 : 0.4)
            }
        }
        .frame(width: 165)
    }

    private func setGroup(_ name: String, on id: UUID) {
        if let index = store.settings.exportRows.firstIndex(where: { $0.id == id }) {
            store.settings.exportRows[index].group = name
            store.saveSettings()
        }
    }

    /// Binding de coluna que grava as preferencias a cada mudanca.
    private func rowBinding<Value>(
        _ id: UUID, _ keyPath: WritableKeyPath<ChartExportRow, Value>
    ) -> Binding<Value> {
        Binding(
            get: {
                settingsRow(id)?[keyPath: keyPath] ?? ChartExportRow(kind: .line, preset: .last7d)[keyPath: keyPath]
            },
            set: { value in
                if let index = store.settings.exportRows.firstIndex(where: { $0.id == id }) {
                    store.settings.exportRows[index][keyPath: keyPath] = value
                    store.saveSettings()
                }
            }
        )
    }

    private func settingsRow(_ id: UUID) -> ChartExportRow? {
        store.settings.exportRows.first { $0.id == id }
    }

    private func rowView(_ row: ChartExportRow) -> some View {
        HStack(spacing: 12) {
            Toggle("Incluir \(row.kind.title)", isOn: rowBinding(row.id, \.enabled))
                .labelsHidden()
                .frame(width: 22)
            Picker("Gráfico", selection: rowBinding(row.id, \.kind)) {
                ForEach(ChartKind.allCases) { kind in
                    Text(kind.title).tag(kind)
                }
            }
            .frame(width: 200)
            Picker("Período", selection: rowBinding(row.id, \.preset)) {
                ForEach(PeriodPreset.allCases.filter { $0 != .custom }) { preset in
                    Text(preset.title).tag(preset)
                }
            }
            .frame(width: 135)
            Picker("Saída", selection: rowBinding(row.id, \.grouped)) {
                Text("Arquivo").tag(false)
                Text("Grupo").tag(true)
            }
            .frame(width: 85)
            groupField(row)
            Button {
                store.settings.exportRows.removeAll { $0.id == row.id }
                store.saveSettings()
            } label: {
                Image(systemName: "minus.circle")
            }
            .buttonStyle(.borderless)
            .help("Remove a linha")
            .frame(width: 26)
        }
    }

    /// Exporta: linhas habilitadas; grupo junta varios graficos numa unica
    /// imagem vertical. Pede a pasta uma vez e grava tudo com nomes curtos.
    private func export() {
        let rows = store.settings.exportRows.filter(\.enabled)
        guard !rows.isEmpty else { status = "Nenhuma linha marcada."; return }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.message = "Escolha a pasta para gravar os PNGs"
        guard panel.runModal() == .OK, let folder = panel.url else { return }
        var groups: [String: [ChartExportRow]] = [:]
        var singles: [ChartExportRow] = []
        for row in rows {
            if row.grouped {
                let name = row.group.trimmingCharacters(in: .whitespaces)
                groups[name.isEmpty ? "grupo" : name, default: []].append(row)
            } else {
                singles.append(row)
            }
        }
        var written = 0
        var usedNames = Set<String>()
        // Duas linhas do mesmo tipo no mesmo segundo colidiriam: suffixo.
        func uniqueName(_ base: String) -> String {
            var name = base
            var suffix = 2
            let dot = base.lastIndex(of: ".") ?? base.endIndex
            while usedNames.contains(name) {
                name = base[..<dot] + "-\(suffix)" + base[dot...]
                suffix += 1
            }
            usedNames.insert(name)
            return name
        }
        for row in singles {
            let name = uniqueName(ExportNaming.batchName(kind: row.kind, group: ""))
            if render([row], to: folder, name: name) { written += 1 }
        }
        for (name, groupRows) in groups.sorted(by: { $0.key < $1.key }) {
            let file = uniqueName(ExportNaming.batchName(kind: groupRows[0].kind, group: name))
            if render(groupRows, to: folder, name: file) { written += 1 }
        }
        status = written > 0 ? "\(written) arquivo(s) em \(folder.path)" : "Falha ao gravar."
    }

    @MainActor
    private func render(_ rows: [ChartExportRow], to folder: URL, name: String) -> Bool {
        let content = VStack(spacing: 28) {
            ForEach(rows) { row in
                ChartExportItemView(
                    store: store, kind: row.kind, preset: row.preset,
                    mode: exportMode, scheme: colorScheme)
            }
        }
        let conteudo = content
            .frame(width: ExportCanvas.width - ExportCanvas.padding * 2)
            .padding(ExportCanvas.padding)
            .background(
                ExportCanvas.background(theme: store.settings.theme, mode: exportMode) ?? Color.clear)
            .environment(
                \.colorScheme,
                ExportCanvas.scheme(theme: store.settings.theme, current: colorScheme))
        let renderer = ImageRenderer(content: conteudo)
        renderer.scale = 2
        renderer.isOpaque = exportMode == .themed
        guard let image = renderer.nsImage,
              let tiff = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiff),
              let data = bitmap.representation(using: .png, properties: [:]) else { return false }
        do {
            try data.write(to: folder.appendingPathComponent(name))
            return true
        } catch {
            return false
        }
    }
}
