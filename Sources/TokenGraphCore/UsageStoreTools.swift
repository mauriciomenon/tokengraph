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
        let saved = SavedToolDetection(date: Date(), detections: foundDetections, unsupported: foundUnsupported)
        applyToolDetection(saved)
        saveToolDetection(saved)
    }

    /// Ultima procura gravada: resultado e quando rodou.
    struct SavedToolDetection: Codable {
        var date: Date
        var detections: [ToolDetection]
        var unsupported: [String]
    }

    private func applyToolDetection(_ saved: SavedToolDetection) {
        lastToolDetection = saved.date
        toolDetections = saved.detections
        unsupportedAgents = saved.unsupported
        programTools = Set(saved.detections.lazy.filter { !$0.programPaths.isEmpty }.map(\.tool))
        diskTools = Set(saved.detections.lazy.filter { !$0.dataPaths.isEmpty }.map(\.tool))
        // Deteccao standalone (botao Reverificar, aba Deteccao) alimenta os
        // paineis na hora, sem esperar a proxima recarga de dados.
        seedPanelsIfNeeded()
    }

    private func saveToolDetection(_ saved: SavedToolDetection) {
        guard let url = toolDetectionURL else { return }
        do {
            try JSONEncoder().encode(saved).write(to: url, options: .atomic)
        } catch {
            AppLog.refresh.error("falha ao gravar a procura de ferramentas: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Procura vencida pelo intervalo dos Ajustes. "A cada abertura" (0) sempre vence; relogio que
    /// voltou no tempo tambem, para nao ficar preso numa procura "do futuro".
    public func isToolDetectionDue(now: Date = Date()) -> Bool {
        let days = settings.toolDetectionDays
        guard days > 0, let last = lastToolDetection else { return true }
        let decorrido = now.timeIntervalSince(last)
        return decorrido < 0 || decorrido >= Double(days) * 86_400
    }

    /// Abertura do app: com intervalo nos Ajustes, reaproveita a ultima procura salva enquanto ela
    /// nao venceu; sem procura salva (ou ilegivel), procura agora.
    public func refreshToolDetectionIfDue(now: Date = Date()) async {
        if settings.toolDetectionDays > 0, toolDetections.isEmpty, let url = toolDetectionURL {
            do {
                applyToolDetection(try JSONDecoder().decode(SavedToolDetection.self, from: Data(contentsOf: url)))
            } catch CocoaError.fileReadNoSuchFile {
                // Primeira abertura: procura abaixo.
            } catch {
                AppLog.refresh.error("procura de ferramentas salva ilegivel: \(error.localizedDescription, privacy: .public)")
            }
        }
        // "A cada abertura" (0) e a abertura do app: com a procura desta sessao feita, nao repete.
        let vencida = settings.toolDetectionDays > 0 && isToolDetectionDue(now: now)
        guard toolDetections.isEmpty || vencida else { return }
        await refreshToolDetection()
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
        let disabled: [String]
        if enabled {
            // Abrir uma versao de um alias antigo preserva as outras versoes desligadas.
            let enabledModels = Aggregation.resolvedModelSelection([model], events: activeEvents)
            disabled = disabledModelSet.subtracting(enabledModels).sorted()
        } else {
            disabled = settings.disabledModels + [Aggregation.displayModelName(model)]
        }
        perform { settings.disabledModels = disabled }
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

    /// Marcar/desmarcar todas as ferramentas da lista de uma vez (um desfazer).
    public func setToolsEnabled(_ tools: [ToolID], enabled: Bool) {
        let alvo = tools.filter(isToolAvailable).map(\.rawValue)
        guard !alvo.isEmpty else { return }
        var updated = settings
        updated.enabledTools.removeAll { alvo.contains($0) }
        updated.disabledTools.removeAll { alvo.contains($0) }
        if enabled { updated.enabledTools += alvo } else { updated.disabledTools += alvo }
        perform {
            settings = updated
            if enabled {
                for index in panels.indices { panels[index].tools.formUnion(tools) }
            }
        }
    }

    /// Marcar/desmarcar todos os modelos da lista de uma vez (um desfazer).
    public func setModelsEnabled(_ models: [String], enabled: Bool) {
        let nomes = Set(models.map(Aggregation.displayModelName))
        let disabled: [String]
        if enabled {
            let ligados = Aggregation.resolvedModelSelection(nomes, events: activeEvents)
            disabled = disabledModelSet.subtracting(ligados).subtracting(nomes).sorted()
        } else {
            disabled = Set(settings.disabledModels).union(nomes).sorted()
        }
        perform { settings.disabledModels = disabled }
    }

    public func setToolEnabled(_ tool: ToolID, enabled: Bool) {
        guard isToolAvailable(tool) else { return }
        let raw = tool.rawValue
        // Ja no estado pedido: reordenar as listas criaria um desfazer vazio.
        guard enabled ? !settings.enabledTools.contains(raw) || settings.disabledTools.contains(raw)
                      : !settings.disabledTools.contains(raw) else { return }
        var updated = settings
        updated.disabledTools.removeAll { $0 == raw }
        updated.enabledTools.removeAll { $0 == raw }
        if enabled {
            updated.enabledTools.append(raw)
        } else {
            updated.disabledTools.append(raw)
        }
        perform {
            settings = updated
            if enabled {
                for index in panels.indices { panels[index].tools.insert(tool) }
            }
        }
    }
}
