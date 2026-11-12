import Foundation

/// Procura de fontes no sistema em segundo plano: na primeira abertura, ao retomar uma procura
/// interrompida e a cada semana; tambem pelo botao da janela Ferramentas. Roda numa tarefa do store
/// (independe das janelas: o app segue vivo sem janela aberta) em passadas curtas e limitadas, gravando o
/// progresso a cada passada para continuar depois de encerrar o app.
extension UsageStore {
    /// Intervalo entre procuras completas automaticas.
    static let discoveryInterval: TimeInterval = 7 * 86_400
    /// Passadas por execucao: a procura nunca roda sem fim; o que faltar continua na proxima abertura.
    static let discoveryMaxPasses = 10

    /// Aviso da primeira procura neste Mac, enquanto ela roda e ate o usuario ocultar.
    public var showsDiscoveryCard: Bool {
        guard isDeepScanning, !discoveryCardHidden else { return false }
        guard let progress = discovery else { return true }
        return progress.previousFinishedAt == nil && !progress.isComplete && !progress.cardDismissed
    }

    /// Abertura do app: carrega o progresso salvo e procura se nunca procurou, se a procura ficou pela
    /// metade ou se a ultima completa passou do intervalo. Nao espera a procura terminar.
    public func startDiscoveryIfDue(now: Date = Date()) async {
        guard discoveryURL != nil || discoveryScan != nil else { return }
        if discovery == nil, let url = discoveryURL {
            let saved = await Task.detached(priority: .utility) { Self.readDiscovery(url) }.value
            // Uma procura iniciada durante a leitura ja tem estado mais novo: o do disco nao o sobrescreve.
            if discovery == nil { discovery = saved }
            if discovery?.cardDismissed == true { discoveryCardHidden = true }
        }
        let due: Bool
        if let progress = discovery, let finished = progress.finishedAt {
            let elapsed = now.timeIntervalSince(finished)
            due = elapsed < 0 || elapsed >= Self.discoveryInterval
        } else {
            due = true
        }
        guard due else { return }
        // Erro recente: espera o intervalo exponencial (relogio que voltou no tempo nao prende a procura).
        let wait = discovery?.nextAttemptAt.map { $0.timeIntervalSince(now) } ?? 0
        runDiscovery(limits: .automatic, after: wait > 0 && wait <= 86_400 ? wait : 0)
    }

    /// Continua a procura salva (ou comeca outra, se a anterior terminou), em passadas limitadas. Erro numa
    /// passada nao encerra: a proxima tentativa espera 1, 2, 4... minutos (ate `discoveryWaitInSession`
    /// dentro desta execucao; espera maior fica gravada para a proxima abertura).
    public func runDiscovery(limits: UsageDeepScan.Limits = .manual, after delay: TimeInterval = 0) {
        // Pedido do usuario durante a espera entre tentativas: a espera acaba e a procura comeca ja.
        if discoveryWaiting, delay == 0 {
            discoveryTask?.cancel()
            discoveryWaiting = false
        } else if discoveryTask != nil {
            return
        }
        discoveryGeneration &+= 1
        let generation = discoveryGeneration
        if delay == 0 { isDeepScanning = true }
        let scan = discoveryScan ?? { try UsageDeepScan.scan(continuing: $0, limits: $1) }
        let url = discoveryURL
        discoveryTask = Task {
            defer {
                // Tarefa substituida (pedido durante a espera) nao mexe no estado da nova.
                if discoveryGeneration == generation {
                    isDeepScanning = false
                    discoveryWaiting = false
                    discoveryTask = nil
                }
            }
            // Esperando para tentar de novo nao e "procurando": o aviso some e o botao fica livre.
            if delay > 0 {
                discoveryWaiting = true
                do { try await Task.sleep(for: .seconds(delay)) } catch { return }
                discoveryWaiting = false
            }
            isDeepScanning = true
            for _ in 0..<Self.discoveryMaxPasses {
                let current = discovery
                let pass = Task.detached(priority: .utility) { try scan(current, limits) }
                let result = await withTaskCancellationHandler { await pass.result } onCancel: { pass.cancel() }
                if case .failure(let error) = result {
                    guard !(error is CancellationError), !Task.isCancelled else { return }
                    AppLog.refresh.error("procura de fontes: \(error.localizedDescription, privacy: .public)")
                    guard let wait = recordDiscoveryFailure(url: url),
                          wait <= Self.discoveryWaitInSession else { return }
                    isDeepScanning = false
                    discoveryWaiting = true
                    do { try await Task.sleep(for: .seconds(wait)) } catch { return }
                    discoveryWaiting = false
                    isDeepScanning = true
                    continue
                }
                // Tarefa substituida por um pedido do usuario: o resultado dela nao vale mais.
                guard discoveryGeneration == generation, case .success(var next) = result else { return }
                next.failures = 0
                next.nextAttemptAt = nil
                // Aviso ocultado durante a passada continua oculto.
                if next.startedAt == discovery?.startedAt, discovery?.cardDismissed == true { next.cardDismissed = true }
                if discoveryCardHidden, next.previousFinishedAt == nil { next.cardDismissed = true }
                discovery = next
                if let url {
                    let saved = next
                    Self.enqueueDiscoveryWrite(saved, to: url)
                }
                AppLog.refresh.notice(
                    """
                    procura de fontes: \(next.visited, privacy: .public) entradas, \
                    \(next.findings.count, privacy: .public) fontes candidatas, completa=\(next.isComplete, privacy: .public)
                    """)
                if next.isComplete || Task.isCancelled { return }
            }
        }
    }

