import SwiftUI
import TokenGraphCore

struct SidebarToolsSection: View {
    @Bindable var store: UsageStore
    @State private var expansion = ToolExpansion.compact
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let sidebar = store.sidebarTools(range: store.range)
        // Regra unica de cor (Palette.toolColors): o tint do toggle bate com os graficos.
        let colorByTool = Palette.toolColors(
            for: sidebar, mode: .brand, settings: store.settings, scheme: colorScheme)
        // Linha com 2 faixas (era 3): 6 cabem onde cabiam 4, sem mudar fontes.
        let tools =
            expansion == .compact
            ? Array(sidebar.prefix(VisibleLimits.tools(store.settings))) : sidebar
        let counts = store.statuses.reduce(into: [ToolID: Int]()) { $0[$1.tool] = max($1.eventCount, $0[$1.tool] ?? 0) }
        Section("Ferramentas neste Mac") {
            Picker(
                "Ordenar",
                selection: Binding(
                    get: { store.settings.toolSort },
                    set: {
                        let value = $0; store.perform { store.settings.toolSort = value }
                    }
                )
            ) {
                Text("Total").tag(ToolSortMode.usage)
                Text("Alfabético").tag(ToolSortMode.alphabetical)
            }
            .help(
                "Total: mais tokens primeiro no período. Alfabético: de A a Z."
            )
            MarcarTodosRow(
                marcar: { store.setToolsEnabled(sidebar, enabled: true) },
                desmarcar: { store.setToolsEnabled(sidebar, enabled: false) })
            if tools.isEmpty {
                Text(store.isAwaitingFirstData ? "Carregando…" : "Nenhuma ferramenta.")
                    .foregroundStyle(.secondary)
            }
            ForEach(tools) { tool in
                toolRow(tool, eventCount: counts[tool] ?? 0, color: colorByTool[tool] ?? .accentColor)
            }
            if !sidebar.isEmpty {
                SidebarListFooter(
                    expansion: $expansion,
                    visibleCount: Binding(
                        get: { store.settings.toolVisibleCount },
                        set: {
                            let value = $0; store.perform { store.settings.toolVisibleCount = value }
                        }
                    ),
                    total: sidebar.count,
                    moreHelp: "Mostra as demais ferramentas com consumo no período"
                )
            }
        }
    }

    private func toolRow(_ tool: ToolID, eventCount: Int, color: Color) -> some View {
        let enabled = store.isToolEnabled(tool)
        let period = store.periodInventoryByTool[tool] ?? TokenTotals()
        return HStack(alignment: .center, spacing: 8) {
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
            .disabled(!store.isToolAvailable(tool))
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(tool.title).lineLimit(1)
                    Spacer(minLength: 0)
                    Text("TOTAL \(compact(period.total))")
                        .font(.subheadline.monospacedDigit().weight(.medium))
                        .fixedSize()
                }
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\(period.eventCount.formatted(.number)) eventos")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                    Text("IN \(compact(period.input))  |  OUT \(compact(period.output))")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
        .opacity(enabled && period.total > 0 ? 1 : 0.45)
        .help("\(eventCount.formatted(.number)) eventos no disco")
    }
}

/// Seletor de modelos, no mesmo formato do seletor de ferramentas: todos
/// nascem ligados e desligar oculta o modelo nos graficos de modelo e nos
/// insights do heatmap.
struct SidebarModelsSection: View {
    @Bindable var store: UsageStore
    @State private var expansion = ToolExpansion.compact

    var body: some View {
        let models = store.sidebarModels(range: store.range)
        let inventory = store.inventoryByModel(range: store.range)
        let rows =
            expansion == .compact
            ? Array(models.prefix(max(0, VisibleLimits.modelBars(store.settings)))) : models
        Section("Modelos") {
            Picker(
                "Ordenar",
                selection: Binding(
                    get: { store.settings.modelSort },
                    set: {
                        let value = $0; store.perform { store.settings.modelSort = value }
                    }
                )
            ) {
                Text("Total").tag(ToolSortMode.usage)
                Text("Alfabético").tag(ToolSortMode.alphabetical)
            }
            .help("Total: mais tokens primeiro no período selecionado. Alfabético: de A a Z.")
            MarcarTodosRow(
                marcar: { store.setModelsEnabled(models.map(\.name), enabled: true) },
                desmarcar: { store.setModelsEnabled(models.map(\.name), enabled: false) })
            if rows.isEmpty {
                Text(store.isAwaitingFirstData ? "Carregando…" : "Nenhum modelo.")
                    .foregroundStyle(.secondary)
            }
            ForEach(rows, id: \.name) { stat in
                modelRow(
                    stat,
                    totals: inventory[stat.name] ?? TokenTotals(),
                    color: Color(hex: store.modelHex(stat.name))
                )
            }
            if !models.isEmpty {
                SidebarListFooter(
                    expansion: $expansion,
                    visibleCount: Binding(
                        get: { store.settings.modelVisibleCount },
                        set: {
                            let value = $0; store.perform { store.settings.modelVisibleCount = value }
                        }
                    ),
                    total: models.count,
                    moreHelp: "Mostra os demais modelos com consumo no período"
                )
            }
        }
    }

