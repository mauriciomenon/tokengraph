import Foundation
import Observation

@MainActor
@Observable
public final class UsageStore {
    public var events: [TokenEvent] = [] {
        didSet {
            eventTools = Set(events.lazy.map(\.tool))
            enabledEventsCache = nil
            clearAggregationCaches()
        }
    }
    public var statuses: [ToolStatus] = [] {
        didSet { statusTools = Set(statuses.filter(\.available).map(\.tool)) }
    }
    var eventTools: Set<ToolID> = []
    var statusTools: Set<ToolID> = []
    var diskTools: Set<ToolID> = []
    var programTools: Set<ToolID> = []
    public internal(set) var toolDetections: [ToolDetection] = []
    /// Agentes sem integracao encontrados como programas instalados.
    public internal(set) var unsupportedAgents: [String] = []
    /// Fontes candidatas da ultima varredura profunda do sistema.
    public internal(set) var deepScanFindings: [UsageDeepScan.Finding] = []
    public var isDeepScanning = false
    var detectionScan: (@Sendable () -> [ToolDetection])?
    var unsupportedScan: (@Sendable () -> [String])?
    public var isRefreshingDisk = false
    /// Primeira leitura em andamento e nada carregado ainda: os paineis dizem
    /// "Carregando" em vez de "Nenhuma ferramenta com tokens", que parecia defeito.
    public var isAwaitingFirstData: Bool { isRefreshingDisk && events.isEmpty }
    /// Eventos de skill (db.sqlite do zcode) carregados uma vez por sessao.
    /// O export precisa dos dados prontos: o ImageRenderer nao espera a tarefa
    /// assincrona da view, e a lista saia vazia no PNG.
    public private(set) var skillEvents: [SkillEvent]?

    /// Cache das estatisticas de skill por (kind, periodo). Invalidado quando os
    /// eventos chegam e nas trocas de periodo/ferramenta (clearAggregationCaches).
    var skillStatsCache: [String: [SkillUsageLoader.SkillStat]] = [:]

    /// Pedido de recarga forcada que chegou com uma recarga em andamento.
    var pendingForcedRefresh = false
    /// O pedido enfileirado pedia tambem a fonte remota (export do Cursor).
    var pendingRemoteRefresh = false
    /// Carga de skills em voo: chamadas concorrentes esperam a MESMA carga, em
    /// vez de abrir os bancos de novo (tres paineis de skill abrem juntos).
    var skillLoadTask: Task<[SkillEvent]?, Never>?
    /// Geracao das cargas de skill: a carga que chegou depois instala a propria
    /// Task e a anterior nao pode zero-a-la ao terminar (ver `ensureSkillEvents`).
    var skillLoadGeneration = 0
    var skillLoadForced = false
    /// Carga injetada (testes): o padrao le o banco do zcode e o cache de
    /// disco do usuario, que teste nenhum deve tocar.
    var skillEventsLoader: (@Sendable () async throws -> [SkillEvent])?
    public var loadedFromCache = false
    public var lastDiskRead: Date?
    public var lastError: String?
    /// Registro circular dos erros e os erros ativos da ultima recarga.
    public internal(set) var errorLog = ErrorLog()
    public internal(set) var activeErrors: [ErrorLogEntry] = []
    /// Nil em testes: o registro nao toca o disco do usuario.
    @ObservationIgnored var errorLogURL: URL?
    @ObservationIgnored var settingsReadError: String?
    @ObservationIgnored var settingsWriteError: String?
    @ObservationIgnored var lastPersistedSettings: AppSettings?
    public var lastScanDuration: TimeInterval?
    public var lastScanUsedCache = false
    public var cacheByteCount: Int64 = 0
    public var preset: PeriodPreset = .last7d
    public var customFrom: Date = Calendar.current.date(byAdding: .day, value: -7, to: Date()) ?? Date() {
        didSet { clearAggregationCaches() }
    }
    public var customTo: Date = Date() {
        didSet { clearAggregationCaches() }
    }
    public var panels: [ChartPanel] = []
    public var closedPanels: [ChartPanel] = []
    public var settings: AppSettings {
        didSet {
            if settings.disabledTools != oldValue.disabledTools || settings.enabledTools != oldValue.enabledTools {
                enabledEventsCache = nil
                clearAggregationCaches()
            }
            if settings.disabledModels != oldValue.disabledModels {
                clearAggregationCaches()
            }
            if settings.customSources != oldValue.customSources {
                updateCustomRoots()
                pendingDetectionRefresh = true
            }
            // Cada mudanca e persistida para nao depender de uma pausa antes de encerrar.
            saveSettings()
        }
    }
    public var redrawToken = UUID()
    public var showingAbout = false
    public var lastAddedPanelID: UUID?
    var isRefreshingDetection = false
    var didSeedPanels = false
    var userChangedPanels = false
    var knownAvailableTools: Set<ToolID> = []
    var undoStack: [UISnapshot] = []
    var redoStack: [UISnapshot] = []
    @ObservationIgnored var refreshIO = UsageRefreshIO()
    @ObservationIgnored var diskSnapshot: UsageSnapshot?
    @ObservationIgnored var unpersistedSnapshot: UsageSnapshot?
    @ObservationIgnored var snapshotDisplayEvents: [TokenEvent]?
    @ObservationIgnored var snapshotDisplayStatuses: [ToolStatus]?
    @ObservationIgnored var snapshotReadError: String?
    @ObservationIgnored var refreshTask: Task<RefreshOutcome, Never>?
    @ObservationIgnored var bootstrapTask: Task<Void, Never>?
    @ObservationIgnored var refreshCancellationRequested = false
    @ObservationIgnored var cancelSnapshotLoad: (@Sendable () -> Void)?
    @ObservationIgnored var didLoadSnapshot = false
    let persistSettings: Bool
    @ObservationIgnored var settingsDestination: URL?
    @ObservationIgnored var panelLayoutDirty = false
    /// Cache lido com status repetido: exige releitura completa uma vez.
    @ObservationIgnored var cacheWasCorrupt = false
    /// Fontes customizadas mudaram: a proxima deteccao roda mesmo em recarga leve.
    var pendingDetectionRefresh = false

