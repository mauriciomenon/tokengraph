import Foundation

extension UsageStore {
    /// Chaves que dependem so de eventos e filtros, nao do periodo nem do relogio.
    private static let eventFilterKeys: Set<String> = [
        "toolEvents", "activeEvents", "modelEvents", "disabledModels", "modelHexes", "originHexes"
    ]

    /// Invalida as agregacoes de uma vez. So roda em acoes e recargas (didSet
    /// de eventos, periodo e preferencias), nunca durante o desenho. Troca de
    /// periodo ou recarga sem dado novo conserva os filtros de eventos: refiltrar
    /// centenas de milhares de eventos so porque o periodo mudou e desperdicio.
    func clearAggregationCaches(keepingEventFilters: Bool = false) {
        if keepingEventFilters {
            memo = memo.filter { Self.eventFilterKeys.contains($0.key) }
        } else {
            memo.removeAll()
        }
        dataVersion &+= 1
    }

    /// Skills novas: so os agregados de skill (chave `skills|`) saem do cache.
    func clearSkillAggregations() {
        memo = memo.filter { !$0.key.hasPrefix(Self.skillKeyPrefix) }
        dataVersion &+= 1
    }

    static let skillKeyPrefix = "skills|"
    static let memoLimit = 512

    /// Unica porta do cache. Ler `dataVersion` registra a view como
    /// dependente dos dados mesmo quando o valor vem pronto do cache; sem
    /// isso a view nao redesenhava ao ligar/desligar algo na barra lateral.
    func memoized<Value>(_ key: String, _ compute: () -> Value) -> Value {
        _ = dataVersion
        if let cached = memo[key] as? Value { return cached }
        // Exportacao (data nova a cada vez) e escala propria criam chaves que nunca voltam: com o teto,
        // as agregacoes saem e sao refeitas sob demanda (mesmo resultado); os filtros de eventos ficam.
        // Conferido depois do calculo: agregacoes aninhadas inserem as delas durante ele.
        let value = compute()
        if memo.count >= Self.memoLimit { memo = memo.filter { Self.eventFilterKeys.contains($0.key) } }
        memo[key] = value
        return value
    }

    private func aggKey(
        _ kind: String, _ range: ClosedRange<Date>, _ tools: Set<ToolID>, _ extra: String = ""
    ) -> String {
        let toolKey = tools.map(\.rawValue).sorted().joined(separator: ",")
        return "\(kind)|\(range.lowerBound.timeIntervalSince1970)|"
            + "\(range.upperBound.timeIntervalSince1970)|\(toolKey)|\(extra)"
    }

    /// Estatisticas de skill do PERIODO do painel, memoizadas como as demais
    /// agregacoes. A lista de eventos e carregada all-time (o cache de disco nao
    /// tem recorte); o corte por periodo acontece aqui, senao o painel mostrava
    /// o historico inteiro e ainda imprimia o periodo no rodape.
    /// `focus`: nos paineis por ferramenta ou por modelo, a ferramenta (nome
    /// cru do evento) ou o modelo escolhido no seletor; o resultado passa a ser
    /// as skills dele, em ordem decrescente de chamadas.
    public func skillStats(
        range: ClosedRange<Date>, kind: ChartKind, tools: Set<ToolID>? = nil, focus: String? = nil
    ) -> [SkillUsageLoader.SkillStat] {
        let selected = tools ?? Set(ToolID.allCases)
        let extra = "\(kind.rawValue)|\(tools == nil)|\(focus ?? "")"
        return memoized(aggKey("skills", range, selected, extra)) {
            let disabledTools = Set(settings.disabledTools)
            let disabledModels = Set(settings.disabledModels.map(Aggregation.displayModelName))
            let selectedNames = Set(selected.map(\.rawValue))
            let events = (skillEvents ?? []).filter {
                let tool = $0.tool == "mimocode" ? "mimo" : $0.tool
                return range.contains($0.date)
                    && (tools == nil || selectedNames.contains(tool))
                    && !disabledTools.contains(tool)
                    && (disabledModels.isEmpty
                        || !disabledModels.contains(DeepSeekModelResolution.displayName($0.model, date: $0.date)))
            }
            switch (kind, focus) {
            case (.skillByTool, nil): return SkillUsageLoader.statsByTool(events)
            case (.skillByModel, nil): return SkillUsageLoader.statsByModel(events)
            case let (.skillByTool, ferramenta?):
                return SkillUsageLoader.statsBySkill(events.filter { $0.tool == ferramenta })
            case let (.skillByModel, modelo?):
                return SkillUsageLoader.statsBySkill(events.filter {
                    DeepSeekModelResolution.displayName($0.model, date: $0.date) == modelo
                })
            default: return SkillUsageLoader.statsBySkill(events)
            }
        }
    }

