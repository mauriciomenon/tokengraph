import Foundation

extension UsageStore {
    func clearAggregationCaches() {
        periodToolsCache = nil
        totalsCache.removeAll()
        byToolCache.removeAll()
        bucketsCache.removeAll()
        modelsCache.removeAll()
        modelTotalCache.removeAll()
        modelBucketsCache.removeAll()
        heatmapCache.removeAll()
        insightsCache.removeAll()
        resolvedCache.removeAll()
        cumulativeCache.removeAll()
    }

    private func aggKey(
        _ kind: String, _ range: ClosedRange<Date>, _ tools: Set<ToolID>, _ extra: String = ""
    ) -> String {
        let toolKey = tools.map(\.rawValue).sorted().joined(separator: ",")
        return "\(kind)|\(range.lowerBound.timeIntervalSince1970)|"
            + "\(range.upperBound.timeIntervalSince1970)|\(toolKey)|\(extra)"
    }

    public func totals(range: ClosedRange<Date>, tools: Set<ToolID>) -> TokenTotals {
        let key = aggKey("totals", range, tools)
        if let cached = totalsCache[key] { return cached }
        let value = Aggregation.totals(events: activeEvents, range: range, tools: tools)
        totalsCache[key] = value
        return value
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

    public func buckets(range: ClosedRange<Date>, tools: Set<ToolID>) -> [TimeBucket] {
        let key = aggKey("buckets", range, tools)
        if let cached = bucketsCache[key] { return cached }
        let value = Aggregation.buckets(events: activeEvents, range: range, tools: tools)
        bucketsCache[key] = value
        return value
    }

    public func modelBars(
        range: ClosedRange<Date>, tools: Set<ToolID>, limit: Int, pinned: Set<String> = []
    ) -> [ModelStat] {
        let key = aggKey("models", range, tools, "\(limit)|" + pinned.cacheToken)
        if let cached = modelsCache[key] { return cached }
        let value = Aggregation.modelBars(
            events: activeEvents, range: range, tools: tools, limit: limit, pinned: pinned
        )
        modelsCache[key] = value
        return value
    }

    /// Levantamento completo de modelos do periodo, sem corte nem limite.
    public func allModelStats(range: ClosedRange<Date>, tools: Set<ToolID>) -> [ModelStat] {
        let key = aggKey("allModels", range, tools)
        if let cached = modelsCache[key] { return cached }
        let value = Aggregation.allModelBars(events: activeEvents, range: range, tools: tools)
        modelsCache[key] = value
        return value
    }

    public func modelBuckets(
        range: ClosedRange<Date>, tools: Set<ToolID>, limit: Int, pinned: Set<String> = []
    ) -> [ModelPoint] {
        let key = aggKey("modelBuckets", range, tools, "\(limit)|" + pinned.cacheToken)
        if let cached = modelBucketsCache[key] { return cached }
        let topModels = Set(modelBars(range: range, tools: tools, limit: limit, pinned: pinned).map(\.name))
        let value = Aggregation.modelBuckets(events: activeEvents, range: range, tools: tools, topModels: topModels)
        modelBucketsCache[key] = value
        return value
    }

    public func denseBuckets(range: ClosedRange<Date>, tools: Set<ToolID>) -> [TimeBucket] {
        let key = aggKey("denseBuckets", range, tools)
        if let cached = bucketsCache[key] { return cached }
        let value = Aggregation.denseBuckets(from: buckets(range: range, tools: tools), range: range, tools: tools)
        bucketsCache[key] = value
        return value
    }

    /// Serie acumulada densa memoizada: o hover do painel cumulativo chama a
    /// cada movimento e nao pode refazer a enumeracao de datas por frame.
    public func denseCumulative(range: ClosedRange<Date>, tools: Set<ToolID>) -> [(date: Date, tokens: Int)] {
        let key = aggKey("denseCumulative", range, tools)
        if let cached = cumulativeCache[key] { return cached }
        let value = Aggregation.denseCumulative(from: buckets(range: range, tools: tools), range: range)
        cumulativeCache[key] = value
        return value
    }

    public func denseModelBuckets(
        range: ClosedRange<Date>, tools: Set<ToolID>, limit: Int, pinned: Set<String> = []
    ) -> [ModelPoint] {
        let key = aggKey("denseModelBuckets", range, tools, "\(limit)|" + pinned.cacheToken)
        if let cached = modelBucketsCache[key] { return cached }
        let points = modelBuckets(range: range, tools: tools, limit: limit, pinned: pinned)
        let value = Aggregation.denseModelPoints(from: points, range: range, models: Set(points.map(\.model)))
        modelBucketsCache[key] = value
        return value
    }

    public func modelGrandTotal(range: ClosedRange<Date>, tools: Set<ToolID>) -> Int {
        let key = aggKey("modelTotal", range, tools)
        if let cached = modelTotalCache[key] { return cached }
        let value = Aggregation.modelGrandTotal(events: activeEvents, range: range, tools: tools)
        modelTotalCache[key] = value
        return value
    }

    public func heatmapCells(
        range: ClosedRange<Date>,
        tools: Set<ToolID>,
        maxColumns: Int = 52
    ) -> HeatmapResult {
        let columnHours = Aggregation.granularity(for: range) == .hour
            ? Aggregation.heatmapColumnHours(for: range, maxColumns: maxColumns) : 0
        let key = aggKey("heatmap", range, tools, "\(columnHours)")
        if let cached = heatmapCache[key] { return cached }
        let value = Aggregation.heatmapCells(
            events: activeEvents,
            range: range,
            tools: tools,
            maxColumns: maxColumns
        )
        heatmapCache[key] = value
        return value
    }

    public func insights(range: ClosedRange<Date>, tools: Set<ToolID>) -> HeatmapInsights {
        let dayStamp = Calendar.current.startOfDay(for: Date()).timeIntervalSince1970
        let key = aggKey("insights", range, tools, "\(dayStamp)")
        if let cached = insightsCache[key] { return cached }
        let value = Aggregation.insights(events: activeEvents, range: range, tools: tools)
        insightsCache[key] = value
        return value
    }

    public func resolvedRange(panel: ChartPanel) -> ClosedRange<Date> {
        let global = range
        let extra = "\(panel.id.uuidString)|\(panel.usesCustomScale)|\(panel.scalePreset.rawValue)|"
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
