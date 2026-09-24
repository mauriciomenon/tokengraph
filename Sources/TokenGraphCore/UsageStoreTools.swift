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

    /// Ferramentas uteis em seletores: com consumo no periodo, entre as
    /// instaladas e as que tem historico reconhecido no disco.
    public func selectableTools(range: ClosedRange<Date>) -> [ToolID] {
        let inventory = inventoryByTool(range: range)
        let groups = toolGroups(range: range)
        let withData: (ToolID) -> Bool = { (inventory[$0]?.total ?? 0) > 0 }
        return groups.installed.filter(withData) + groups.other.filter { withData($0) && isToolAvailable($0) }
    }

    /// Padrão: ligada só se tem dados no período. Zerada ou não instalada nasce desligada.
    public func isToolEnabled(_ tool: ToolID) -> Bool {
        isToolEnabled(tool, range: range)
    }

    public func isToolEnabled(_ tool: ToolID, range: ClosedRange<Date>) -> Bool {
        guard isToolAvailable(tool), !settings.disabledTools.contains(tool.rawValue) else { return false }
        if settings.enabledTools.contains(tool.rawValue) { return true }
        return (inventoryByTool(range: range)[tool]?.total ?? 0) > 0
    }

    public var sharedTools: Set<ToolID> {
        panels.first?.tools ?? []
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