    /// Eventos das ferramentas ligadas na barra lateral, antes do filtro de
    /// origem: a secao Origem mostra o total das classes desligadas tambem.
    var toolEvents: [TokenEvent] {
        memoized("toolEvents") {
            let gatewayEnabled = settings.enabledTools.contains(ToolID.opencodex.rawValue)
            if settings.disabledTools.isEmpty && (gatewayEnabled || !eventTools.contains(.opencodex)) {
                return events
            }
            var disabled = Set(settings.disabledTools)
            if !gatewayEnabled { disabled.insert(ToolID.opencodex.rawValue) }
            return events.filter { !disabled.contains($0.tool.rawValue) }
        }
    }

    /// Eventos das ferramentas e origens ligadas na barra lateral. Toda agregacao usa isto.
    public var activeEvents: [TokenEvent] {
        let disabledOrigins = Set(settings.disabledOrigins.compactMap(UsageOrigin.Kind.init(rawValue:)))
        guard !disabledOrigins.isEmpty else { return toolEvents }
        return memoized("activeEvents") {
            toolEvents.filter { !disabledOrigins.contains($0.usageOrigin.kind) }
        }
    }

    /// Eventos visiveis nos graficos de modelo: ferramentas ligadas e modelos
    /// nao desligados no seletor da sidebar (todos nascem ligados).
    var modelEvents: [TokenEvent] {
        guard !settings.disabledModels.isEmpty else { return activeEvents }
        return memoized("modelEvents") {
            let disabled = disabledModelSet
            var cache: [String: String] = [:]
            return activeEvents.filter { !disabled.contains(Aggregation.cachedNormalizedModel($0, cache: &cache)) }
        }
    }

    /// Preferencias antigas por alias conservam seu alcance em todas as versoes
    /// daquele alias; preferencias novas por versao excluem apenas aquela versao.
    var disabledModelSet: Set<String> {
        memoized("disabledModels") {
            Aggregation.resolvedModelSelection(Set(settings.disabledModels), events: activeEvents)
        }
    }

    public func totals(range: ClosedRange<Date>, tools: Set<ToolID>) -> TokenTotals {
        memoized(aggKey("totals", range, tools)) {
            Aggregation.totals(events: activeEvents, range: range, tools: tools)
        }
    }

    public func totalsByTool(range: ClosedRange<Date>) -> [ToolID: TokenTotals] {
        memoized(aggKey("byTool", range, [])) {
            Aggregation.totalsByTool(events: activeEvents, range: range)
        }
    }

    /// Totais por ferramenta sem filtro de ferramenta ligada (inventario da sidebar).
    public func inventoryByTool(range: ClosedRange<Date>) -> [ToolID: TokenTotals] {
        memoized(aggKey("inventory", range, [])) {
            Aggregation.totalsByTool(events: events, range: range)
        }
    }

    /// Inventario do periodo global.
    public var periodInventoryByTool: [ToolID: TokenTotals] {
        inventoryByTool(range: range)
    }