    private func modelRow(_ stat: ModelStat, totals: TokenTotals, color: Color) -> some View {
        let enabled = store.isModelEnabled(stat.name)
        return HStack(alignment: .center, spacing: 8) {
            Toggle(
                "Ligar \(stat.name)",
                isOn: Binding(
                    get: { enabled },
                    set: { store.setModelEnabled(stat.name, enabled: $0) }
                )
            )
            .labelsHidden()
            .toggleStyle(.switch)
            .controlSize(.mini)
            .tint(color)
            .help(
                """
                Desligado sai dos gráficos de modelo. Gráficos por ferramenta, heatmap e \
                totais IN/OUT/TOTAL continuam contando os tokens dele.
                """
            )
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(stat.name).lineLimit(1)
                    Spacer(minLength: 0)
                    Text("TOTAL \(compact(stat.tokens))")
                        .font(.subheadline.monospacedDigit().weight(.medium))
                        .fixedSize()
                }
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\(totals.eventCount.formatted(.number)) eventos")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                    Text("IN \(compact(totals.input))  |  OUT \(compact(totals.output))")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
        .opacity(enabled && totals.total > 0 ? 1 : 0.45)
    }
}

/// Rodape compartilhado dos seletores da sidebar: botao Mais/Recolher a
/// esquerda e, a direita, o seletor da quantidade exibida de 0 ao total
/// (pedido do usuario para Ferramentas e Modelos). Escolher um numero volta
/// ao modo compacto com aquela quantidade; 0 esconde a lista.
private struct SidebarListFooter: View {
    @Binding var expansion: ToolExpansion
    @Binding var visibleCount: Int
    let total: Int
    let moreHelp: String
    /// Mesmo teto dos graficos: o rodape nao pode oferecer um numero que o
    /// painel nao vai desenhar.
    var maximum: Int = VisibleLimits.maximum

    var body: some View {
        // O desenho corta em `min(total, maximum)`: o rodape compara e conta com
        // o MESMO numero. Com o valor cru, um ajuste acima do teto escondia o
        // botao "Mais" com a lista ja cortada.
        let exibido = min(max(visibleCount, 0), min(total, maximum))
        HStack {
            if expansion == .compact {
                if total > exibido {
                    Button {
                        expansion = .installed
                    } label: {
                        Label("Mais \(total - exibido)", systemImage: "chevron.down")
                    }
                    .help(moreHelp)
                }
            } else {
                Button {
                    expansion = .compact
                } label: {
                    Label("Recolher", systemImage: "chevron.up")
                }
            }
            Spacer(minLength: 12)
            HStack(spacing: 4) {
                Text("Visível:")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .fixedSize()
                Picker(
                    "Exibir",
                    // Expandida, a lista mostra todos: o seletor acompanha.
                    selection: Binding(
                        get: { expansion == .compact ? exibido : min(total, maximum) },
                        set: {
                            visibleCount = $0; expansion = .compact
                        }
                    )
                ) {
                    ForEach(0...max(min(total, maximum), 0), id: \.self) { Text("\($0)").tag($0) }
                }
                .labelsHidden()
                .frame(width: 56)
            }
            .help("Quantidade de linhas exibidas, de 0 a \(min(total, maximum))")
        }
    }
}

/// Marcar ou desmarcar todos os itens da lista (ferramentas ou modelos) de uma
/// vez; cada clique e um passo de desfazer.
struct MarcarTodosRow: View {
    var marcar: () -> Void
    var desmarcar: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button("Marcar todos", action: marcar)
            Button("Desmarcar todos", action: desmarcar)
        }
        .buttonStyle(.link)
        .font(.caption)
    }
}

/// Origem do uso: uso direto, automacao, proxy e proxy com automacao. Desligar
/// uma classe tira o consumo dela de todos os graficos, como desligar uma ferramenta.
struct SidebarOriginsSection: View {
    @Bindable var store: UsageStore

    var body: some View {
        let totals = store.originTotals(range: store.range)
        // Classe desligada fica na lista (e a secao aparece) mesmo sem consumo no periodo: e o unico
        // lugar de religar o filtro.
        let kinds = UsageOrigin.Kind.allCases.filter {
            $0 == .direct || (totals[$0]?.total ?? 0) > 0 || !store.isOriginEnabled($0)
        }
        if kinds.count > 1 || !store.settings.disabledOrigins.isEmpty {
            Section("Origem") {
                ForEach(kinds) { kind in
                    originRow(kind, totals: totals[kind] ?? TokenTotals())
                }
            }
        }
    }

    private func originRow(_ kind: UsageOrigin.Kind, totals: TokenTotals) -> some View {
        let enabled = store.isOriginEnabled(kind)
        return HStack(alignment: .center, spacing: 8) {
            Toggle(
                "Ligar \(kind.title)",
                isOn: Binding(get: { enabled }, set: { store.setOriginEnabled(kind, enabled: $0) })
            )
            .labelsHidden()
            .toggleStyle(.switch)
            .controlSize(.mini)
            .tint(Color(hex: store.originHex(kind.title)))
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(kind.title).lineLimit(1)
                    Spacer(minLength: 0)
                    Text("TOTAL \(compact(totals.total))")
                        .font(.subheadline.monospacedDigit().weight(.medium))
                        .fixedSize()
                }
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\(totals.eventCount.formatted(.number)) eventos")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                    Text("IN \(compact(totals.input))  |  OUT \(compact(totals.output))")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
        .opacity(enabled ? 1 : 0.45)
        .help(kind.help)
    }
}
