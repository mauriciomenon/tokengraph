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
            limit: VisibleLimits.modelBars(store.settings),
            pinned: panel.pinnedModels
        )
        // Dominio explicito na ordem de USO dos dados: sem ele o Swift Charts
        // ordena eixo categorico alfabeticamente, ignorando a de utilizacao.
        if rows.isEmpty {
            Text("Nenhum modelo identificado atingiu o corte de 1% neste período.")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, minHeight: 240, alignment: .leading)
        } else {
            let maxValue = rows.map(\.tokens).max() ?? 0
            // Cores canonicas: o mesmo modelo tem a mesma cor em qualquer
            // superficie (graficos, sidebar, hover).
            let hexByModel = store.canonicalModelHexes()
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
                            Palette.modelGradient(hex: hexByModel[row.name] ?? Palette.fallbackModelHex)
                        )
                        .annotation(position: .top, alignment: .center) {
                            valueLabel(row.tokens, hex: hexByModel[row.name] ?? Palette.fallbackModelHex)
                        }
                        .cornerRadius(3)
                    } else {
                        BarMark(
                            x: .value("Modelo", row.name),
                            y: .value("Tokens", row.tokens)
                        )
                        .foregroundStyle(
                            Palette.modelGradient(hex: hexByModel[row.name] ?? Palette.fallbackModelHex)
                        )
                        .annotation(position: .top, alignment: .center) {
                            valueLabel(row.tokens, hex: hexByModel[row.name] ?? Palette.fallbackModelHex)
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
                .chartYAxis {
                    // Marcas DISCRETAS: grade tracejada sutil e rotulos
                    // espaçados o bastante para ler a escala de verdade (o
                    // automatico poe poucas marcas coladas).
                    AxisMarks(position: .leading, values: .automatic(desiredCount: 6)) { value in
                        AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [3, 3]))
                            .foregroundStyle(.secondary.opacity(0.35))
                        AxisTick().foregroundStyle(.secondary.opacity(0.6))
                        AxisValueLabel(anchor: .trailing) { peopleAxisText(value) }
                    }
                }
                .chartXAxis {
                    AxisMarks { value in
                        let name = value.as(String.self)
                        AxisValueLabel(
                            anchor: name == rows.first?.name ? .topLeading
                                : name == rows.last?.name ? .topTrailing : .top,
                            collisionResolution: .greedy(minimumSpacing: 6))
                    }
                }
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
                                .fill(Color(hex: hexByModel[row.name] ?? Palette.fallbackModelHex))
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

    /// Numero exibido mais as ferramentas fixadas, na ordem de uso: o pino entra
    /// mesmo fora do numero (sem isso o corte descartava justamente as fixadas).
    private static func linhas(_ todas: [Row], limite: Int, fixadas: Set<ToolID>) -> [Row] {
        var rows = Array(todas.prefix(limite))
        for row in todas where fixadas.contains(row.tool) {
            if !rows.contains(where: { $0.tool == row.tool }) { rows.append(row) }
        }
        return rows.sorted {
            if $0.tokens != $1.tokens { return $0.tokens > $1.tokens }
            return $0.tool.title < $1.tool.title
        }
    }

    var body: some View {
        let tools = Set(
            store.visibleTools(
                range: range, panel: panel,
                limit: VisibleLimits.tools(store.settings)))
        let totals = store.totalsByTool(range: range)
        let alphabetical = tools.sorted { $0.title < $1.title }
        // Mesma resolucao de cores do Linha/Barras por ferramenta (ordem
        // alfabetica), para as colunas baterem com as series.
        let colorByTool = Dictionary(
            uniqueKeysWithValues: zip(
                alphabetical.map(\.rawValue),
                Palette.distinctSeriesColors(
                    for: alphabetical,
                    mode: panel.colorMode,
                    settings: store.settings,
                    scheme: colorScheme
                )
            ))
        let todas: [Row] =
            tools
            .map { Row(tool: $0, tokens: totals[$0]?.total ?? 0) }
            .filter { $0.tokens > 0 }
            .sorted {
                if $0.tokens != $1.tokens { return $0.tokens > $1.tokens }
                return $0.tool.title < $1.tool.title
            }
        // Mesmo numero da lista de ferramentas da sidebar, com as FIXADAS
        // preservadas fora do numero (o pino entra no grafico por definicao).
        let rows = Self.linhas(
            todas, limite: VisibleLimits.tools(store.settings), fixadas: panel.pinnedTools)
        if rows.isEmpty {
            Text(
                todas.isEmpty
                    ? "Nenhuma ferramenta com tokens neste período."
                    : "Nenhuma ferramenta exibida neste painel."
            )
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, minHeight: 240, alignment: .leading)
        } else {
            let maxValue = rows.map(\.tokens).max() ?? 0
            VStack(alignment: .leading, spacing: 14) {
                Chart(rows) { row in
                    let color = colorByTool[row.tool.rawValue] ?? .accentColor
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
                .chartYAxis {
                    // Marcas DISCRETAS (mesma regra do verticais por modelo).
                    AxisMarks(position: .leading, values: .automatic(desiredCount: 6)) { value in
                        AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [3, 3]))
                            .foregroundStyle(.secondary.opacity(0.35))
                        AxisTick().foregroundStyle(.secondary.opacity(0.6))
                        AxisValueLabel(anchor: .trailing) { peopleAxisText(value) }
                    }
                }
                .chartXAxis {
                    AxisMarks { value in
                        let name = value.as(String.self)
                        AxisValueLabel(
                            anchor: name == rows.first?.tool.title ? .topLeading
                                : name == rows.last?.tool.title ? .topTrailing : .top,
                            collisionResolution: .greedy(minimumSpacing: 6))
                    }
                }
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
                                .fill(colorByTool[row.tool.rawValue] ?? .accentColor)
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