    public func plottedTools(in panel: ChartPanel, range: ClosedRange<Date>) -> Set<ToolID> {
        let selected = Set((panels.isEmpty ? panel.tools : sharedTools).filter { isToolEnabled($0, range: range) })
        guard panel.hideZeroTools else { return selected }
        let totals = totalsByTool(range: range)
        return Set(selected.filter { (totals[$0]?.total ?? 0) > 0 })
    }

    /// Ferramentas em ordem de uso no periodo, empate pelo titulo. Unica regra de
    /// "ordem de uso": legenda, series, menu de fixar, corte do Visivel e sidebar
    /// (ToolOrder) concordam ate no desempate.
    public func toolsByUsage(_ tools: some Collection<ToolID>, range: ClosedRange<Date>) -> [ToolID] {
        let totals = totalsByTool(range: range)
        return ToolOrder.sorted(Array(tools), mode: .usage, custom: []) { totals[$0]?.total ?? 0 }
    }

    /// Ferramentas desenhadas no painel: as com consumo no periodo em ordem de
    /// uso, cortadas pelo numero de itens exibidos, mais as fixadas, que entram
    /// mesmo fora do corte (como os modelos fixados).
    public func visibleTools(
        range: ClosedRange<Date>, panel: ChartPanel, limit: Int
    ) -> [ToolID] {
        let pinned = panel.pinnedTools
        let plotted = plottedTools(in: panel, range: range)
        let key = aggKey(
            "ferramentas", range, plotted,
            "\(limit)|\(panel.hideZeroTools)|" + pinned.map(\.rawValue).sorted().joined(separator: ",")
        )
        return memoized(key) {
            let ordenadas = toolsByUsage(plotted, range: range)
            var value = Array(ordenadas.prefix(max(0, limit)))
            for tool in ordenadas where pinned.contains(tool) && !value.contains(tool) {
                value.append(tool)
            }
            return value
        }
    }

    public func buckets(
        range: ClosedRange<Date>, tools: Set<ToolID>, interval: SampleInterval? = nil
    ) -> [TimeBucket] {
        memoized(aggKey("buckets", range, tools, interval?.rawValue ?? "auto")) {
            Aggregation.buckets(events: activeEvents, range: range, tools: tools, interval: interval)
        }
    }

    public func modelBars(
        range: ClosedRange<Date>, tools: Set<ToolID>, limit: Int, pinned: Set<String> = []
    ) -> [ModelStat] {
        memoized(aggKey("models", range, tools, "\(limit)|" + pinned.cacheToken)) {
            Aggregation.modelBars(
                from: allModelStats(range: range, tools: tools),
                periodTotal: totals(range: range, tools: tools).total, limit: limit,
                pinned: Aggregation.resolvedModelSelection(pinned, events: modelEvents))
        }
    }

    /// Levantamento completo de modelos do periodo, sem corte nem limite.
    public func allModelStats(range: ClosedRange<Date>, tools: Set<ToolID>) -> [ModelStat] {
        memoized(aggKey("allModels", range, tools)) {
            Aggregation.allModelBars(events: modelEvents, range: range, tools: tools)
        }
    }

    /// Pontos por bloco de TODOS os modelos ligados, sem o corte do top N do
    /// periodo: o lider de um bloco pode ser um modelo pouco usado no total.
    public func allModelBuckets(
        range: ClosedRange<Date>, tools: Set<ToolID>, interval: SampleInterval?
    ) -> [ModelPoint] {
        memoized(aggKey("allModelBuckets", range, tools, interval?.rawValue ?? "auto")) {
            Aggregation.modelBuckets(
                events: modelEvents, range: range, tools: tools,
                topModels: Set(allModelStats(range: range, tools: tools).map(\.name)), interval: interval)
        }
    }

