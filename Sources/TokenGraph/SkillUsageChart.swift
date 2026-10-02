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
    /// carga assincrona; a lista sai inteira, com a altura do proprio conteudo.
    var isExport = false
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
            if let events = store.skillEvents {
                chart(for: events)
            } else if isExport {
                chart(for: [])
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity, minHeight: 140, alignment: .center)
            }
        }
        .task(id: store.redrawToken) {
            await store.ensureSkillEvents()
        }
    }

    private func chart(for events: [SkillEvent]) -> some View {
        let stats = store.skillStats(range: range, kind: panel.kind)
        return Group {
            if stats.isEmpty {
                Text("Nenhuma invocação de skill no período.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 140, alignment: .leading)
            } else {
                let hexes = Self.hexes(for: stats.map(\.name), kind: panel.kind, store: store)
                let limit = isExport ? stats.count : visibleCount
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
                        barRow(stat: stat, hexes: hexes, reference: reference)
                    }
                }
                .padding(.vertical, 4)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { altura in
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
                    if temMais {
                        Button {
                            store.settings.skillVisibleCount += pageSize
                            store.saveSettings()
                        } label: {
                            Label(
                                "Exibir mais \(min(pageSize, stats.count - visibleCount))",
                                systemImage: "chevron.down"
                            )
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
            }
        }
    }

    private func barRow(
        stat: SkillUsageLoader.SkillStat,
        hexes: [String: UInt32],
        reference: Int
    ) -> some View {
        let hex = hexes[stat.name] ?? Palette.fallbackModelHex
        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(stat.name)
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

    /// Mapa nome -> hex do painel. Skills por modelo usa o mapa canonico dos
    /// paineis de modelo (mesmo modelo, mesma cor em qualquer superficie); os
    /// demais usam a paleta deterministica da lista.
    static func hexes(for names: [String], kind: ChartKind, store: UsageStore) -> [String: UInt32] {
        var hexes: [String: UInt32]
        if kind == .skillByModel {
            hexes = store.canonicalModelHexes()
            let missing = names.filter { hexes[$0] == nil }
            if !missing.isEmpty {
                hexes.merge(Palette.distinctHexes(for: missing)) { current, _ in current }
            }
        } else if kind == .skillByTool {
            // Nome de FERRAMENTA: a cor sai da paleta de ferramentas (colecao
            // ativa do usuario), igual ao toggle da sidebar e as barras por
            // ferramenta. Antes caia na tabela de MODELOS, entao o painel pintava
            // a ferramenta com a cor de um modelo e ignorava a colecao.
            let ferramentas = names.compactMap { ToolID(rawValue: $0) }
            let cores = Palette.distinctToolHexes(for: ferramentas, settings: store.settings)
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
