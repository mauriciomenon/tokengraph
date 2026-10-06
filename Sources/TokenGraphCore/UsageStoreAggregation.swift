import Foundation

extension UsageStore {
    func clearAggregationCaches() {
        periodToolsCache = nil
        totalsCache.removeAll()
        byToolCache.removeAll()
        bucketsCache.removeAll()
        modelsCache.removeAll()
        visibleToolsCache.removeAll()
        modelTotalCache.removeAll()
        temporalCoverageCache.removeAll()
        modelBucketsCache.removeAll()
        heatmapCache.removeAll()
        insightsCache.removeAll()
        modelInventoryCache.removeAll()
        modelHexesCache = nil
        disabledRawModelsCache = nil
        resolvedCache.removeAll()
        cumulativeCache.removeAll()
        skillStatsCache.removeAll()
    }

    /// Estatisticas de skill do PERIODO do painel, memoizadas como as demais
    /// agregacoes. A lista de eventos e carregada all-time (o cache de disco nao
    /// tem recorte); o corte por periodo acontece aqui, senao o painel mostrava
    /// o historico inteiro e ainda imprimia o periodo no rodape.
    public func skillStats(
        range: ClosedRange<Date>, kind: ChartKind, tools: Set<ToolID>? = nil
    ) -> [SkillUsageLoader.SkillStat] {
        access(keyPath: \.skillEvents)
        let selected = tools ?? Set(ToolID.allCases)
        let key = aggKey("skills", range, selected, "\(kind.rawValue)|\(tools == nil)")
        if let cached = skillStatsCache[key] { return cached }
        let disabledTools = Set(settings.disabledTools)
        let disabledModels = Set(settings.disabledModels.map(Aggregation.normalizedModel))
        let selectedNames = Set(selected.map(\.rawValue))
        let events = (skillEvents ?? []).filter {
            let tool = $0.tool == "mimocode" ? "mimo" : $0.tool
            return range.contains($0.date)
                && (tools == nil || selectedNames.contains(tool))
                && !disabledTools.contains(tool)
                && (disabledModels.isEmpty || !disabledModels.contains(Aggregation.normalizedModel($0.model)))
        }
        let value: [SkillUsageLoader.SkillStat]
        switch kind {
        case .skillByTool: value = SkillUsageLoader.statsByTool(events)
        case .skillByModel: value = SkillUsageLoader.statsByModel(events)
        default: value = SkillUsageLoader.statsBySkill(events)
        }
        skillStatsCache[key] = value
        return value
    }

    private func aggKey(
        _ kind: String, _ range: ClosedRange<Date>, _ tools: Set<ToolID>, _ extra: String = ""
    ) -> String {
        // Cache quente tambem precisa registrar as dependencias da view.
        access(keyPath: \.events)
        access(keyPath: \.settings)
        let toolKey = tools.map(\.rawValue).sorted().joined(separator: ",")
        return "\(kind)|\(range.lowerBound.timeIntervalSince1970)|"
            + "\(range.upperBound.timeIntervalSince1970)|\(toolKey)|\(extra)"
    }

    /// Eventos visiveis nos graficos de modelo: ferramentas ligadas e modelos
    /// nao desligados no seletor da sidebar (todos nascem ligados).
    var modelEvents: [TokenEvent] {
        guard !settings.disabledModels.isEmpty else { return activeEvents }
        let disabledRaw = disabledRawModelSet
        return activeEvents.filter { !disabledRaw.contains($0.model) }
    }

    /// Nomes crus cujo modelo normalizado esta desligado: comparar pelo cru
    /// evita normalizar evento a evento; a tabela e invalidada junto das
    /// agregacoes (muda com eventos e com disabledModels).
    var disabledRawModelSet: Set<String> {
        access(keyPath: \.events)
        access(keyPath: \.settings)
        if let cached = disabledRawModelsCache { return cached }
        let disabled = Set(settings.disabledModels.map(Aggregation.normalizedModel))
        var raw: Set<String> = []
        if !disabled.isEmpty {
            var normCache: [String: String] = [:]
            for event in activeEvents where !raw.contains(event.model) {
                let normalized: String
                if let hit = normCache[event.model] {
                    normalized = hit
                } else {
                    normalized = Aggregation.normalizedModel(event.model)
                    normCache[event.model] = normalized
                }
                if disabled.contains(normalized) {
                    raw.insert(event.model)
                }
            }
        }
        disabledRawModelsCache = raw
        return raw
    }

