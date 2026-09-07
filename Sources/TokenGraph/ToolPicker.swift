import SwiftUI
import TokenGraphCore

enum ToolExpansion {
    case compact, installed, all
}

struct ToolPicker: View {
    @Bindable var store: UsageStore
    @Binding var selected: Set<ToolID>
    var range: ClosedRange<Date>
    @State private var expansion = ToolExpansion.compact
    @State private var rowWidth: CGFloat = 900

    var body: some View {
        let totals = store.inventoryByTool(range: range)
        let groups = store.toolGroups(range: range)
        collapsedRow(tools: groups.installed, hasOther: !groups.other.isEmpty, totals: totals)
            .opacity(expansion == .compact ? 1 : 0)
            .allowsHitTesting(expansion == .compact)
            .accessibilityHidden(expansion != .compact)
            .frame(height: 46)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(8)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
            .overlay(alignment: .top) {
                if expansion != .compact {
                    expandedCard(installed: groups.installed, other: groups.other, totals: totals)
                }
            }
            .onGeometryChange(for: CGFloat.self) { proxy in
                proxy.size.width
            } action: { newWidth in
                rowWidth = newWidth
            }
            .zIndex(expansion == .compact ? 0 : 2)
    }

    private func collapsedRow(
        tools: [ToolID], hasOther: Bool, totals: [ToolID: (input: Int, output: Int, total: Int)]
    ) -> some View {
        let count = min(tools.count, max(1, Int(max(0, rowWidth - 130) / 220)))
        let hidden = tools.count - count
        return HStack(spacing: 8) {
            ForEach(Array(tools.prefix(count))) { tool in
                toolChip(tool, totals: totals)
            }
            if hidden > 0 || hasOther {
                Button {
                    expansion = .installed
                } label: {
                    Label(hidden > 0 ? "Mais \(hidden)" : "Ferramentas", systemImage: "chevron.down")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help("O numero considera somente as ferramentas instaladas ainda recolhidas")
            }
            Spacer(minLength: 0)
        }
    }

    private func expandedCard(
        installed: [ToolID], other: [ToolID], totals: [ToolID: (input: Int, output: Int, total: Int)]
    ) -> some View {
        let tools = expansion == .all ? installed + other : installed
        let columns = max(1, Int((rowWidth - 12) / 218))
        let rows = (tools.count + columns - 1) / columns
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(expansion == .all ? "Todas as ferramentas" : "Ferramentas instaladas")
                Spacer(minLength: 8)
                Button {
                    expansion = .compact
                } label: {
                    Label("Recolher", systemImage: "chevron.up")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
            ScrollView {
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 210, maximum: 300), spacing: 8)],
                    alignment: .leading,
                    spacing: 8
                ) {
                    ForEach(tools) { tool in
                        toolChip(tool, totals: totals)
                            .frame(height: 44)
                    }
                }
            }
            .frame(height: CGFloat(min(300, max(0, rows * 52 - 8))))
            if installed.isEmpty, expansion == .installed {
                Text("Nenhuma ferramenta detectada neste Mac.").foregroundStyle(.secondary)
            }
            if !other.isEmpty {
                Button(expansion == .all ? "Somente instaladas" : "Todas as ferramentas") {
                    expansion = expansion == .all ? .installed : .all
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }
        .padding(10)
        .background(store.settings.theme.card, in: RoundedRectangle(cornerRadius: 12))
    }

    private func toolChip(_ tool: ToolID, totals: [ToolID: (input: Int, output: Int, total: Int)]) -> some View {
        let on = selected.contains(tool)
        let available = store.isToolAvailable(tool)
        let globallyOff = !store.isToolEnabled(tool, range: range)
        let usable = available && !globallyOff
        let hasData = (totals[tool]?.total ?? 0) > 0
        let toolTotals = totals[tool] ?? (0, 0, 0)
        let color = Palette.color(for: tool, settings: store.settings)
        return HStack(alignment: .center, spacing: 8) {
            Toggle("Selecionar \(tool.title)", isOn: Binding(
                get: { on },
                set: { enabled in
                    store.beginChipEdit()
                    if enabled {
                        selected.insert(tool)
                    } else {
                        selected.remove(tool)
                    }
                }
            ))
            .labelsHidden()
            .toggleStyle(.switch)
            .controlSize(.mini)
            .tint(color)
            .disabled(!usable)
            VStack(alignment: .leading, spacing: 1) {
                Text(tool.title)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
                    .truncationMode(.tail)
                Text("IN \(compact(toolTotals.input))  ·  OUT \(compact(toolTotals.output))")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(width: 150, alignment: .leading)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(color.opacity(on ? 0.20 : 0.10))
        )
        .opacity(usable && hasData ? 1 : 0.45)
        .help(chipHelp(tool, available: available, globallyOff: globallyOff))
    }

    private func chipHelp(_ tool: ToolID, available: Bool, globallyOff: Bool) -> String {
        if !available {
            return "\(tool.title): programa e historico nao detectados neste Mac"
        }
        if globallyOff {
            if store.settings.disabledTools.contains(tool.rawValue) {
                return "\(tool.title) foi desligada na barra lateral"
            }
            return "\(tool.title) sem tokens neste periodo. Pode ser ligada na barra lateral."
        }
        return tool.title
    }

}
