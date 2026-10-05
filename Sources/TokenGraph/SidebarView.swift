import SwiftUI
import TokenGraphCore

enum ToolExpansion {
    case compact, installed
}

struct SidebarView: View {
    @Bindable var store: UsageStore

    var body: some View {
        Form {
            Section("Período") {
                Picker(
                    "Preset",
                    selection: Binding(
                        get: { store.preset },
                        set: { store.applyPreset($0) }
                    )
                ) {
                    ForEach(PeriodPreset.allCases) { preset in
                        Text(preset.title).tag(preset)
                    }
                }
                // Faixa personalizada recolhida: so aparece com o preset
                // Personalizado, que e o unico em que De/Até sao editaveis.
                if store.preset == .custom {
                    DatePicker(
                        "De",
                        selection: Binding(
                            get: { store.customFrom },
                            set: { store.setCustomPeriodFrom($0) }
                        ), displayedComponents: [.date, .hourAndMinute])
                    DatePicker(
                        "Até",
                        selection: Binding(
                            get: { store.customTo },
                            set: { store.setCustomPeriodTo($0) }
                        ), displayedComponents: [.date, .hourAndMinute])
                }
                Text(rangeCaption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Adicionar") {
                // Grade 5x2 na ordem pedida pelo usuario; rotulos curtos e o
                // nome completo no mouse over. Com 10 botoes nenhuma celula
                // fica larga.
                let kinds: [ChartKind] = [
                    .heatmap, .modelsVertical,
                    .stackedModels, .stackedTools,
                    .cumulative, .models,
                    .toolsVertical, .modelLines,
                    .line, .bar
                ].filter { $0 != .skillUsage }
                Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 8) {
                    ForEach(0..<kinds.count / 2, id: \.self) { row in
                        GridRow {
                            addChartButton(kinds[row * 2])
                            addChartButton(kinds[row * 2 + 1])
                        }
                    }
                }
            }

            Section("Aparência") {
                Picker("Tema", selection: $store.settings.theme) {
                    Text(AppTheme.system.title).tag(AppTheme.system)
                    Section("Escuros") {
                        ForEach(darkThemes) { theme in
                            Text(theme.title).tag(theme)
                        }
                    }
                    Section("Claros") {
                        ForEach(lightThemes) { theme in
                            Text(theme.title).tag(theme)
                        }
                    }
                }
            }

            if store.settings.showSidebarTools {
                SidebarModelsSection(store: store)
                SidebarToolsSection(store: store)
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .background(store.settings.theme.background)
        .padding(.top, 8)
    }

    /// Temas escuros em ordem alfabetica (grupo de cima do seletor).
    private var darkThemes: [AppTheme] {
        AppTheme.allCases
            .filter { $0 != .system && $0.colorScheme == .dark }
            .sorted { $0.title.localizedCompare($1.title) == .orderedAscending }
    }

    /// Temas claros em ordem alfabetica (grupo de baixo do seletor).
    private var lightThemes: [AppTheme] {
        AppTheme.allCases
            .filter { $0.colorScheme == .light }
            .sorted { $0.title.localizedCompare($1.title) == .orderedAscending }
    }

    private var rangeCaption: String {
        let range = store.range
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        formatter.timeStyle = .short
        return "\(formatter.string(from: range.lowerBound)) → \(formatter.string(from: range.upperBound))"
    }

    private func addChartButton(_ kind: ChartKind) -> some View {
        Button {
            store.addPanelOnce(kind: kind)
        } label: {
            Label {
                // Espaco de reserva no fim: o rotulo nunca encosta na borda e a
                // escala minima garante o encaixe sem cortar texto.
                Text(kind.shortTitle + "\u{2009} ")
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: kind.symbol)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(.bordered)
        .help(kind.title)
    }
}
