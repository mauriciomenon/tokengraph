import Charts
import SwiftUI
import TokenGraphCore

/// Grafico de barras horizontais com a contagem de chamadas de cada skill.
/// Mesmo estilo do Barras por modelo: capsula 7pt, modelGradient, tooltip.
/// Paginado em 12 itens com botao "Exibir mais 15".
struct SkillUsageChart: View {
    var store: UsageStore
    var panel: ChartPanel
    var range: ClosedRange<Date>
    /// PNG: sem ScrollView (o ImageRenderer nao renderiza) e sem espera pela
    /// carga assincrona; as linhas do Visivel saem com a altura do proprio conteudo.
    var isExport = false
    /// Esquema do tema (o do PNG no export): ferramenta escura clareia nos temas escuros.
    @Environment(\.colorScheme) private var colorScheme
    private let pageSize = 12
    /// Altura real da lista, medida no layout: a estimativa por passo fixo
    /// deixava folga entre a ultima linha e o botao de exibir mais.
    @State private var measuredListHeight: CGFloat = 0

    /// Linhas exibidas: mesmo numero do controle "Visivel" no cabecalho do
    /// painel. O teto de 12 vale para o CONTROLE, nao para o desenho: o botao de
    /// exibir mais soma 12 a cada clique e a lista precisa crescer, senao o
    /// botao ficaria sem efeito.
    private var visibleCount: Int {
        VisibleLimits.skills(store.settings)
    }

    /// Passo vertical de uma linha da lista (rotulo + capsula + espaco).
    private static let rowPitch: CGFloat = 31

