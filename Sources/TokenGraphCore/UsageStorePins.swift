import Foundation

/// Situacao de um item fixado no painel, para o menu nao listar todos os
/// fixados como se tivessem o mesmo efeito.
public enum PinState: Sendable, Equatable {
    /// So aparece no grafico porque esta fixado.
    case needed
    /// Apareceria mesmo sem fixar: soltar nao muda o grafico.
    case alreadyShown
    /// Sem dados no periodo, ferramenta desligada ou modelo desligado.
    case noData
}

public struct PinEntry: Sendable, Equatable {
    public let name: String
    public let state: PinState
}

extension UsageStore {
    /// Fixados de modelo com o efeito real no grafico do painel.
    public func modelPinEntries(panel: ChartPanel, range: ClosedRange<Date>, limit: Int) -> [PinEntry] {
        let pinned = displayPinnedModels(in: panel)
        guard !pinned.isEmpty else { return [] }
        let tools = plottedTools(in: panel, range: range)
        let semFixar = Set(modelBars(range: range, tools: tools, limit: limit).map(\.name))
        let comFixar = Set(modelBars(range: range, tools: tools, limit: limit, pinned: pinned).map(\.name))
        return pinned.sorted().map { name in
            PinEntry(name: name, state: Self.pinState(name, withoutPins: semFixar, withPins: comFixar))
        }
    }

    /// Fixados de ferramenta com o efeito real no grafico do painel.
    public func toolPinEntries(panel: ChartPanel, range: ClosedRange<Date>, limit: Int) -> [PinEntry] {
        guard !panel.pinnedTools.isEmpty else { return [] }
        var semPinos = panel
        semPinos.pinnedTools = []
        let semFixar = Set(visibleTools(range: range, panel: semPinos, limit: limit).map(\.rawValue))
        let totals = totalsByTool(range: range)
        let comFixar = Set(visibleTools(range: range, panel: panel, limit: limit)
            .filter { (totals[$0]?.total ?? 0) > 0 }.map(\.rawValue))
        return panel.pinnedTools.sorted { $0.title < $1.title }.map { tool in
            PinEntry(name: tool.rawValue,
                     state: Self.pinState(tool.rawValue, withoutPins: semFixar, withPins: comFixar))
        }
    }

    static func pinState(_ name: String, withoutPins: Set<String>, withPins: Set<String>) -> PinState {
        if withoutPins.contains(name) { return .alreadyShown }
        return withPins.contains(name) ? .needed : .noData
    }

    /// Quantos modelos o painel desenha de fato: limite, corte de 1% e fixados.
    public func drawnModelCount(panel: ChartPanel, range: ClosedRange<Date>, limit: Int) -> Int {
        modelBars(range: range, tools: plottedTools(in: panel, range: range), limit: limit,
                  pinned: displayPinnedModels(in: panel)).count
    }

    /// Solta todos os fixados do painel (modelos e ferramentas), com desfazer.
    public func clearPins(in panelID: UUID) {
        guard let index = panels.firstIndex(where: { $0.id == panelID }),
              !panels[index].pinnedModels.isEmpty || !panels[index].pinnedTools.isEmpty else { return }
        userChangedPanels = true
        pushUndo()
        panels[index].pinnedModels = []
        panels[index].pinnedTools = []
        persistPanelLayout()
    }
}
