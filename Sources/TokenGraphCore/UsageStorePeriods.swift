import Foundation

/// Periodo global do app: aplicacao do preset, range estavel e reancoragem
/// dos periodos correntes.
extension UsageStore {
    /// Intervalo estável: para presets não-custom usa as datas travadas em applyPreset
    /// (deslizadas a cada refresh), para não derivar a cada frame e manter o cache válido.
    public var range: ClosedRange<Date> {
        if preset == .custom {
            return min(customFrom, customTo)...max(customFrom, customTo)
        }
        // Getter puro: este valor e lido em corpo de view, e escrever
        // `customFrom/customTo` aqui (como era antes) mudava estado durante a
        // atualizacao da tela e limpava todos os caches no meio da renderizacao.
        // A reancoragem de Hoje/Mes/Ano fica em `performRefresh`, que ja roda na
        // abertura, no botao Atualizar, na recarga de fundo e na virada do dia.
        return customFrom...customTo
    }

    /// Periodos correntes reancoram sozinhos quando o dia (ou mes, ou ano) vira
    /// com o app aberto: sem isto, "Hoje" continuaria exibindo ontem ate a
    /// proxima recarga manual. Janelas moveis seguem deslizando so no refresh.
    public func slideCurrentPeriodIfNeeded(now: Date = Date(), calendar: Calendar = .current) {
        if let anchor = preset.currentStart(now, calendar: calendar), customFrom != anchor {
            customTo = now
            customFrom = anchor
            if didSeedPanels { seedPanelsIfNeeded() }
        }
        var changed = false
        for index in panels.indices where panels[index].usesCustomScale {
            guard let anchor = panels[index].scalePreset.currentStart(now, calendar: calendar),
                  panels[index].scaleFrom != anchor else { continue }
            panels[index].scaleFrom = anchor
            panels[index].scaleTo = now
            changed = true
        }
        if changed { persistPanelLayout() }
    }

    /// Ancora a janela do preset movel atual em agora. Unico lugar dessa conta:
    /// escolha do preset, reabertura do app e desfazer.
    func anchorRollingPeriod(now: Date = Date()) {
        customTo = now
        customFrom = Aggregation.range(preset: preset, from: now, to: now, now: now).lowerBound
    }

    public func applyPreset(_ preset: PeriodPreset) {
        // O preset ativo de novo nao muda nada: sem isto ficava um desfazer vazio.
        guard preset != self.preset else { return }
        pushUndo()
        self.preset = preset
        if preset != .custom {
            anchorRollingPeriod()
        } else {
            if let savedFrom = settings.customPeriodFrom { customFrom = savedFrom }
            if let savedTo = settings.customPeriodTo { customTo = savedTo }
        }
        clearAggregationCaches()
        if didSeedPanels { seedPanelsIfNeeded() }
        persistPeriod()
    }

    /// Datas do periodo personalizado escolhidas na sidebar: guarda com undo
    /// e grava a escolha, que sobrevive a reabertura e a recargas de dados.
    /// "De" depois de "Até" arrasta o "Até" junto (e vice-versa): o periodo e
    /// sempre o escolhido. Antes a faixa era invertida em silencio e um "De"
    /// no futuro mostrava o passado.
    public func setCustomPeriodFrom(_ date: Date) {
        guard date != customFrom else { return }
        captureBeforeEdit()
        customFrom = date
        if customTo < date { customTo = date }
        if didSeedPanels { seedPanelsIfNeeded() }
        persistPeriod()
    }

    public func setCustomPeriodTo(_ date: Date) {
        guard date != customTo else { return }
        captureBeforeEdit()
        customTo = date
        if customFrom > date { customFrom = date }
        if didSeedPanels { seedPanelsIfNeeded() }
        persistPeriod()
    }

    /// Grava a escolha de periodo do usuario (preset e datas). O periodo nao
    /// volta ao padrao quando o app reabre ou recarrega dados: sem isto, o
    /// heatmap trocava de formato (diario/semanal) so por atualizar dados.
    func persistPeriod() {
        settings.periodPreset = preset
        // Presets correntes reancoram a cada leitura: gravar as datas do
        // preset aqui destruiria o periodo personalizado salvo do usuario.
        if preset == .custom {
            settings.customPeriodFrom = customFrom
            settings.customPeriodTo = customTo
        }
        saveSettings()
    }

    func slideCustomScalePanels(only panelID: UUID? = nil, now: Date = Date()) {
        for index in panels.indices {
            if let panelID, panels[index].id != panelID { continue }
            guard panels[index].usesCustomScale, panels[index].scalePreset != .custom else { continue }
            panels[index].scaleTo = now
            panels[index].scaleFrom =
                Aggregation.range(
                    preset: panels[index].scalePreset,
                    from: now,
                    to: now,
                    now: now
                ).lowerBound
        }
    }
}
