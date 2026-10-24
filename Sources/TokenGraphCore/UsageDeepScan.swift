import Foundation

/// Procura de fontes de uso no sistema: assinaturas de nomes de arquivos de historico/consumo em ~,
/// ~/Library/Application Support e nas raizes XDG (~/.local/share, ~/.config), inclusive de ferramentas
/// que nao estao mais instaladas. So consulta nomes: nao abre conteudo nem executa nada.
///
/// Sempre limitada (`BoundedScan`): profundidade, entradas, prazo e cancelamento. Cada chamada continua de
/// onde a anterior parou (`Progress`), entao a procura termina em varias passadas curtas, sobrevive ao
/// encerramento do app (o progresso e gravado) e nunca roda sem fim.
public enum UsageDeepScan {
    public struct Finding: Codable, Identifiable, Sendable, Equatable {
        public var path: String
        /// Ferramenta do catalogo reconhecida pela assinatura; nil = desconhecida.
        public var tool: ToolID?
        public var id: String { path }
    }

    /// Estado de uma procura: achados e onde continuar. `finishedAt` marca a procura completa.
    public struct Progress: Codable, Sendable, Equatable {
        public var startedAt: Date
        public var finishedAt: Date?
        public var findings: [Finding] = []
        /// Proxima base (indice em `bases`) e nome da pasta de primeiro nivel onde continuar dentro dela.
        public var base = 0
        /// Caminho da base de `base`: a lista pode mudar entre versoes (ou com o XDG), e o indice sozinho
        /// retomaria na pasta errada.
        public var basePath: String?
        public var resumeAt: String?
        /// Pastas cortadas pelo teto de entradas ou que nao couberam numa passada inteira (vistas so em parte).
        public var truncated: [String] = []
        /// Pastas que nao puderam ser listadas (permissao, disco).
        public var unreadable: [String] = []
        public var visited = 0
        /// Achados da procura completa anterior, mostrados enquanto esta nao termina (a lista nao encolhe).
        public var previousFindings: [Finding] = []
        /// Fim da procura completa anterior: nil = primeira procura neste Mac (o aviso da abertura so
        /// aparece nela). `cardDismissed`: o usuario ocultou o aviso.
        public var previousFinishedAt: Date?
        public var cardDismissed = false
        /// Tentativas seguidas sem terminar a pasta onde retomou: cada uma dobra prazo e entradas da
        /// passada (pasta lenta nao falha por pouco tempo); passado `maxAttempts`, ela fica cortada.
        public var attempt = 0
        /// Erros seguidos de passada e quando tentar de novo (espera exponencial, `retryDelay`).
        public var failures = 0
        public var nextAttemptAt: Date?

        public var isComplete: Bool { finishedAt != nil }

        public init(startedAt: Date) { self.startedAt = startedAt }

        /// Passada parada em `resume`. Se a passada inteira nao terminou a pasta onde retomou, a proxima tenta
        /// de novo com o dobro do orcamento; passado `maxAttempts`, a pasta fica cortada e a procura segue
        /// depois dela ("\u{1}" vem logo depois do nome na ordem: so ela sai da lista), entao sempre avanca.
        mutating func stop(at resume: String, started: String?, cancelled: Bool, base: URL) {
            guard resume == started, !cancelled else {
                if resume != started { attempt = 0 }
                resumeAt = resume
                return
            }
            if attempt < UsageDeepScan.maxAttempts {
                attempt += 1
                resumeAt = resume
            } else {
                truncated.append(base.appendingPathComponent(resume).path)
                resumeAt = resume + "\u{1}"
                attempt = 0
            }
        }

