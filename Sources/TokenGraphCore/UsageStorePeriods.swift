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
        slideCurrentPeriodIfNeeded()
        return customFrom...customTo
    }

    /// Periodos correntes reancoram sozinhos quando o dia (ou mes, ou ano) vira
    /// com o app aberto: sem isto, "Hoje" continuaria exibindo ontem ate a
    /// proxima recarga manual. Janelas moveis seguem deslizando so no refresh.
    func slideCurrentPeriodIfNeeded(now: Date = Date(), calendar: Calendar = .current) {
        guard let anchor = preset.currentStart(now, calendar: calendar),
              customFrom != anchor
        else { return }
        customTo = now
        customFrom = anchor
    }

    public func applyPreset(_ preset: PeriodPreset) {
        chipUndoOpen = false
        pushUndo()
        self.preset = preset
        if preset != .custom {
            let now = Date()
            customTo = now
            customFrom = Aggregation.range(preset: preset, from: now, to: now, now: now).lowerBound
        }
        clearAggregationCaches()
    }

    func slideCustomScalePanels(only panelID: UUID? = nil, now: Date = Date()) {
        for index in panels.indices {
            if let panelID, panels[index].id != panelID { continue }
            guard panels[index].usesCustomScale, panels[index].scalePreset != .custom else { continue }
            panels[index].scaleTo = now
            panels[index].scaleFrom = Aggregation.range(
                preset: panels[index].scalePreset,
                from: now,
                to: now,
                now: now
            ).lowerBound
        }
    }
}