    @ObservationIgnored var enabledEventsCache: [TokenEvent]?
    @ObservationIgnored var periodToolsCache: (range: ClosedRange<Date>, totals: [ToolID: TokenTotals])?

    public init(settings: AppSettings? = nil, installedTools: Set<ToolID>? = nil) {
        persistSettings = settings == nil
        if let settings {
            self.settings = settings
        } else {
            do { self.settings = try SettingsStore.loadChecked(from: AppPaths.settingsFile) } catch {
                self.settings = AppSettings()
                settingsReadError = "Falha ao ler preferencias: \(error.localizedDescription)"
                lastError = settingsReadError
            }
            refreshIO.history = { _ in try UsageArchive.events(at: AppPaths.archiveFile) }
            refreshIO.archiveWarnings = { try UsageArchive.legacyWarnings(at: AppPaths.archiveFile) }
            refreshIO.reconciliationHistory = {
                guard FileManager.default.fileExists(atPath: AppPaths.archiveFile.path) else { return [] }
                return try UsageArchive.events(
                    at: AppPaths.archiveFile,
                    tools: [.dsh, .copilot, .opencode, .qwen, .hermes, .zcode, .devin, .minimax]
                )
            }
            refreshIO.loadHistorical = { tool, previous, stamps, force, roots, historical in
                UsageLoaders.load(
                    tool, previous: previous, stamps: stamps, force: force,
                    customRoots: roots, historicalEvents: historical
                )
            }
        }
        lastPersistedSettings = self.settings
        if persistSettings {
            errorLogURL = AppPaths.errorLogFile
            loadErrorLog()
        }
        restorePersistedLayout()
        if settingsReadError == nil { migrateNoPinkColors() }
        diskTools = installedTools ?? []
        programTools = installedTools ?? []
        restorePersistedPeriod()
        updateCustomRoots()
        if !persistSettings {
            // Modo injetado (testes): nao escrever nem ler NADA do usuario.
            // Sem isto um teste corrompe o cache real (ja aconteceu) e ainda
            // varre os bancos de todas as ferramentas para contar skills.
            refreshIO.save = { _ in }
            refreshIO.loadCache = { nil }
            detectionScan = { [] }
            unsupportedScan = { [] }
            skillEventsLoader = { [] }
        }
    }

