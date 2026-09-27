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
            content()
                .padding(.leading, 48)
        }
    } else {
        content()
            .padding(.leading, 48)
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
            range: range, tools: tools, limit: store.settings.modelBarLimit, pinned: panel.pinnedModels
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
                    AxisMarks(position: .leading) { value in
                        AxisGridLine()
                        AxisTick()
                        AxisValueLabel { peopleAxisText(value) }
                    }
                }
                .chartXAxis {
                    AxisMarks { _ in
                        AxisValueLabel()
                    }
                }
                .chartPlotStyle { plot in
                    plot.frame(maxWidth: .infinity, minHeight: 260, maxHeight: .infinity)
                }
                // Linha de respiro entre os rotulos do eixo e a legenda; a
                // legenda manual comeca alinhada com o zero do eixo Y (mesmo
                // recuo das demais legendas) e usa as mesmas cores das barras.
                legendScroll(scrolls: !isExport) {
                    HStack(spacing: 14) {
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
                Capsule().fill(Color(hex: hex).opacity(0.9))
            )
            .help("\(tokens.formatted()) tokens")
    }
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
        let tools = store.plottedTools(in: panel, range: range)
        let totals = store.totalsByTool(range: range)
        let alphabetical = tools.sorted { $0.title < $1.title }
        // Mesma resolucao de cores do Linha/Barras por ferramenta (ordem
        // alfabetica), para as colunas baterem com as series.
        let colorByTool = Dictionary(uniqueKeysWithValues: zip(
            alphabetical.map(\.rawValue),
            Palette.distinctSeriesColors(
                for: alphabetical,
                mode: panel.colorMode,
                settings: store.settings,
                scheme: colorScheme
            )
        ))
        let rows: [Row] = tools
            .map { Row(tool: $0, tokens: totals[$0]?.total ?? 0) }
            .filter { $0.tokens > 0 }
            .sorted {
                if $0.tokens != $1.tokens { return $0.tokens > $1.tokens }
                return $0.tool.title < $1.tool.title
            }
        if rows.isEmpty {
            Text("Nenhuma ferramenta com tokens neste período.")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, minHeight: 240, alignment: .leading)
        } else {
            let maxValue = rows.map(\.tokens).max() ?? 0
            let colorByTool = Dictionary(
                uniqueKeysWithValues: rows.map { row in
                    (row.tool.rawValue, Palette.color(for: row.tool, settings: store.settings))
                }
            )
            VStack(alignment: .leading, spacing: 14) {
                Chart(rows) { row in
                    let color = colorByTool[row.tool.rawValue] ?? .accentColor
                    if panel.logScale {
                        BarMark(
                            x: .value("Ferramenta", row.tool.title),
                            yStart: .value("Base", 1.0),
                            yEnd: .value("Tokens", chartYValue(row.tokens, log: true))
                        )
                        .foregroundStyle(color.gradient)
                        .annotation(position: .top, alignment: .center) {
                            valueLabel(row.tokens, color: color)
                        }
                        .cornerRadius(3)
                    } else {
                        BarMark(
                            x: .value("Ferramenta", row.tool.title),
                            y: .value("Tokens", row.tokens)
                        )
                        .foregroundStyle(color.gradient)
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
                    AxisMarks(position: .leading) { value in
                        AxisGridLine()
                        AxisTick()
                        AxisValueLabel { peopleAxisText(value) }
                    }
                }
                .chartXAxis {
                    AxisMarks { _ in
                        AxisValueLabel()
                    }
                }
                .chartPlotStyle { plot in
                    plot.frame(maxWidth: .infinity, minHeight: 260, maxHeight: .infinity)
                }
                // Linha de respiro entre os rotulos do eixo e a legenda; a
                // legenda manual comeca alinhada com o zero do eixo Y (mesmo
                // recuo das demais legendas) e usa a mesma cor das barras.
                legendScroll(scrolls: !isExport) {
                    HStack(spacing: 14) {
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
    }

    private func valueLabel(_ tokens: Int, color: Color) -> some View {
        Text(compact(tokens))
            .font(.caption2.monospacedDigit().weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(
                Capsule().fill(color.opacity(0.9))
            )
            .help("\(tokens.formatted()) tokens")
    }
}
