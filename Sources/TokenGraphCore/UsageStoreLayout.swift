import Foundation

extension UsageStore {
    func restorePersistedLayout() {
        guard var restored = self.settings.panelLayout else {
            panels = ChartPanel.defaultLayout(available: Set(ToolID.allCases), settings: self.settings)
            return
        }
        var normalized = false
        // Marca da migracao e layout numa gravacao so (ver `normalized` abaixo).
        var migratedLog = self.settings.migratedVerticalLog
        if !migratedLog {
            // Migracao unica da 0.42: paineis verticais existentes abrem
            // com Log ligado; toggles posteriores do usuario persistem.
            migratedLog = true
            for index in restored.panels.indices where restored.panels[index].kind == .modelsVertical {
                restored.panels[index].logScale = true
            }
            normalized = true
        }
        // Titulo e um nome curto: colagem longa persistida por versao
        // anterior volta ao titulo padrao do tipo do grafico, e a limpeza sai
        // do disco na mesma abertura. Titulos padrao antigos ganham a
        // dimensao ferramenta descrita (0.61: Linha/Barras/empilhado).
        if normalizePanelTitles(&restored.panels) { normalized = true }
        if normalizePanelTitles(&restored.closedPanels) { normalized = true }
        if normalized {
            var updated = self.settings
            updated.migratedVerticalLog = migratedLog
            updated.panelLayout = restored
            self.settings = updated
        }
        panels = restored.panels
        closedPanels = restored.closedPanels
        knownAvailableTools =
            restored.knownAvailableTools.isEmpty
            ? Set(ToolID.allCases) : restored.knownAvailableTools
        userChangedPanels = true
        didSeedPanels = true
    }

    /// Migracao unica da 0.78: nenhuma colecao salva mantem rosa/magenta. O
    /// desenho ja ignora rosa em qualquer posicao (Palette.dePinked); migrar o
    /// valor guardado faz a paleta das preferencias mostrar a cor real.
    func migrateNoPinkColors() {
        guard !self.settings.migratedNoPinkColors else { return }
        // Marca e cores numa gravacao so: interromper no meio nao deixa a marca sem as cores.
        var migrated = self.settings
        migrated.migratedNoPinkColors = true
        for index in migrated.collections.indices {
            for (tool, text) in migrated.collections[index].hexByTool {
                guard let value = UInt32(text, radix: 16), Palette.isPinkHex(value) else { continue }
                migrated.collections[index].hexByTool[tool] = String(format: "%06X", Palette.dePinked(value))
            }
        }
        self.settings = migrated
    }

    /// Normaliza os titulos de uma lista de paineis: migracao de titulos
    /// padrao antigos (ganham a dimensao ferramenta) e guarda acceptedTitle
    /// (colagem longa/vazia volta ao titulo padrao do tipo). Devolve se algo
    /// mudou, para o chamador gravar o layout de volta.
    func normalizePanelTitles(_ panels: inout [ChartPanel]) -> Bool {
        var changed = false
        for index in panels.indices {
            let kind = panels[index].kind
            if let legacy = kind.legacyDefaultTitle, panels[index].title == legacy {
                panels[index].title = kind.title
                changed = true
            }
            if kind.renamedLegacyTitles.contains(panels[index].title) {
                panels[index].title = kind.title
                changed = true
            }
            // Titulo automatico de OUTRO grafico (painel trocou de tipo antes de
            // a troca renomear o cabecalho): volta ao nome do tipo do painel.
            if panels[index].title != kind.title,
                ChartKind.allCases.contains(where: { other in
                    other != kind && ChartPanel.isAutoTitle(panels[index].title, kind: other)
                }) {
                panels[index].title = kind.title
                changed = true
            }
            let accepted = ChartPanel.acceptedTitle(panels[index].title, kind: kind)
            if accepted != panels[index].title {
                panels[index].title = accepted
                changed = true
            }
        }
        return changed
    }

    /// Periodo escolhido sobrevive a reabertura: abrir o app ou atualizar
    /// dados nao volta ao padrao de 1 semana (era o flip diario e semanal do
    /// heatmap). Correntes reancoram no instante atual; custom restaura as
    /// datas gravadas.
    func restorePersistedPeriod() {
        preset = self.settings.periodPreset ?? .last7d
        anchorRollingPeriod()
        guard preset == .custom else { return }
        if let savedFrom = self.settings.customPeriodFrom { customFrom = savedFrom }
        if let savedTo = self.settings.customPeriodTo { customTo = savedTo }
    }

    public func editPanel<Value: Equatable>(
        _ id: UUID, keyPath: WritableKeyPath<ChartPanel, Value>, value: Value,
        captureUndo: Bool = true, now: Date = Date()
    ) {
        guard let index = panels.firstIndex(where: { $0.id == id }) else { return }
        // Titulo sempre sob guarda: colagem acidental de texto longo nao vira
        // titulo de grafico; texto que enche o limite ou vazio volta ao nome
        // padrao do tipo (guarda tambem aplicada no carregamento).
        let applied: Value
        if keyPath == \ChartPanel.title, let text = value as? String {
            applied = ChartPanel.acceptedTitle(text, kind: panels[index].kind) as? Value ?? value
        } else {
            applied = value
        }
        guard panels[index][keyPath: keyPath] != applied else { return }
        // Nunca dois paineis do mesmo tipo: trocar o tipo para um que outro painel ja usa nao vale.
        if keyPath == \ChartPanel.kind, let newKind = applied as? ChartKind,
            panels.contains(where: { $0.id != id && $0.kind == newKind }) {
            return
        }
        perform(recordUndo: captureUndo) {
            applyPanelEdit(index: index, keyPath: keyPath, value: applied, now: now)
        }
    }

    /// Efeitos de uma edicao de painel (titulo automatico, fixados da familia
    /// errada, periodo proprio). Desfazer e persistencia ficam com `perform`.
    private func applyPanelEdit<Value: Equatable>(
        index: Int, keyPath: WritableKeyPath<ChartPanel, Value>, value applied: Value, now: Date
    ) {
        let antes = panels[index]
        panels[index][keyPath: keyPath] = applied
        panels[index].keepScaleOrder(moved: keyPath)
        applyPanelRules(index: index, before: antes, now: now)
    }

    /// Regras do painel pelo que MUDOU (antes x depois), nao por qual campo foi
    /// editado: valem para qualquer caminho que troque tipo ou periodo proprio.
    func applyPanelRules(index: Int, before antes: ChartPanel, now: Date = Date()) {
        let depois = panels[index]
        if depois.kind != antes.kind {
            // Titulo automatico acompanha a troca de tipo; titulo escrito pelo
            // usuario e preservado.
            if ChartPanel.isAutoTitle(antes.title, kind: antes.kind), depois.title == antes.title {
                panels[index].title = depois.kind.defaultPanelTitle
            }
            // Fixados da familia que o novo tipo nao desenha ficariam presos no
            // layout sem menu para soltar.
            if !depois.kind.usesModels { panels[index].pinnedModels = [] }
            if !depois.kind.usesTools { panels[index].pinnedTools = [] }
        }
        if depois.usesCustomScale != antes.usesCustomScale || depois.scalePreset != antes.scalePreset {
            slideCustomScalePanels(only: depois.id, now: now)
        }
        if depois.kind != antes.kind || depois.usesCustomScale != antes.usesCustomScale
            || depois.scalePreset != antes.scalePreset || panels[index].scaleFrom != antes.scaleFrom
            || panels[index].scaleTo != antes.scaleTo {
            seedPanelsIfNeeded()
        }
    }
}