    public func totals(range: ClosedRange<Date>, tools: Set<ToolID>) -> TokenTotals {
        let key = aggKey("totals", range, tools)
        if let cached = totalsCache[key] { return cached }
        let value = Aggregation.totals(events: activeEvents, range: range, tools: tools)
        totalsCache[key] = value
        return value
    }

    /// Mesma selecao do painel, antes do corte Visivel; skills possuem outra fonte.
    public func temporalWarning(
        range: ClosedRange<Date>, tools: Set<ToolID>, modelsOnly: Bool = false
    ) -> String? {
        let key = aggKey("temporalCoverage", range, tools, "\(modelsOnly)")
        if let count = temporalCoverageCache[key] { return TokenEvent.temporalWarning(count: count) }
        let disabled = modelsOnly ? disabledRawModelSet : []
        let count = activeEvents.lazy.filter {
            range.contains($0.date) && tools.contains($0.tool)
                && !disabled.contains($0.model) && !$0.hasIndividualTimestamp
        }.count
        temporalCoverageCache[key] = count
        return TokenEvent.temporalWarning(count: count)
    }

    public func totalsByTool(range: ClosedRange<Date>) -> [ToolID: TokenTotals] {
        let key = aggKey("byTool", range, [])
        if let cached = byToolCache[key] { return cached }
        let value = Aggregation.totalsByTool(events: activeEvents, range: range)
        byToolCache[key] = value
        return value
    }

    public func inventoryByTool(range: ClosedRange<Date>) -> [ToolID: TokenTotals] {
        if range == self.range { return periodInventoryByTool }
        let key = aggKey("inventory", range, [])
        if let cached = byToolCache[key] { return cached }
        let value = Aggregation.totalsByTool(events: events, range: range)
        byToolCache[key] = value
        return value
    }

    public func plottedTools(in panel: ChartPanel, range: ClosedRange<Date>) -> Set<ToolID> {
        let selected = Set((panels.isEmpty ? panel.tools : sharedTools).filter { isToolEnabled($0, range: range) })
        guard panel.hideZeroTools else { return selected }
        let totals = totalsByTool(range: range)
        return Set(selected.filter { (totals[$0]?.total ?? 0) > 0 })
    }

    /// Ferramentas desenhadas no painel: as com consumo no periodo em ordem de
    /// uso, cortadas pelo numero de itens exibidos, mais as fixadas, que entram
    /// mesmo fora do corte (como os modelos fixados).
    public func visibleTools(
        range: ClosedRange<Date>, panel: ChartPanel, limit: Int
    ) -> [ToolID] {
        let pinned = panel.pinnedTools
        let key = aggKey(
            "ferramentas", range, plottedTools(in: panel, range: range),
            "\(limit)|\(panel.hideZeroTools)|" + pinned.map(\.rawValue).sorted().joined(separator: ",")
        )
        if let cached = visibleToolsCache[key] { return cached }
        let totals = totalsByTool(range: range)
        let ordenadas = plottedTools(in: panel, range: range).sorted {
            let left = totals[$0]?.total ?? 0
            let right = totals[$1]?.total ?? 0
            return left != right ? left > right : $0.title < $1.title
        }
        var value = Array(ordenadas.prefix(max(0, limit)))
        for tool in ordenadas where pinned.contains(tool) && !value.contains(tool) {
            value.append(tool)
        }
        visibleToolsCache[key] = value
        return value
    }

    public func buckets(
        range: ClosedRange<Date>, tools: Set<ToolID>, interval: SampleInterval? = nil
    ) -> [TimeBucket] {
        let key = aggKey("buckets", range, tools, interval?.rawValue ?? "auto")
        if let cached = bucketsCache[key] { return cached }
        let value = Aggregation.buckets(
            events: activeEvents, range: range, tools: tools, interval: interval)
        bucketsCache[key] = value
        return value
    }

