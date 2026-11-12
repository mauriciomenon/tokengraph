import Foundation
import Observation

@MainActor
@Observable
public final class UsageStore {
    public var events: [TokenEvent] = [] {
        didSet {
            // Os mesmos eventos de novo (recarga sem dado novo) nao refazem ferramentas nem graficos.
            if Self.sameEvents(events, oldValue) { return }
            eventTools = Set(events.lazy.map(\.tool))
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
    /// Procura de fontes no sistema (achados e onde continuar), gravada em `procura.json`.
    public internal(set) var discovery: UsageDeepScan.Progress?
    /// Fontes candidatas encontradas pela procura; durante uma procura nova, somadas as da anterior.
    public var deepScanFindings: [UsageDeepScan.Finding] {
        guard let progress = discovery else { return [] }
        guard !progress.isComplete, !progress.previousFindings.isEmpty else { return progress.findings }
        let current = Set(progress.findings.map(\.path))
        return (progress.findings + progress.previousFindings.filter { !current.contains($0.path) })
            .sorted { $0.path < $1.path }
    }
    public internal(set) var isDeepScanning = false
    @ObservationIgnored var discoveryTask: Task<Void, Never>?
    public internal(set) var discoveryCardHidden = false
    @ObservationIgnored var discoveryURL: URL?
    /// Escala da espera entre tentativas (testes encurtam; o app usa 1).
    @ObservationIgnored var discoveryRetryScale: Double = 1
    /// Esperando o intervalo para tentar de novo (nao conta como procurando).
    @ObservationIgnored var discoveryWaiting = false
    @ObservationIgnored var discoveryGeneration = 0
    /// Varredura injetavel (testes); nil = `UsageDeepScan.scan` no home real.
    @ObservationIgnored var discoveryScan: (@Sendable (UsageDeepScan.Progress?, UsageDeepScan.Limits) throws
        -> UsageDeepScan.Progress)?
    var detectionScan: (@Sendable () -> [ToolDetection])?
    var unsupportedScan: (@Sendable () -> [String])?
    public var isRefreshingDisk = false
    /// Primeira leitura em andamento e nada carregado ainda: os paineis dizem
    /// "Carregando" em vez de "Nenhuma ferramenta com tokens", que parecia defeito.
    public var isAwaitingFirstData: Bool { isRefreshingDisk && events.isEmpty }
    /// Eventos de skill (db.sqlite do zcode) carregados uma vez por sessao.
    /// O export precisa dos dados prontos: o ImageRenderer nao espera a tarefa
    /// assincrona da view, e a lista saia vazia no PNG.
    public private(set) var skillEvents: [SkillEvent]? {
        // So os graficos de skill dependem disto: totais, mapa de calor e modelos ficam no cache.
        didSet { clearSkillAggregations() }
    }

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
    /// Leitura completa de skills (Ajustes): em andamento e ultimo resultado.
    public internal(set) var skillDeepScanRunning = false
    public internal(set) var skillDeepScanReport: SkillDeepScanReport?
    /// Leitura completa injetada (testes): o padrao rele as fontes do usuario.
    var skillDeepScanner: (@Sendable () throws -> SkillDeepScanReport)?
    /// Carga injetada (testes): o padrao le o banco do zcode e o cache de
    /// disco do usuario, que teste nenhum deve tocar.
    var skillEventsLoader: (@Sendable () async throws -> [SkillEvent])?
    public var loadedFromCache = false
    public var lastDiskRead: Date?
    public var lastError: String?
    /// Registro circular dos erros e os erros ativos da ultima recarga.
    public internal(set) var errorLog = ErrorLog()
    public internal(set) var activeErrors: [ErrorLogEntry] = []
    /// Criterio do ultimo "Organizar": abertos, fechados e o menu Reabrir seguem o mesmo.
    public internal(set) var panelOrganization: PanelOrganization = .settings
    /// Nil em testes: o registro nao toca o disco do usuario.
    @ObservationIgnored var errorLogURL: URL?
    /// Ultima procura de ferramentas salva (nil em testes, como o registro de erros).
    @ObservationIgnored var toolDetectionURL: URL?
    /// Quando rodou a ultima procura de ferramentas (salva ou desta sessao).
    public internal(set) var lastToolDetection: Date?
    @ObservationIgnored var settingsReadError: String?
    @ObservationIgnored var settingsWriteError: String?
    /// Backup diario agendado (`startBackupSchedule`) e sua ultima falha, mostrada no registro de erros.
    @ObservationIgnored var backupTask: Task<Void, Never>?
    @ObservationIgnored var backupError: String?
    @ObservationIgnored var lastPersistedSettings: AppSettings?
    public var lastScanDuration: TimeInterval?
    public var lastScanUsedCache = false
    public var cacheByteCount: Int64 = 0
    public var preset: PeriodPreset = .last7d
    public var customFrom: Date = Calendar.current.date(byAdding: .day, value: -7, to: Date()) ?? Date() {
        didSet { clearAggregationCaches(keepingEventFilters: true) }
    }
    public var customTo: Date = Date() {
        didSet { clearAggregationCaches(keepingEventFilters: true) }
    }
    public var panels: [ChartPanel] = []
    public var closedPanels: [ChartPanel] = []
    public var settings: AppSettings {
        didSet {
            // As unicas preferencias lidas dentro das agregacoes memoizadas.
            if settings.disabledTools != oldValue.disabledTools || settings.enabledTools != oldValue.enabledTools
                || settings.disabledModels != oldValue.disabledModels
                || settings.disabledOrigins != oldValue.disabledOrigins {
                clearAggregationCaches()
            }
            if settings.customSources != oldValue.customSources {
                updateCustomRoots()
                pendingDetectionRefresh = true
            }
            // Cada mudanca e persistida para nao depender de uma pausa antes de encerrar; dentro de
            // `batchSettings` a gravacao unica acontece no fim da acao.
            if settingsBatchDepth == 0 { saveSettings() }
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
    @ObservationIgnored var didBootstrap = false
    @ObservationIgnored var settingsBatchDepth = 0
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
            let displayHistory = UsageDisplayHistory()
            refreshIO.history = { _ in try displayHistory.read(at: AppPaths.archiveFile) }
            refreshIO.earlyDisplay = {
                // Atalho de abertura: se falhar, a abertura normal le o banco de novo e mostra o erro.
                do {
                    guard let descriptor = try UsageArchive.loadDescriptorOnly(at: AppPaths.archiveFile) else {
                        return nil
                    }
                    let events = try displayHistory.read(at: AppPaths.archiveFile)
                    return (
                        events, UsageStore.makeDisplayStatuses(from: events, source: descriptor.statuses ?? []),
                        descriptor.savedAt)
                } catch {
                    AppLog.refresh.error(
                        "Abertura rapida indisponivel: \(error.localizedDescription, privacy: .public)")
                    return nil
                }
            }
            refreshIO.saveApplied = { snapshot in
                do {
                    return try UsageArchive.loadDescriptorOnly(at: AppPaths.archiveFile)?.savedAt == snapshot.savedAt
                } catch {
                    AppLog.cache.error("Falha ao conferir a gravacao: \(error.localizedDescription, privacy: .public)")
                    return false
                }
            }
            refreshIO.archiveWarnings = { try UsageArchive.legacyWarnings(at: AppPaths.archiveFile) }
            refreshIO.auditAlerts = { try UsageArchive.auditAlerts(at: AppPaths.archiveFile) }
            // Leitura completa a cada passada que precisa reconciliar (~2,4 s, so quando uma ferramenta que
            // reconcilia muda): guardar o historico entre recargas retinha ~130 MB de JSON bruto (Devin,
            // Zcode) pelo processo inteiro. O historico local garante o inode estavel durante a leitura.
            refreshIO.archiveIdentity = { UsageArchive.contentIdentity(at: AppPaths.archiveFile) }
            refreshIO.releasesSnapshotEvents = true
            refreshIO.writtenArchiveIdentity = { UsageArchive.writtenIdentity(at: AppPaths.archiveFile) }
            refreshIO.reconciliationHistory = {
                guard FileManager.default.fileExists(atPath: AppPaths.archiveFile.path) else { return [] }
                return try UsageDisplayHistory { try UsageArchive.reconciliationChanges(at: $0, since: $1) }
                    .read(at: AppPaths.archiveFile)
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
            toolDetectionURL = AppPaths.toolDetectionFile
            discoveryURL = AppPaths.discoveryFile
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
    /// Inicio da ultima atualizacao automatica: cada janela roda seu laco, so a primeira do intervalo recarrega.
    @ObservationIgnored var lastAutoRefreshStart: Date?

    // MARK: - Agregações memoizadas

    /// Unico cache das agregacoes, acessado so por `memoized`. Fora da
    /// observacao: escrever nele durante o desenho da tela nao dispara nada.
    @ObservationIgnored var memo: [String: Any] = [:]
    /// Observado: toda leitura memoizada le este numero e toda invalidacao o
    /// incrementa, entao a view fica ligada aos dados mesmo com cache quente.
    var dataVersion = 0
    /// Fuso e primeiro dia da semana com que o cache dos graficos foi feito.
    @ObservationIgnored var calendarioDoCache: String?
}

extension UsageStore {
    /// Mesmo conteudo: buffer compartilhado (COW) ou contagem diferente decidem sem varrer os eventos.
    nonisolated static func sameEvents(_ lhs: [TokenEvent], _ rhs: [TokenEvent]) -> Bool {
        guard lhs.count == rhs.count else { return false }
        let sameBuffer = lhs.withUnsafeBufferPointer { novo in
            rhs.withUnsafeBufferPointer { velho in novo.baseAddress == velho.baseAddress }
        }
        return sameBuffer || lhs == rhs
    }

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
            // So troca quando mudou: a troca limpa o cache de TODOS os graficos,
            // e a recarga de fundo relia as mesmas skills e refazia tudo.
            if !Task.isCancelled, let loaded, loaded != skillEvents {
                skillEvents = loaded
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
                let worker = Task.detached(priority: .utility) { try autoreleasepool { try SkillUsageLoader.load() } }
                loaded = try await withTaskCancellationHandler {
                    try await worker.value
                } onCancel: {
                    worker.cancel()
                }
            }
            return Task.isCancelled ? nil : SkillUsageLoader.unifyingPluginPrefixes(loaded)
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