    public func modelBuckets(
        range: ClosedRange<Date>, tools: Set<ToolID>, limit: Int, pinned: Set<String> = [],
        interval: SampleInterval? = nil
    ) -> [ModelPoint] {
        let key = aggKey(
            "modelBuckets", range, tools,
            "\(limit)|" + pinned.cacheToken + "|" + (interval?.rawValue ?? "auto"))
        return memoized(key) {
            // Recorte do levantamento de todos os modelos (mesmos blocos e somas), sem novo passe.
            let topModels = Set(modelBars(range: range, tools: tools, limit: limit, pinned: pinned).map(\.name))
            return allModelBuckets(range: range, tools: tools, interval: interval)
                .filter { topModels.contains($0.model) }
        }
    }

    public func denseBuckets(
        range: ClosedRange<Date>, tools: Set<ToolID>, interval: SampleInterval? = nil
    ) -> [TimeBucket] {
        memoized(aggKey("denseBuckets", range, tools, interval?.rawValue ?? "auto")) {
            Aggregation.denseBuckets(
                from: buckets(range: range, tools: tools, interval: interval), range: range, tools: tools,
                interval: interval)
        }
    }

    /// Serie acumulada densa memoizada: o hover do painel cumulativo chama a
    /// cada movimento e nao pode refazer a enumeracao de datas por frame.
    public func denseCumulative(
        range: ClosedRange<Date>, tools: Set<ToolID>, interval: SampleInterval? = nil
    ) -> [(date: Date, tokens: Int)] {
        memoized(aggKey("denseCumulative", range, tools, interval?.rawValue ?? "auto")) {
            Aggregation.denseCumulative(
                from: buckets(range: range, tools: tools, interval: interval), range: range, interval: interval)
        }
    }

    public func denseModelBuckets(
        range: ClosedRange<Date>, tools: Set<ToolID>, limit: Int, pinned: Set<String> = [],
        interval: SampleInterval? = nil
    ) -> [ModelPoint] {
        let key = aggKey(
            "denseModelBuckets", range, tools,
            "\(limit)|" + pinned.cacheToken + "|" + (interval?.rawValue ?? "auto"))
        return memoized(key) {
            let points = modelBuckets(range: range, tools: tools, limit: limit, pinned: pinned, interval: interval)
            return Aggregation.denseModelPoints(
                from: points, range: range, models: Set(points.map(\.model)), interval: interval)
        }
    }

    /// Os tres abaixo alimentam graficos com hover: o body roda a cada movimento
    /// do mouse e nao pode refazer passes sobre os pontos do periodo por frame.

    /// Lider de cada bloco (modelo com mais tokens), entre todos os modelos ligados.
    public func leaderModelBuckets(
        range: ClosedRange<Date>, tools: Set<ToolID>, interval: SampleInterval?
    ) -> [ModelPoint] {
        memoized(aggKey("leaderModelBuckets", range, tools, interval?.rawValue ?? "auto")) {
            Aggregation.leaderPerBucket(allModelBuckets(range: range, tools: tools, interval: interval))
        }
    }

    /// Serie densa acumulada por modelo (painel "Acumulado por modelo").
    public func cumulativeModelBuckets(
        range: ClosedRange<Date>, tools: Set<ToolID>, limit: Int, pinned: Set<String> = [],
        interval: SampleInterval? = nil
    ) -> [ModelPoint] {
        let key = aggKey(
            "cumulativeModelBuckets", range, tools,
            "\(limit)|" + pinned.cacheToken + "|" + (interval?.rawValue ?? "auto"))
        return memoized(key) {
            Aggregation.cumulativeByModel(
                denseModelBuckets(range: range, tools: tools, limit: limit, pinned: pinned, interval: interval))
        }
    }

    /// Pontos do empilhado por modelo: os do top N mais "Outros" com o resto de cada bloco.
    public func stackedModelPoints(
        range: ClosedRange<Date>, tools: Set<ToolID>, limit: Int, pinned: Set<String> = [],
        interval: SampleInterval? = nil
    ) -> [ModelPoint] {
        let key = aggKey(
            "stackedModelPoints", range, tools,
            "\(limit)|" + pinned.cacheToken + "|" + (interval?.rawValue ?? "auto"))
        return memoized(key) {
            let top = modelBuckets(range: range, tools: tools, limit: limit, pinned: pinned, interval: interval)
            return top + Aggregation.otherModelPoints(
                shown: top, buckets: buckets(range: range, tools: tools, interval: interval))
        }
    }

