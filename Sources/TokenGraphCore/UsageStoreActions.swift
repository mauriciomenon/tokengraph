import Foundation

/// Politica unica das acoes do usuario. Toda acao que muda paineis, periodo,
/// ferramentas, modelos ou os ajustes dos botoes passa por `perform`, que
/// grava o desfazer, marca o layout como do usuario e persiste. Nenhuma acao
/// faz isso a mao: era assim que uma esquecia o desfazer e outra gravava um
/// desfazer vazio.
extension UsageStore {
    static let undoLimit = 5

    /// Aplica `change` como uma acao. Sem mudanca real nao grava desfazer nem
    /// persiste nada. `recordUndo: false` para edicoes que nao entram no
    /// desfazer (rascunho de titulo).
    public func perform(recordUndo: Bool = true, _ change: () -> Void) {
        batchSettings { performBatched(recordUndo: recordUndo, change) }
    }

    private func performBatched(recordUndo: Bool, _ change: () -> Void) {
        let before = currentSnapshot
        // Durante a acao o layout e do usuario: a semeadura padrao (chamada por
        // dentro de algumas acoes) nunca sobrescreve o que esta sendo editado.
        let wasUserLayout = userChangedPanels
        userChangedPanels = true
        change()
        let after = currentSnapshot
        userChangedPanels = wasUserLayout
            || after.panels != before.panels || after.closedPanels != before.closedPanels
        guard after != before else { return }
        if recordUndo {
            redoStack.removeAll()
            undoStack.append(before)
            if undoStack.count > Self.undoLimit { undoStack.removeFirst(undoStack.count - Self.undoLimit) }
        }
        persistPanelLayout()
        persistPeriod()
    }

    public var canUndo: Bool { !undoStack.isEmpty }
    public var canRedo: Bool { !redoStack.isEmpty }

    var currentSnapshot: UISnapshot {
        UISnapshot(
            closedPanels: closedPanels,
            enabledTools: settings.enabledTools,
            disabledTools: settings.disabledTools,
            disabledModels: settings.disabledModels,
            disabledOrigins: settings.disabledOrigins,
            knownAvailableTools: knownAvailableTools,
            panels: panels,
            preset: preset,
            customFrom: customFrom,
            customTo: customTo,
            toolVisibleCount: settings.toolVisibleCount,
            modelVisibleCount: settings.modelVisibleCount,
            modelBarLimit: settings.modelBarLimit,
            skillVisibleCount: settings.skillVisibleCount,
            toolSort: settings.toolSort,
            modelSort: settings.modelSort
        )
    }

    public func undo() {
        guard let snapshot = undoStack.popLast() else { return }
        redoStack.append(currentSnapshot)
        applySnapshot(snapshot)
    }

    public func redo() {
        guard let snapshot = redoStack.popLast() else { return }
        undoStack.append(currentSnapshot)
        applySnapshot(snapshot)
    }

    private func applySnapshot(_ snapshot: UISnapshot) {
        batchSettings { applySnapshotBatched(snapshot) }
    }

    private func applySnapshotBatched(_ snapshot: UISnapshot) {
        panels = snapshot.panels
        // Periodo proprio movel volta ancorado em agora.
        slideCustomScalePanels()
        closedPanels = snapshot.closedPanels
        knownAvailableTools = snapshot.knownAvailableTools
        var restored = settings
        restored.enabledTools = snapshot.enabledTools
        restored.disabledTools = snapshot.disabledTools
        restored.disabledModels = snapshot.disabledModels
        restored.disabledOrigins = snapshot.disabledOrigins
        restored.toolVisibleCount = snapshot.toolVisibleCount
        restored.modelVisibleCount = snapshot.modelVisibleCount
        restored.modelBarLimit = snapshot.modelBarLimit
        restored.skillVisibleCount = snapshot.skillVisibleCount
        restored.toolSort = snapshot.toolSort
        restored.modelSort = snapshot.modelSort
        settings = restored
        preset = snapshot.preset
        // Preset movel volta ancorado em agora; so o personalizado guarda datas.
        if preset == .custom {
            customFrom = snapshot.customFrom
            customTo = snapshot.customTo
        } else {
            anchorRollingPeriod()
        }
        persistPanelLayout()
        persistPeriod()
    }
}