    var body: some View {
        Group {
            if store.skillEvents != nil || isExport {
                chart
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity, minHeight: 140, alignment: .center)
            }
        }
        // Uma vez por vida da view (o redesenho ja recria a view); a recarga traz as skills sozinha.
        .task {
            await store.ensureSkillEvents()
        }
    }

    private var chart: some View {
        // Com uma ferramenta ou um modelo escolhido no seletor, as barras sao as
        // skills dele (cores de skill); sem escolha, o total por ferramenta ou modelo.
        let foco = Self.activeFocus(store: store, panel: panel, range: range)
        let stats = store.skillStats(range: range, kind: panel.kind, tools: store.sharedTools, focus: foco)
        let tipoDasBarras: ChartKind = foco == nil ? panel.kind : .skillUsage
        return Group {
            if stats.isEmpty {
                Text("Nenhuma invocação de skill no período.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 140, alignment: .leading)
            } else {
                let hexes = Self.hexes(
                    for: stats.map(\.name), kind: tipoDasBarras, store: store, scheme: colorScheme)
                // PNG igual a tela: as mesmas linhas do controle Visivel. Antes o
                // export saia com a lista inteira (centenas de skills).
                let limit = visibleCount
                let shown = Array(stats.prefix(limit))
                let reference = max(stats.first?.calls ?? 0, 1)
                // Altura pelo conteudo: com poucos itens o painel encolhe em
                // vez de deixar uma area vazia embaixo. Acima do teto a lista
                // rola, que e o caso das muitas skills.
                let temMais = !isExport && stats.count > visibleCount
                // O botao de expandir fica FORA da rolagem, sempre visivel como
                // no resto do app; antes ele era o ultimo item da lista e so
                // aparecia depois de rolar ate o fim.
                let alturaBotao: CGFloat = temMais ? 34 : 0
                let tetoLista = 420 - alturaBotao
                let estimativa = CGFloat(shown.count) * Self.rowPitch + 14
                let list = VStack(alignment: .leading, spacing: 4) {
                    ForEach(shown) { stat in
                        barRow(stat: stat, hexes: hexes, reference: reference, kind: tipoDasBarras)
                    }
                }
                .padding(.vertical, 4)
                .onGeometryChange(for: CGFloat.self) {
                    $0.size.height
                } action: { altura in
                    measuredListHeight = altura
                }
                VStack(alignment: .leading, spacing: 8) {
                    if isExport {
                        list
                    } else {
                        ScrollView(.vertical, showsIndicators: false) { list }
                            .frame(
                                height: min(
                                    max(measuredListHeight > 0 ? measuredListHeight : estimativa, 120),
                                    tetoLista))
                    }
                    if temMais { moreButton(total: stats.count) }
                }
            }
        }
    }

    private func moreButton(total: Int) -> some View {
        Button {
            store.perform { store.settings.skillVisibleCount += pageSize }
        } label: {
            Label("Exibir mais \(min(pageSize, total - visibleCount))", systemImage: "chevron.down")
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
    }

    private func barRow(
        stat: SkillUsageLoader.SkillStat,
        hexes: [String: UInt32],
        reference: Int,
        kind: ChartKind
    ) -> some View {
        let hex = hexes[stat.name] ?? Palette.fallbackModelHex
        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                // Ferramenta com o nome do app (Claude Code, Codex), nao o id interno.
                Text(Self.focusTitle(stat.name, kind: kind))
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 12)
                Text("\(stat.calls)")
                    .monospacedDigit()
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .font(.caption)
            GeometryReader { geo in
                // Capsula relativa a maior skill, igual ao Barras por modelo.
                let fraction = Double(stat.calls) / Double(max(reference, 1))
                Capsule().fill(Color(hex: hex).opacity(0.12))
                Capsule().fill(
                    Palette.modelGradient(
                        hex: hex,
                        from: .trailing,
                        to: .leading
                    )
                )
                .frame(width: geo.size.width * min(1, max(0, fraction)))
            }
            .frame(height: 7)
        }
        .help("\(stat.name): \(stat.calls) invocações")
    }

    /// Opcoes do seletor: ferramentas (ou modelos) com chamadas no periodo, da
    /// que mais chamou para a que menos chamou.
    static func focusOptions(
        store: UsageStore, panel: ChartPanel, range: ClosedRange<Date>
    ) -> [SkillUsageLoader.SkillStat] {
        guard panel.kind == .skillByTool || panel.kind == .skillByModel else { return [] }
        return store.skillStats(range: range, kind: panel.kind, tools: store.sharedTools)
    }

    /// Escolha do seletor que ainda vale no periodo; sumiu do periodo, volta a "Todas".
    static func activeFocus(store: UsageStore, panel: ChartPanel, range: ClosedRange<Date>) -> String? {
        guard let foco = panel.skillFocus else { return nil }
        return focusOptions(store: store, panel: panel, range: range).contains { $0.name == foco } ? foco : nil
    }

    /// Nome da ferramenta como no resto do app (Claude Code, Cursor Agent...); modelo fica como esta.
    static func focusTitle(_ nome: String, kind: ChartKind) -> String {
        guard kind == .skillByTool else { return nome }
        return ToolID(rawValue: nome == "mimocode" ? "mimo" : nome)?.title ?? nome
    }

    /// Mapa nome -> hex do painel. Skills por modelo usa o mapa canonico dos
    /// paineis de modelo (mesmo modelo, mesma cor em qualquer superficie); os
    /// demais usam a paleta deterministica da lista.
    static func hexes(
        for names: [String], kind: ChartKind, store: UsageStore, scheme: ColorScheme
    ) -> [String: UInt32] {
        var hexes: [String: UInt32]
        if kind == .skillByModel {
            // Regra unica de cor de modelo (store.modelHex): modelo visto so em
            // skills tem cor fixa, independente de quais outros faltam na tabela.
            hexes = Dictionary(uniqueKeysWithValues: names.map { ($0, store.modelHex($0)) })
        } else if kind == .skillByTool {
            // Nome de FERRAMENTA: a cor sai da paleta de ferramentas (colecao
            // ativa do usuario), igual ao toggle da sidebar e as barras por
            // ferramenta. Antes caia na tabela de MODELOS, entao o painel pintava
            // a ferramenta com a cor de um modelo e ignorava a colecao.
            let ferramentas = names.compactMap { ToolID(rawValue: $0) }
            let cores = Palette.drawnToolHexes(for: ferramentas, settings: store.settings, scheme: scheme)
            hexes = [:]
            for (indice, ferramenta) in ferramentas.enumerated() where indice < cores.count {
                hexes[ferramenta.rawValue] = cores[indice]
            }
            let faltantes = names.filter { hexes[$0] == nil }
            if !faltantes.isEmpty {
                hexes.merge(Palette.distinctHexes(for: faltantes)) { current, _ in current }
            }
        } else {
            hexes = Palette.distinctHexes(for: names)
        }
        return protectedHexes(hexes, names: names)
    }

    /// Segunda barreira da regra "nunca rosa em destaque": a paleta ja nasce
    /// sem a faixa rosa (Palette.dePinked), e aqui qualquer rosa vindo de fora
    /// troca com a primeira cor valida fora do topo.
    static func protectedHexes(_ hexes: [String: UInt32], names: [String]) -> [String: UInt32] {
        var hexes = hexes
        let safeCount = 5
        for name in names.prefix(safeCount) {
            guard let hex = hexes[name], Palette.isPinkHex(hex) else { continue }
            if let swapName = names.dropFirst(safeCount).first(where: { candidate in
                guard let candidateHex = hexes[candidate] else { return false }
                return !Palette.isPinkHex(candidateHex)
            }), let swapHex = hexes[swapName] {
                hexes[name] = swapHex
                hexes[swapName] = hex
            } else {
                hexes[name] = Palette.dePinked(hex)
            }
        }
        return hexes
    }

}
