import Charts
import SwiftUI
import TokenGraphCore

/// Legenda dos verticais com o recuo do zero: com ScrollView na tela, solta
/// no export (o ImageRenderer nao laid-outiza ScrollView).
@ViewBuilder
private func legendScroll<Content: View>(
    scrolls: Bool, @ViewBuilder content: () -> Content
) -> some View {
    if scrolls {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 14, content: content)
                .padding(.leading, ChartLegendMetrics.axisInset)
        }
    } else {
        WrapLayout(spacing: 14) { content() }
            .padding(.leading, ChartLegendMetrics.axisInset)
    }
}

/// Eixo X das barras verticais: todo nome aparece, em ate duas linhas, dentro
/// da largura da propria coluna. O Swift Charts descartava o rotulo que
/// colidia com o vizinho (com 11 ou 12 modelos a ultima coluna ficava sem nome).
struct BarCategoryAxis: ViewModifier {
    var count: Int
    @State private var width: CGFloat = 0

    func body(content: Content) -> some View {
        // Menos o recuo do eixo Y (rotulos de valor + margem do grafico); sem medida (exportacao), o rotulo
        // segue o texto. Coluna estreita corta o nome com reticencias em vez de invadir a vizinha.
        let slot = max(1, (width - ChartLegendMetrics.axisInset - 22) / CGFloat(max(count, 1)) - 6)
        content
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .chartXAxis {
                AxisMarks { value in
                    AxisValueLabel(collisionResolution: .disabled) {
                        if let name = value.as(String.self) {
                            Text(name)
                                .font(.caption)
                                .lineLimit(2)
                                .multilineTextAlignment(.center)
                                .truncationMode(.tail)
                                .minimumScaleFactor(0.8)
                                .frame(maxWidth: width > 0 ? slot : .infinity)
                        }
                    }
                }
            }
    }
}

/// Barras verticais por modelo: uma coluna por modelo do periodo, com a mesma
/// agregacao do painel horizontal (variantes do mesmo nome somadas, familias
/// distintas como flash mantidas separadas) e os modelos fixados incluidos.
struct VerticalModelBarChart: View {
    var store: UsageStore
    var panel: ChartPanel
    var range: ClosedRange<Date>
    /// Exportacao PNG: legenda fora do ScrollView (o ImageRenderer nao
    /// laid-outiza ScrollView).
    var isExport = false

