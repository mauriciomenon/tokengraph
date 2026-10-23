import AppKit
import Charts
import SwiftUI
import TokenGraphCore

extension HeatmapView {
    /// Lista de modelos DENTRO da area do grafico, no estilo do slopmeter:
    /// cartao translucido e discreto sobreposto a grade. Nenhum dado e
    /// perdido — as duas listas (Mais usados e Uso recente quando nao
    /// redundante) continuam completas; as sequencias ficam fora, abaixo.
    func heatmapModelsOverlay(_ info: HeatmapInsights) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if !info.topModels.isEmpty {
                heatmapModelsColumn("Mais usados", info.topModels)
            }
            if !info.recentIsRedundant {
                heatmapModelsColumn(
                    "Uso recente (\(info.recentWindowDays == 1 ? "1 dia" : "\(info.recentWindowDays) dias"))",
                    info.recentModels)
            }
        }
        .padding(8)
        .background(
            // Material nao renderiza no export: fundo solido do tema la; no PNG
            // sem tema o cartao fica sem fundo, como o resto da imagem.
            isExport
                ? (exportTransparente ? AnyShapeStyle(Color.clear) : AnyShapeStyle(ajustes.theme.card))
                : AnyShapeStyle(.ultraThinMaterial),
            in: RoundedRectangle(cornerRadius: 8)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(ajustes.theme.cardBorder, lineWidth: 0.5)
        )
        .padding(EdgeInsets(top: 20, leading: 8, bottom: 8, trailing: 8))
    }

    /// Cartao do mouse over: bloco, modelos e ferramentas mais usados NAQUELE
    /// bloco, no limite de Settings. O conteudo vem da propria celula (mesma
    /// passada da grade): refazer a janela por fora dava outro conjunto, porque a
    /// celula e a interseccao da coluna com a faixa de hora do dia.
    private func hoverToolColors(scheme: ColorScheme) -> [ToolID: Color] {
        Palette.toolColors(for: tools, mode: colorMode, settings: settings, scheme: scheme)
    }

    func heatmapHoverCard(_ celula: HeatmapCell, maxColumns: Int, scheme: ColorScheme) -> some View {
        let limite = max(1, min(settings.heatmapHoverTop, HeatmapHover.maximumEntries))
        let modelos = Array(celula.hover.models.prefix(limite))
        let ferramentas = Array(celula.hover.tools.prefix(limite))
        // Cores resolvidas sobre as ferramentas do PAINEL em ordem alfabetica,
        // como nas legendas e no hover dos outros graficos. Resolver sobre o
        // subconjunto da celula dava variante diferente para a MESMA ferramenta
        // (a cor depende da ordem e dos vizinhos do conjunto).
        let coresPorFerramenta = hoverToolColors(scheme: scheme)
        let inicio = celula.spanStart ?? Calendar.current.startOfDay(for: celula.date)
        return VStack(alignment: .leading, spacing: 4) {
            // Grade de horas: o periodo real da coluna. Arredondar para 6 h mostrava
            // 00:00 na coluna das 04h.
            Text(
                Aggregation.granularity(for: range) == .hour
                    && celula.spanStart != nil && celula.spanEnd != nil
                    ? Aggregation.heatmapSpanLabel(start: inicio, end: celula.spanEnd ?? inicio)
                    : Aggregation.hoverLabel(inicio, range: range, interval: intervaloDoRotulo(maxColumns: maxColumns)))
                .font(.system(size: 11, weight: .semibold))
            if modelos.isEmpty && ferramentas.isEmpty {
                Text("Sem uso neste bloco").font(.system(size: 11)).foregroundStyle(.secondary)
            }
            if !modelos.isEmpty {
                Text("Modelos").font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
                ForEach(modelos, id: \.name) { modelo in
                    HStack(spacing: 6) {
                        SeriesDot(color: Color(hex: store.modelHex(modelo.name)))
                        // O cartao tem a largura do conteudo: um nome comprido (dado ruim da fonte) nao pode
                        // esticar o cartao. A camada dele nao recebe o mouse, entao nao ha dica com o nome inteiro.
                        Text(modelo.name.count > 42 ? String(modelo.name.prefix(40)) + "…" : modelo.name)
                            .font(.system(size: 11))
                            .foregroundStyle(ajustes.theme.text)
                            .lineLimit(1).fixedSize(horizontal: true, vertical: false)
                        Spacer(minLength: 8)
                        Text(compact(modelo.tokens)).font(.system(size: 11))
                    }
                }
            }
            if !ferramentas.isEmpty {
                Text("Ferramentas").font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
                ForEach(ferramentas, id: \.name) { item in
                    HStack(spacing: 6) {
                        SeriesDot(
                            color: ToolID(rawValue: item.name).flatMap { coresPorFerramenta[$0] }
                                ?? ajustes.theme.text)
                        Text(ToolID(rawValue: item.name)?.title ?? item.name).font(.system(size: 11))
                            .foregroundStyle(ajustes.theme.text)
                            .lineLimit(1).fixedSize(horizontal: true, vertical: false)
                        Spacer(minLength: 8)
                        Text(compact(item.tokens)).font(.system(size: 11))
                    }
                }
            }
        }
        .padding(8)
        // Largura do CONTEUDO com folga de 8 pt (o padding), nunca a largura
        // toda do painel: a overlay propoe a area inteira e o Spacer das linhas
        // aceita, esticando o cartao de ponta a ponta.
        .fixedSize(horizontal: true, vertical: false)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(ajustes.theme.cardBorder, lineWidth: 0.5))
        .shadow(radius: 2)
    }

    /// Rotulo do bloco: hora (passo da coluna) na grade horaria, dia fora dela.
    private func intervaloDoRotulo(maxColumns: Int) -> SampleInterval {
        guard Aggregation.granularity(for: range) == .hour else { return .days1 }
        let colunaHoras = Aggregation.heatmapColumnHours(
            for: range, maxColumns: maxColumns, calendar: .current, escolhido: intervalo)
        return colunaHoras <= 1 ? .hours1 : (colunaHoras <= 6 ? .hours6 : .hours12)
    }

    private func heatmapModelsColumn(_ title: String, _ models: [ModelStat]) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            ForEach(Array(models.prefix(4).enumerated()), id: \.offset) { _, stat in
                HStack(spacing: 6) {
                    Text(stat.name)
                        .font(.caption2)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text(compact(stat.tokens))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    func streakInsights(_ info: HeatmapInsights) -> some View {
        HStack(alignment: .top, spacing: 24) {
            insightBlock("Maior sequência", info.longestStreak == 1 ? "1 dia" : "\(info.longestStreak) dias")
            insightBlock("Sequência atual", info.currentStreak == 1 ? "1 dia" : "\(info.currentStreak) dias")
        }
    }

    func bannerMetric(_ title: String, _ value: Int) -> some View {
        VStack(alignment: .trailing, spacing: 2) {
            Text(title)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
            Text(compact(value))
                .font(.title3.monospacedDigit().weight(.semibold))
        }
    }

    private func insightBlock(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
            Text(value)
                .font(.subheadline.weight(.semibold))
                .textSelection(.enabled)
        }
    }
}
