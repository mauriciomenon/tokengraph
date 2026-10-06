import Foundation

/// Disponibilidade, deteccao e selecao de ferramentas do inventario.
extension UsageStore {
    /// Instalacao exige executavel ou aplicativo detectado.
    public func isToolInstalled(_ tool: ToolID) -> Bool {
        programTools.contains(tool)
    }

    /// Historicos continuam utilizaveis mesmo sem o programa instalado.
    public func isToolAvailable(_ tool: ToolID) -> Bool {
        isToolInstalled(tool) || diskTools.contains(tool) || eventTools.contains(tool) || statusTools.contains(tool)
    }

    public func refreshToolDetection(
        scan: (@Sendable () -> [ToolDetection])? = nil
    ) async {
        // Guarda de reentrada: dois disparos simultaneos disputariam
        // toolDetections sem token de geracao; o primeiro vence.
        guard !isRefreshingDetection else { return }
        isRefreshingDetection = true
        defer { isRefreshingDetection = false }
        if let scan { detectionScan = scan }
        let custom = customRootsByTool
        let activeScan: @Sendable () -> [ToolDetection] =
            detectionScan ?? { ToolDetection.scan(roots: ToolDetection.dataRoots(custom: custom)) }
        let activeUnsupported: @Sendable () -> [String] =
            unsupportedScan ?? { ToolDetection.scanUnsupportedAgents() }
        async let detections = Task.detached(priority: .utility, operation: activeScan).value
        async let unsupported = Task.detached(priority: .utility, operation: activeUnsupported).value
        let (foundDetections, foundUnsupported) = await (detections, unsupported)
        guard !Task.isCancelled else { return }
        pendingDetectionRefresh = false
        toolDetections = foundDetections
        unsupportedAgents = foundUnsupported
        programTools = Set(foundDetections.lazy.filter { !$0.programPaths.isEmpty }.map(\.tool))
        diskTools = Set(foundDetections.lazy.filter { !$0.dataPaths.isEmpty }.map(\.tool))
        // Deteccao standalone (botao Reverificar, aba Deteccao) alimenta os
        // paineis na hora, sem esperar a proxima recarga de dados.
        seedPanelsIfNeeded()
    }

    public func toolGroups(range: ClosedRange<Date>) -> (installed: [ToolID], other: [ToolID]) {
        let inventory = inventoryByTool(range: range)
        let ordered = ToolOrder.sorted(
            Array(ToolID.allCases), mode: settings.toolSort, custom: settings.customToolOrder
        ) { inventory[$0]?.total ?? 0 }
        var installed: [ToolID] = []
        var other: [ToolID] = []
        for tool in ordered {
            if isToolInstalled(tool) {
                installed.append(tool)
            } else {
                other.append(tool)
            }
        }
        return (installed, other)
    }

    /// Ferramentas do menu da esquerda: instaladas e com consumo no periodo.
    /// Instaladas sem uso e nao instaladas ficam somente na janela de
    /// ferramentas, sem fila de linhas esmaecidas na sidebar.
    public func sidebarTools(range: ClosedRange<Date>) -> [ToolID] {
        let inventory = inventoryByTool(range: range)
        return toolGroups(range: range).installed.filter { (inventory[$0]?.total ?? 0) > 0 }
    }

    /// Dados no periodo ligam clientes; o gateway OpenCodex exige escolha explicita.
    public func isToolEnabled(_ tool: ToolID) -> Bool {
        isToolEnabled(tool, range: range)
    }

    public func isToolEnabled(_ tool: ToolID, range: ClosedRange<Date>) -> Bool {
        guard isToolAvailable(tool), !settings.disabledTools.contains(tool.rawValue) else { return false }
        if settings.enabledTools.contains(tool.rawValue) { return true }
        if tool == .opencodex { return false }
        return (inventoryByTool(range: range)[tool]?.total ?? 0) > 0
    }

    public var sharedTools: Set<ToolID> {
        panels.first?.tools ?? []
    }

    /// Todos os modelos nascem ligados: disabledModels guarda so os desligados.
    public func isModelEnabled(_ model: String) -> Bool {
        !disabledModelSet.contains(Aggregation.displayModelName(model))
    }

    public func setModelEnabled(_ model: String, enabled: Bool) {
        guard enabled != isModelEnabled(model) else { return }
        captureBeforeEdit()
        let normalized = Aggregation.displayModelName(model)
        if enabled {
            // Abrir uma versao de um alias antigo preserva as outras versoes desligadas.
            let enabledModels = Aggregation.resolvedModelSelection([model], events: activeEvents)
            settings.disabledModels = disabledModelSet.subtracting(enabledModels).sorted()
        } else {
            settings.disabledModels.append(normalized)
        }
        saveSettings()
    }

    /// Modelos com consumo no periodo, para a secao Modelos da sidebar: nomes
    /// normalizados (os mesmos dos graficos), por uso (padrao) ou alfabetica.
    /// Desligados continuam listados, para poderem voltar.
    public func sidebarModels(range: ClosedRange<Date>) -> [ModelStat] {
        let inventory = inventoryByModel(range: range)
        let stats =
            inventory
            .filter { $0.value.total > 0 }
            .map { ModelStat(name: $0.key, tokens: $0.value.total) }
        switch settings.modelSort {
        case .alphabetical:
            return stats.sorted { $0.name.localizedCompare($1.name) == .orderedAscending }
        default:
            return stats.sorted {
                if $0.tokens != $1.tokens { return $0.tokens > $1.tokens }
                return $0.name.localizedCompare($1.name) == .orderedAscending
            }
        }
    }

    public func setToolEnabled(_ tool: ToolID, enabled: Bool) {
        guard isToolAvailable(tool) else { return }
        pushUndo()
        settings.disabledTools.removeAll { $0 == tool.rawValue }
        settings.enabledTools.removeAll { $0 == tool.rawValue }
        if enabled {
            settings.enabledTools.append(tool.rawValue)
        } else {
            settings.disabledTools.append(tool.rawValue)
        }
        if enabled {
            for index in panels.indices {
                panels[index].tools.insert(tool)
            }
            persistPanelLayout()
        }
        saveSettings()
    }

    public var canUndo: Bool { !undoStack.isEmpty }
}