        /// Campos ausentes (arquivo de versao anterior) ficam no padrao: o progresso salvo nao se perde.
        public init(from decoder: Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            startedAt = try values.decode(Date.self, forKey: .startedAt)
            finishedAt = try values.decodeIfPresent(Date.self, forKey: .finishedAt)
            findings = try values.decodeIfPresent([Finding].self, forKey: .findings) ?? []
            base = try values.decodeIfPresent(Int.self, forKey: .base) ?? 0
            basePath = try values.decodeIfPresent(String.self, forKey: .basePath)
            resumeAt = try? values.decodeIfPresent(String.self, forKey: .resumeAt)
            truncated = try values.decodeIfPresent([String].self, forKey: .truncated) ?? []
            unreadable = try values.decodeIfPresent([String].self, forKey: .unreadable) ?? []
            visited = try values.decodeIfPresent(Int.self, forKey: .visited) ?? 0
            previousFindings = try values.decodeIfPresent([Finding].self, forKey: .previousFindings) ?? []
            previousFinishedAt = try values.decodeIfPresent(Date.self, forKey: .previousFinishedAt)
            cardDismissed = try values.decodeIfPresent(Bool.self, forKey: .cardDismissed) ?? false
            attempt = try values.decodeIfPresent(Int.self, forKey: .attempt) ?? 0
            failures = try values.decodeIfPresent(Int.self, forKey: .failures) ?? 0
            nextAttemptAt = try values.decodeIfPresent(Date.self, forKey: .nextAttemptAt)
        }
    }

    /// Dobras do orcamento antes de cortar uma pasta que nao termina (1, 2, 4, 8 vezes o normal).
    static let maxAttempts = 3

    /// Espera antes de tentar de novo depois de `failures` erros seguidos: 1, 2, 4, 8... minutos, ate 24 h.
    public static func retryDelay(failures: Int) -> TimeInterval {
        min(60 * pow(2, Double(max(0, failures - 1))), 86_400)
    }

    /// Orcamento de uma passada. A procura automatica usa o curto; o botao da janela Ferramentas, o longo.
    public struct Limits: Sendable {
        public var duration: Duration
        public var maxEntries: Int
        public var maxEntriesPerTopLevel: Int

        public static let automatic = Limits(
            duration: .seconds(30), maxEntries: 60_000, maxEntriesPerTopLevel: 15_000)
        public static let manual = Limits(
            duration: .seconds(120), maxEntries: 400_000, maxEntriesPerTopLevel: 60_000)
    }

    /// Assinaturas de nome -> ferramenta do catalogo. "dir:" marca diretorio.
    private static let signatures: [(name: String, tool: ToolID?)] = [
        ("sessions.db", .devin),
        ("mimocode.db", .mimo),
        ("dir:dsh-usage", .dsh),
        ("usage_record.jsonl", .qwen),
        ("token-usage-", .qwen),
        ("updates.jsonl", .grok),
        ("session_search.sqlite", .grok),
        ("opencode.db", .opencode),
        ("db.sqlite", .zcode),
        ("state.db", .hermes),
        ("usage-ledger.json", .dsh),
        ("spend-ledger", nil),
        ("usage.db", nil),
        ("bito-wingman.db", nil),
        ("sessionIndex", nil),
        ("dir:user-history", .kimi),
        ("effect-ledger.jsonl", nil),
        ("telemetry", nil)
    ]

    /// Bases da procura, com profundidade e o que nao visitar. Na passagem pelo home ficam de fora so a
    /// `Library` (Application Support e base propria) e as raizes XDG (bases proprias). Mesa, Documentos e
    /// Downloads entram: o macOS pede permissao uma vez; negada, a pasta fica como ilegivel e a procura segue.
    struct Base {
        let url: URL
        let depth: Int
        var pruned: Set<String> = []
    }