    /// Cores canonicas por modelo: atribuidas UMA vez sobre a ordem canonica
    /// (todos os eventos, sem filtro), para o mesmo modelo ter a mesma cor em
    /// qualquer grafico e na sidebar, independente de periodo ou filtros.
    public func canonicalModelHexes() -> [String: UInt32] {
        memoized("modelHexes") {
            Palette.distinctHexes(for: Aggregation.canonicalModelOrder(events: events))
        }
    }

    /// Hex de qualquer serie de modelo: unica porta de cor por modelo. Tabela
    /// canonica primeiro; fora dela ("Outros", modelo visto so em skills) o tom
    /// natural do proprio nome, que nao depende de quais itens estao na tela.
    public func modelHex(_ name: String) -> UInt32 {
        if let hex = canonicalModelHexes()[name] { return hex }
        return memoized("modelHex|" + name) {
            Palette.distinctHexes(for: [name])[name] ?? Palette.fallbackModelHex
        }
    }

    /// Inventario por modelo normalizado do periodo: contagem de eventos, IN,
    /// OUT e TOTAL em um passe. Alimenta a secao Modelos da sidebar, que lista
    /// tambem os desligados (para religar), entao usa activeEvents e nao
    /// modelEvents.
    public func inventoryByModel(range: ClosedRange<Date>) -> [String: TokenTotals] {
        memoized(aggKey("inventoryByModel", range, [])) {
            Aggregation.inventoryByModel(events: activeEvents, range: range, tools: Set(ToolID.allCases))
        }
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
        return memoized(aggKey("heatmap", range, tools, "\(columnHours)")) {
            Aggregation.heatmapCells(
                events: activeEvents, range: range, tools: tools, maxColumns: maxColumns, intervalo: intervalo)
        }
    }

    public func insights(range: ClosedRange<Date>, tools: Set<ToolID>) -> HeatmapInsights {
        // A janela recente ancora em min(agora, fim): com o fim no futuro ela anda com o relogio, entao
        // a chave leva a hora atual; com o fim no passado a ancora e fixa.
        let agora = Date()
        // Hora LOCAL (fusos de meia hora viram o dia no meio da hora UTC).
        let local = agora.timeIntervalSince1970 + Double(TimeZone.current.secondsFromGMT(for: agora))
        let ancora = range.upperBound > agora ? Int(local / 3_600) : 0
        return memoized(aggKey("insights", range, tools, "\(ancora)")) {
            Aggregation.insights(events: modelEvents, range: range, tools: tools)
        }
    }

    public func resolvedRange(panel: ChartPanel) -> ClosedRange<Date> {
        let global = range
        let extra =
            "\(panel.id.uuidString)|\(panel.kind.rawValue)|\(panel.usesCustomScale)|\(panel.scalePreset.rawValue)|"
            + "\(panel.scaleFrom.timeIntervalSince1970)|\(panel.scaleTo.timeIntervalSince1970)|\(panel.bestFit)"
        var selectedPanel = panel
        selectedPanel.tools = panels.isEmpty ? panel.tools : sharedTools
        return memoized(aggKey("resolved", global, selectedPanel.tools, extra)) {
            Aggregation.resolvedRange(global: global, panel: selectedPanel, events: activeEvents)
        }
    }
}

extension Set where Element == String {
    /// Token para chave de cache: separador fora do alfabeto de nomes de
    /// modelo, para conjuntos como {"a","b"} e {"a,b"} nao colarem.
    var cacheToken: String {
        sorted().joined(separator: "\u{1F}")
    }
}