    public func modelBars(
        range: ClosedRange<Date>, tools: Set<ToolID>, limit: Int, pinned: Set<String> = []
    ) -> [ModelStat] {
        let key = aggKey("models", range, tools, "\(limit)|" + pinned.cacheToken)
        if let cached = modelsCache[key] { return cached }
        let value = Aggregation.modelBars(
            events: modelEvents, range: range, tools: tools, limit: limit, pinned: pinned,
            periodTotal: totals(range: range, tools: tools).total
        )
        modelsCache[key] = value
        return value
    }

    /// Levantamento completo de modelos do periodo, sem corte nem limite.
    public func allModelStats(range: ClosedRange<Date>, tools: Set<ToolID>) -> [ModelStat] {
        let key = aggKey("allModels", range, tools)
        if let cached = modelsCache[key] { return cached }
        let value = Aggregation.allModelBars(events: modelEvents, range: range, tools: tools)
        modelsCache[key] = value
        return value
    }

    public func modelBuckets(
        range: ClosedRange<Date>, tools: Set<ToolID>, limit: Int, pinned: Set<String> = [],
        interval: SampleInterval? = nil
    ) -> [ModelPoint] {
        let key = aggKey(
            "modelBuckets", range, tools,
            "\(limit)|" + pinned.cacheToken + "|" + (interval?.rawValue ?? "auto"))
        if let cached = modelBucketsCache[key] { return cached }
        let topModels = Set(modelBars(range: range, tools: tools, limit: limit, pinned: pinned).map(\.name))
        let value = Aggregation.modelBuckets(
            events: modelEvents, range: range, tools: tools, topModels: topModels,
            interval: interval)
        modelBucketsCache[key] = value
        return value
    }

    public func denseBuckets(
        range: ClosedRange<Date>, tools: Set<ToolID>, interval: SampleInterval? = nil
    ) -> [TimeBucket] {
        let key = aggKey("denseBuckets", range, tools, interval?.rawValue ?? "auto")
        if let cached = bucketsCache[key] { return cached }
        let value = Aggregation.denseBuckets(
            from: buckets(range: range, tools: tools, interval: interval), range: range, tools: tools,
            interval: interval)
        bucketsCache[key] = value
        return value
    }

    /// Serie acumulada densa memoizada: o hover do painel cumulativo chama a
    /// cada movimento e nao pode refazer a enumeracao de datas por frame.
    public func denseCumulative(
        range: ClosedRange<Date>, tools: Set<ToolID>, interval: SampleInterval? = nil
    ) -> [(date: Date, tokens: Int)] {
        let key = aggKey("denseCumulative", range, tools, interval?.rawValue ?? "auto")
        if let cached = cumulativeCache[key] { return cached }
        let value = Aggregation.denseCumulative(
            from: buckets(range: range, tools: tools, interval: interval), range: range,
            interval: interval)
        cumulativeCache[key] = value
        return value
    }

    public func denseModelBuckets(
        range: ClosedRange<Date>, tools: Set<ToolID>, limit: Int, pinned: Set<String> = [],
        interval: SampleInterval? = nil
    ) -> [ModelPoint] {
        let key = aggKey(
            "denseModelBuckets", range, tools,
            "\(limit)|" + pinned.cacheToken + "|" + (interval?.rawValue ?? "auto"))
        if let cached = modelBucketsCache[key] { return cached }
        let points = modelBuckets(
            range: range, tools: tools, limit: limit, pinned: pinned, interval: interval)
        let value = Aggregation.denseModelPoints(
            from: points, range: range, models: Set(points.map(\.model)), interval: interval)
        modelBucketsCache[key] = value
        return value
    }