    var body: some View {
        let tools = store.plottedTools(in: panel, range: range)
        let rows = store.modelBars(
            range: range, tools: tools,
            limit: VisibleLimits.models(for: panel.kind, store.settings),
            pinned: panel.pinnedModels
        )
        // Dominio explicito na ordem de USO dos dados: sem ele o Swift Charts
        // ordena eixo categorico alfabeticamente, ignorando a de utilizacao.
        if rows.isEmpty {
            Text("Nenhum modelo com tokens neste período.")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, minHeight: 240, alignment: .leading)
        } else {
            let maxValue = rows.map(\.tokens).max() ?? 0
            VStack(alignment: .leading, spacing: 14) {
                Chart(rows, id: \.name) { row in
                    // Degrade do tom base no topo para a versao escurecida em
                    // baixo; valor do modelo em branco sobre o topo da barra.
                    if panel.logScale {
                        BarMark(
                            x: .value("Modelo", row.name),
                            yStart: .value("Base", 1.0),
                            yEnd: .value("Tokens", chartYValue(row.tokens, log: true))
                        )
                        .foregroundStyle(
                            Palette.modelGradient(hex: store.modelHex(row.name))
                        )
                        .annotation(position: .top, alignment: .center) {
                            valueLabel(row.tokens, hex: store.modelHex(row.name))
                        }
                        .cornerRadius(3)
                    } else {
                        BarMark(
                            x: .value("Modelo", row.name),
                            y: .value("Tokens", row.tokens)
                        )
                        .foregroundStyle(
                            Palette.modelGradient(hex: store.modelHex(row.name))
                        )
                        .annotation(position: .top, alignment: .center) {
                            valueLabel(row.tokens, hex: store.modelHex(row.name))
                        }
                        .cornerRadius(3)
                    }
                }
                .chartLegend(.hidden)
                .chartYScale(
                    domain: verticalValueDomain(maxValue, log: panel.logScale),
                    type: panel.logScale ? .log : .linear
                )
                .chartXScale(domain: rows.map(\.name))
                .modifier(PeopleYAxis(discreto: true))
                .modifier(BarCategoryAxis(count: rows.count))
                .chartPlotStyle { plot in
                    plot.frame(maxWidth: .infinity, minHeight: 260, maxHeight: .infinity)
                }
                // Linha de respiro entre os rotulos do eixo e a legenda; a
                // legenda manual comeca alinhada com o zero do eixo Y (mesmo
                // recuo das demais legendas) e usa as mesmas cores das barras.
                // O controle fica FORA da rolagem e no fim da linha, a direita
                // do ultimo item, para nao sair da tela quando a legenda rola.
                legendScroll(scrolls: !isExport) {
                    ForEach(rows, id: \.name) { row in
                        HStack(spacing: 5) {
                            Circle()
                                .fill(Color(hex: store.modelHex(row.name)))
                                .frame(width: 9, height: 9)
                            Text(row.name)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
    }

    /// Valor acima do topo da barra, em chip na cor do modelo: texto branco
    /// legivel fora da barra, em qualquer tema, sem encostar no eixo quando a
    /// barra e baixa.
    private func valueLabel(_ tokens: Int, hex: UInt32) -> some View {
        Text(compact(tokens))
            .font(.caption2.monospacedDigit().weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(
                Capsule().fill(chipColor(Color(hex: hex)))
            )
            .help("\(tokens.formatted()) tokens")
    }
}

/// Cor do chip de valor: texto branco pede fundo escuro o bastante. Cor clara
/// (bege, azul claro) escurece por passos ate dar contraste — era o "1.4M" em
/// caixa clara ilegivel do print.
func chipColor(_ color: Color) -> Color {
    guard let rgb = NSColor(color).usingColorSpace(.sRGB) else { return color.opacity(0.9) }
    var red = rgb.redComponent
    var green = rgb.greenComponent
    var blue = rgb.blueComponent
    func luminance() -> Double {
        func channel(_ value: Double) -> Double {
            value <= 0.03928 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channel(red) + 0.7152 * channel(green) + 0.0722 * channel(blue)
    }
    var steps = 0
    while luminance() > 0.34, steps < 12 {
        red *= 0.84
        green *= 0.84
        blue *= 0.84
        steps += 1
    }
    return Color(.sRGB, red: red, green: green, blue: blue, opacity: 0.95)
}

/// Barras verticais por ferramenta: uma coluna por ferramenta do periodo em
/// ordem de uso, mesma forma do painel vertical por modelo com a cor por
/// ferramenta resolvida como nas series (desempate de vizinhanca).
struct VerticalToolBarChart: View {
    var store: UsageStore
    var panel: ChartPanel
    var range: ClosedRange<Date>
    /// Exportacao PNG: legenda fora do ScrollView (o ImageRenderer nao
    /// laid-outiza ScrollView).
    var isExport = false
    @Environment(\.colorScheme) private var colorScheme

    private struct Row: Identifiable {
        let tool: ToolID
        let tokens: Int
        var id: String { tool.rawValue }
    }

    var body: some View {
        let tools = Set(
            store.visibleTools(
                range: range, panel: panel,
                limit: VisibleLimits.tools(store.settings)))
        let totals = store.totalsByTool(range: range)
        // Regra unica de cor (Palette.toolColors): colunas batem com as series.
        let colorByTool = Palette.toolColors(
            for: tools, mode: panel.colorMode, settings: store.settings, scheme: colorScheme)
        // Colunas: as ferramentas que o painel desenha (mesma lista do contador
        // "N no grafico"), na ordem unica de uso.
        let drawn = store.drawnTools(panel: panel, range: range, limit: VisibleLimits.tools(store.settings))
        let rows: [Row] = store.toolsByUsage(drawn, range: range)
            .map { Row(tool: $0, tokens: totals[$0]?.total ?? 0) }
        if rows.isEmpty {
            Text("Nenhuma ferramenta com tokens neste período.")
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, minHeight: 240, alignment: .leading)
        } else {
            let maxValue = rows.map(\.tokens).max() ?? 0
            VStack(alignment: .leading, spacing: 14) {
                Chart(rows) { row in
                    let color = colorByTool[row.tool] ?? .accentColor
                    if panel.logScale {
                        BarMark(
                            x: .value("Ferramenta", row.tool.title),
                            yStart: .value("Base", 1.0),
                            yEnd: .value("Tokens", chartYValue(row.tokens, log: true))
                        )
                        .foregroundStyle(Palette.serieGradient(cor: color))
                        .annotation(position: .top, alignment: .center) {
                            valueLabel(row.tokens, color: color)
                        }
                        .cornerRadius(3)
                    } else {
                        BarMark(
                            x: .value("Ferramenta", row.tool.title),
                            y: .value("Tokens", row.tokens)
                        )
                        .foregroundStyle(Palette.serieGradient(cor: color))
                        .annotation(position: .top, alignment: .center) {
                            valueLabel(row.tokens, color: color)
                        }
                        .cornerRadius(3)
                    }
                }
                .chartLegend(.hidden)
                .chartYScale(
                    domain: verticalValueDomain(maxValue, log: panel.logScale),
                    type: panel.logScale ? .log : .linear
                )
                .chartXScale(domain: rows.map(\.tool.title))
                .modifier(PeopleYAxis(discreto: true))
                .modifier(BarCategoryAxis(count: rows.count))
                .chartPlotStyle { plot in
                    plot.frame(maxWidth: .infinity, minHeight: 260, maxHeight: .infinity)
                }
                // Linha de respiro entre os rotulos do eixo e a legenda; a
                // legenda manual comeca alinhada com o zero do eixo Y (mesmo
                // recuo das demais legendas) e usa a mesma cor das barras. O
                // controle fica fora da rolagem, no fim da linha.
                legendScroll(scrolls: !isExport) {
                    ForEach(rows) { row in
                        HStack(spacing: 5) {
                            Circle()
                                .fill(colorByTool[row.tool] ?? .accentColor)
                                .frame(width: 9, height: 9)
                            Text(row.tool.title)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
    }

    private func valueLabel(_ tokens: Int, color: Color) -> some View {
        Text(compact(tokens))
            .font(.caption2.monospacedDigit().weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(
                Capsule().fill(chipColor(color))
            )
            .help("\(tokens.formatted()) tokens")
    }
}