    /// Maior espera entre tentativas dentro de uma execucao do app.
    static let discoveryWaitInSession: TimeInterval = 10 * 60

    /// Conta o erro, grava quando tentar de novo e devolve a espera.
    private func recordDiscoveryFailure(url: URL?, now: Date = Date()) -> TimeInterval? {
        var progress = discovery ?? UsageDeepScan.Progress(startedAt: now)
        progress.failures += 1
        let wait = UsageDeepScan.retryDelay(failures: progress.failures) * discoveryRetryScale
        progress.nextAttemptAt = now.addingTimeInterval(wait)
        discovery = progress
        if let url { Self.enqueueDiscoveryWrite(progress, to: url) }
        return wait
    }

    /// Para a procura; o que ja foi feito fica salvo e continua na proxima abertura.
    public func stopDiscovery() {
        discoveryTask?.cancel()
    }

    /// Oculta o aviso da primeira procura (a procura continua) e lembra disso nas proximas aberturas.
    public func dismissDiscoveryCard() {
        discoveryCardHidden = true
        guard var progress = discovery else { return }
        progress.cardDismissed = true
        discovery = progress
        if let url = discoveryURL {
            Self.enqueueDiscoveryWrite(progress, to: url)
        }
    }

    nonisolated static func readDiscovery(_ url: URL) -> UsageDeepScan.Progress? {
        do {
            return try JSONDecoder().decode(UsageDeepScan.Progress.self, from: Data(contentsOf: url))
        } catch CocoaError.fileReadNoSuchFile {
            return nil
        } catch {
            // Arquivo ilegivel: a procura recomeca do inicio (so nomes de arquivos, nada se perde).
            AppLog.refresh.error("procura de fontes salva ilegivel: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    /// Fila unica das gravacoes de `procura.json`: enfileiradas no MainActor, na ordem das mudancas, entao
    /// uma gravacao antiga nunca termina por cima de uma nova (Ocultar durante uma passada, por exemplo).
    private nonisolated static let discoveryWrites = DispatchQueue(label: "br.menon.tokengraph.procura", qos: .utility)

    static func enqueueDiscoveryWrite(_ progress: UsageDeepScan.Progress, to url: URL) {
        discoveryWrites.async { writeDiscovery(progress, to: url) }
    }

    /// Espera as gravacoes enfileiradas (testes e encerramento).
    public nonisolated static func waitForDiscoveryWrites() {
        discoveryWrites.sync {}
    }

    nonisolated static func writeDiscovery(_ progress: UsageDeepScan.Progress, to url: URL) {
        do {
            try ManualEditNotice.prepend(to: JSONEncoder().encode(progress)).write(to: url, options: .atomic)
        } catch {
            AppLog.refresh.error("falha ao gravar a procura de fontes: \(error.localizedDescription, privacy: .public)")
        }
    }
}