    static func bases(home: URL) -> [Base] {
        let data = ToolID.dataHome(home: home)
        let config = ToolID.configHome(home: home)
        // A varredura do home pula o que tem base propria (pelo caminho relativo, quando fica dentro dele).
        let prefixo = home.path + "/"
        let elsewhere = Set(["Library"] + [data, config].compactMap {
            $0.path.hasPrefix(prefixo) ? String($0.path.dropFirst(prefixo.count)) : nil
        })
        return [
            Base(url: home, depth: 3, pruned: elsewhere),
            Base(url: home.appendingPathComponent("Library/Application Support"), depth: 2),
            // As mesmas raizes XDG dos leitores (`XDG_DATA_HOME`/`XDG_CONFIG_HOME` ou os caminhos padrao).
            Base(url: data, depth: 3),
            Base(url: config, depth: 2)
        ]
    }

    /// Uma passada: continua `progress` (ou comeca uma procura nova) ate acabar as bases ou o orcamento.
    public static func scan(
        home: URL = FileManager.default.homeDirectoryForCurrentUser,
        continuing progress: Progress? = nil, limits: Limits = .automatic, now: Date = Date()
    ) throws -> Progress {
        var state: Progress
        if let progress, !progress.isComplete {
            state = progress
        } else {
            state = Progress(startedAt: now)
            state.previousFinishedAt = progress?.finishedAt
            state.previousFindings = progress?.findings ?? []
        }
        let all = bases(home: home)
        // Lista de bases mudou desde a passada salva: volta para a mesma pasta; sumiu, recomeca daquela posicao.
        // Antes do orcamento: base nova comeca com o orcamento normal.
        if let path = state.basePath, state.base >= all.count || all[state.base].url.path != path {
            if let index = all.firstIndex(where: { $0.url.path == path }) {
                state.base = index
            } else {
                state.resumeAt = nil
                state.attempt = 0
            }
        }
        // Pasta que nao terminou na passada anterior: orcamento dobrado a cada tentativa.
        let scale = 1 << min(state.attempt, maxAttempts)
        let deadline = ContinuousClock.now.advanced(by: limits.duration * scale)
        var seen = Set(state.findings.map(\.path))
        var remaining = limits.maxEntries * scale
        while state.base < all.count {
            let base = all[state.base]
            state.basePath = base.url.path
            let scanner = BoundedScan(
                budget: .init(
                    maxDepth: base.depth, maxEntries: remaining,
                    maxEntriesPerTopLevel: limits.maxEntriesPerTopLevel, deadline: deadline),
                prunedPaths: base.pruned)
            let started = state.resumeAt
            let outcome = try scanner.walk(base.url, startAt: started) { url, isDirectory in
                guard let match = signatureMatch(url.lastPathComponent, directory: isDirectory) else { return true }
                if seen.insert(url.path).inserted { state.findings.append(Finding(path: url.path, tool: match)) }
                return false
            }
            state.visited += outcome.visited
            remaining -= outcome.visited
            state.truncated += outcome.truncated.map { base.url.appendingPathComponent($0).path }
            state.unreadable += outcome.unreadable.map { base.url.appendingPathComponent($0).standardizedFileURL.path }
            if let resume = outcome.resumeAt {
                state.stop(at: resume, started: started, cancelled: outcome.cancelled, base: base.url)
                break
            }
            state.base += 1
            state.resumeAt = nil
            state.attempt = 0
        }
        // Base revarrida depois de um realinhamento repetiria as mesmas pastas.
        var vistas = Set<String>()
        state.truncated = state.truncated.filter { vistas.insert($0).inserted }
        vistas.removeAll()
        state.unreadable = state.unreadable.filter { vistas.insert($0).inserted }
        if state.base >= all.count { state.finishedAt = now }
        state.findings.sort { $0.path < $1.path }
        return state
    }

    private static func signatureMatch(_ name: String, directory: Bool) -> ToolID?? {
        for (signature, tool) in signatures {
            if signature.hasPrefix("dir:") {
                if directory && name == String(signature.dropFirst("dir:".count)) { return .some(tool) }
            } else if !directory && name.contains(signature) {
                return .some(tool)
            }
        }
        return nil
    }
}