    /// Raizes extras por ferramenta, definidas pelo usuario na janela de ferramentas.
    @ObservationIgnored var customRootsByTool: [ToolID: [URL]] = [:]

    // MARK: - Agregações memoizadas (invalidadas quando events muda)

    @ObservationIgnored var totalsCache: [String: TokenTotals] = [:]
    @ObservationIgnored var byToolCache: [String: [ToolID: TokenTotals]] = [:]
    @ObservationIgnored var bucketsCache: [String: [TimeBucket]] = [:]
    @ObservationIgnored var modelsCache: [String: [ModelStat]] = [:]
    @ObservationIgnored var visibleToolsCache: [String: [ToolID]] = [:]
    @ObservationIgnored var modelBucketsCache: [String: [ModelPoint]] = [:]
    @ObservationIgnored var heatmapCache: [String: HeatmapResult] = [:]
    @ObservationIgnored var insightsCache: [String: HeatmapInsights] = [:]
    @ObservationIgnored var modelInventoryCache: [String: [String: TokenTotals]] = [:]
    /// Mapa canonico modelo -> hex (0.67): compartilhado por graficos e
    /// sidebar; invalidado junto das agregacoes (muda com eventos).
    @ObservationIgnored var modelHexesCache: [String: UInt32]?
    /// Nomes crus cujo modelo normalizado esta desligado; invalidado junto
    /// das agregacoes (muda com eventos e com a lista de modelos desligados).
    @ObservationIgnored var disabledModelsCache: Set<String>?
    @ObservationIgnored var pinnedModelsCache: [Set<String>: Set<String>] = [:]
    @ObservationIgnored var resolvedCache: [String: ClosedRange<Date>] = [:]
    @ObservationIgnored var cumulativeCache: [String: [(date: Date, tokens: Int)]] = [:]
}

extension UsageStore {
    /// Layout personalizado da sessao anterior: restaura paineis (inclusive
    /// fechados), normaliza titulos e impede a resemeadura no bootstrap.
    /// Carrega os eventos de skill uma unica vez (cache de disco do loader) e
    /// devolve o mesmo array nas chamadas seguintes: paineis, export de painel
    /// e export em lote compartilham os dados.
    @discardableResult
    public func ensureSkillEvents(force: Bool = false) async -> [SkillEvent] {
        if !force, let skillEvents { return skillEvents }
        if let emAndamento = skillLoadTask {
            let forced = skillLoadForced
            let generation = skillLoadGeneration
            let atual = await emAndamento.value
            if !force || forced { return atual ?? skillEvents ?? [] }
            if skillLoadGeneration != generation, let following = skillLoadTask {
                return await following.value ?? skillEvents ?? []
            }
        }
        guard !Task.isCancelled else { return skillEvents ?? [] }
        let task = Task { await loadSkillEvents() }
        let geracao = skillLoadGeneration + 1
        skillLoadGeneration = geracao
        skillLoadTask = task
        skillLoadForced = force
        let loaded = await withTaskCancellationHandler {
            await task.value
        } onCancel: {
            task.cancel()
        }
        if skillLoadGeneration == geracao {
            skillLoadTask = nil
            if !Task.isCancelled, let loaded {
                skillEvents = loaded
                skillStatsCache.removeAll()
            }
        }
        return loaded ?? skillEvents ?? []
    }

    private func loadSkillEvents() async -> [SkillEvent]? {
        let loader = skillEventsLoader
        do {
            let loaded: [SkillEvent]
            if let loader {
                loaded = try await loader()
            } else {
                let worker = Task.detached(priority: .utility) { try SkillUsageLoader.load() }
                loaded = try await withTaskCancellationHandler {
                    try await worker.value
                } onCancel: {
                    worker.cancel()
                }
            }
            return Task.isCancelled ? nil : loaded
        } catch is CancellationError {
            return nil
        } catch {
            let message = "Falha ao ler skills: \(error.localizedDescription)"
            lastError = [lastError, message].compactMap { $0 }.joined(separator: "\n")
            AppLog.refresh.error("\(message, privacy: .public)")
            return nil
        }
    }

}