    /// Cores canonicas por modelo: atribuidas UMA vez sobre a ordem canonica
    /// (todos os eventos, sem filtro), para o mesmo modelo ter a mesma cor em
    /// qualquer grafico e na sidebar, independente de periodo ou filtros.
    public func canonicalModelHexes() -> [String: UInt32] {
        access(keyPath: \.events)
        if let cached = modelHexesCache { return cached }
        let hexes = Palette.distinctHexes(for: Aggregation.canonicalModelOrder(events: events))
        modelHexesCache = hexes
        return hexes
    }
    /// Soma de tokens dos modelos do periodo EXCLUINDO os desligados.
    /// ATENCAO: nao e o denominador do percentual dos paineis de modelo (o
    /// rotulo e "do TOTAL", sobre `totals.total`, que inclui desligado) e hoje
    /// nao tem consumidor em producao: e diagnostico.
    public func modelGrandTotal(range: ClosedRange<Date>, tools: Set<ToolID>) -> Int {
        let key = aggKey("modelTotal", range, tools)
        if let cached = modelTotalCache[key] { return cached }
        let value = Aggregation.modelGrandTotal(events: modelEvents, range: range, tools: tools)
        modelTotalCache[key] = value
        return value
    }

    /// Inventario por modelo normalizado do periodo: contagem de eventos, IN,
    /// OUT e TOTAL em um passe. Alimenta a secao Modelos da sidebar, que lista
    /// tambem os desligados (para religar), entao usa activeEvents e nao
    /// modelEvents.
    public func inventoryByModel(range: ClosedRange<Date>) -> [String: TokenTotals] {
        let key = aggKey("inventoryByModel", range, [])
        if let cached = modelInventoryCache[key] { return cached }
        let value = Aggregation.inventoryByModel(events: activeEvents, range: range, tools: Set(ToolID.allCases))
        modelInventoryCache[key] = value
        return value
    }

    public func heatmapCells(
        range: ClosedRange<Date>,
        tools: Set<ToolID>,
        maxColumns: Int = 52,
        intervalo: SampleInterval? = nil
    ) -> HeatmapResult {
        let columnHours =
            Aggregation.granularity(for: range) == .hour
            ? Aggregation.heatmapColumnHours(
                for: range, maxColumns: maxColumns, escolhido: intervalo) : 0
        let key = aggKey("heatmap", range, tools, "\(columnHours)")
        if let cached = heatmapCache[key] { return cached }
        let value = Aggregation.heatmapCells(
            events: activeEvents,
            range: range,
            tools: tools,
            maxColumns: maxColumns,
            intervalo: intervalo
        )
        heatmapCache[key] = value
        return value
    }

    public func insights(range: ClosedRange<Date>, tools: Set<ToolID>) -> HeatmapInsights {
        let dayStamp = Calendar.current.startOfDay(for: Date()).timeIntervalSince1970
        let key = aggKey("insights", range, tools, "\(dayStamp)")
        if let cached = insightsCache[key] { return cached }
        let value = Aggregation.insights(events: modelEvents, range: range, tools: tools)
        insightsCache[key] = value
        return value
    }

    public func resolvedRange(panel: ChartPanel) -> ClosedRange<Date> {
        let global = range
        let extra =
            "\(panel.id.uuidString)|\(panel.kind.rawValue)|\(panel.usesCustomScale)|\(panel.scalePreset.rawValue)|"
            + "\(panel.scaleFrom.timeIntervalSince1970)|\(panel.scaleTo.timeIntervalSince1970)|\(panel.bestFit)"
        var selectedPanel = panel
        selectedPanel.tools = panels.isEmpty ? panel.tools : sharedTools
        let key = aggKey("resolved", global, selectedPanel.tools, extra)
        if let cached = resolvedCache[key] { return cached }
        let value = Aggregation.resolvedRange(global: global, panel: selectedPanel, events: activeEvents)
        resolvedCache[key] = value
        return value
    }

}

extension Set where Element == String {
    /// Token para chave de cache: separador fora do alfabeto de nomes de
    /// modelo, para conjuntos como {"a","b"} e {"a,b"} nao colarem.
    var cacheToken: String {
        sorted().joined(separator: "\u{1F}")
    }
}
