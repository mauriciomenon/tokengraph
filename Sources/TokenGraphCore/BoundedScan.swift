import Foundation

/// Varredura de pastas com orcamento: profundidade, entradas visitadas, entradas por pasta de primeiro
/// nivel e prazo. Nao segue link simbolico (nem a propria base, se for link), nao desce em pacote (.app,
/// .photoslibrary) nem nas pastas cortadas, inclui pastas ocultas (as ferramentas guardam dados em
/// `~/.algo`) e confere cancelamento e prazo a cada lote de entradas. Serve a descoberta de fontes e a
/// validacao de origens manuais; os leitores e os carimbos das raizes conhecidas continuam completos.
///
/// Retomada: as pastas de primeiro nivel sao percorridas em ordem de nome; ao estourar o prazo, o total ou
/// ao ser cancelada, o resultado diz o nome da pasta onde recomecar (`resumeAt`, refeita do inicio). Uma
/// pasta de primeiro nivel que passa do proprio teto e cortada (`truncated`) e a varredura segue nas
/// seguintes, entao uma pasta enorme nunca prende a busca. Listagens internas param no teto restante,
/// sem materializar pastas gigantes.
struct BoundedScan {
    struct Budget: Sendable {
        var maxDepth: Int
        var maxEntries: Int
        var maxEntriesPerTopLevel: Int
        var deadline: ContinuousClock.Instant
    }

    struct Outcome: Sendable, Equatable {
        /// Entradas visitadas nesta chamada.
        var visited = 0
        /// Nome da pasta de primeiro nivel onde recomecar; nil = base inteira percorrida.
        var resumeAt: String?
        /// Parou por cancelamento (o que foi visto vale; continua em `resumeAt`).
        var cancelled = false
        /// Pastas de primeiro nivel cortadas pelo teto proprio (nomes).
        var truncated: [String] = []
        /// Pastas que nao puderam ser listadas (caminho relativo a base).
        var unreadable: [String] = []
    }

    /// Nomes onde nunca se desce: pesados, de sistema, sem historico de consumo ou protegidos pelo macOS
    /// (listar AddressBook, CallHistory e afins pede permissao de Contatos e outras).
    static let defaultPrunedNames: Set<String> = [
        "node_modules", ".git", "Caches", "Cache", "logs", "Containers", "Group Containers",
        "Saved Application State", "Application Scripts", "CrashReporter", "workspaces", "runtimes",
        "extensions", "builtin_skills", "tool-output", ".Trash", "Mobile Documents", "CloudStorage",
        "MobileSync", "Photos Library.photoslibrary", "DerivedData", ".npm", ".cache", ".cargo", ".rustup",
        ".gradle", ".m2", ".docker", ".orbstack", ".colima",
        "AddressBook", "CallHistoryDB", "CallHistoryTransactions", "com.apple.TCC", "Knowledge", "FaceTime"
    ]

    /// Lote de entradas entre conferencias de prazo e cancelamento.
    static let checkEvery = 128
    /// Teto de entradas listadas no primeiro nivel da base.
    static let maxTopLevel = 100_000

    let budget: Budget
    /// Caminhos relativos a base onde nunca se desce (ex.: `Library` e `Documents` na passagem pelo home:
    /// a Library tem base propria e as pastas protegidas do macOS pediriam permissao). Relativos porque o
    /// mesmo lugar pode aparecer com e sem `/private` no caminho absoluto.
    let prunedPaths: Set<String>
    /// Nomes onde nunca se desce. A validacao de origem manual passa os do leitor da ferramenta.
    var prunedNames: Set<String> = BoundedScan.defaultPrunedNames
    var now: () -> ContinuousClock.Instant = { ContinuousClock.now }

    private static let keys: [URLResourceKey] = [.isSymbolicLinkKey, .isDirectoryKey, .isPackageKey]

    /// Percorre `base` a partir da pasta de primeiro nivel `startAt` (nome; a primeira com nome maior ou
    /// igual, entao uma pasta que sumiu nao faz pular outra). `visit` recebe cada entrada (pasta ou
    /// arquivo, nunca link) e devolve se deve descer nela (so vale para pasta).
    func walk(
        _ base: URL, startAt: String? = nil, visit: (URL, _ isDirectory: Bool) throws -> Bool
    ) throws -> Outcome {
        var outcome = Outcome()
        // Base que e link (ex.: ~/.config -> ~/Documents) contornaria as podas: fica de fora.
        guard FileManager.default.fileExists(atPath: base.path),
              (try? base.resourceValues(forKeys: [.isSymbolicLinkKey]))?.isSymbolicLink != true else {
            return outcome
        }
        // Base com mais que isso no primeiro nivel nao e home de usuario: o excesso fica de fora (teto de memoria).
        var listing = list(base, limit: Self.maxTopLevel)
        if listing.failed { outcome.unreadable.append(".") }
        listing.urls.sort { $0.lastPathComponent < $1.lastPathComponent }
        let top = listing.urls.filter { startAt == nil || $0.lastPathComponent >= startAt! }
        for first in top {
            var stack: [(url: URL, relative: String, depth: Int)] = [(first, first.lastPathComponent, 0)]
            var inTopLevel = 0
            while let (url, relative, depth) = stack.popLast() {
                if outcome.visited % Self.checkEvery == 0 {
                    if Task.isCancelled {
                        outcome.cancelled = true
                        return stopped(outcome, at: first)
                    }
                    if now() >= budget.deadline { return stopped(outcome, at: first) }
                }
                if outcome.visited >= budget.maxEntries { return stopped(outcome, at: first) }
                if inTopLevel >= budget.maxEntriesPerTopLevel {
                    outcome.truncated.append(first.lastPathComponent)
                    break
                }
                outcome.visited += 1
                inTopLevel += 1
                guard !prunedPaths.contains(relative), let kind = kind(of: url) else { continue }
                let descend = try visit(url, kind == .directory)
                guard kind == .directory, descend, depth < budget.maxDepth else { continue }
                // Listagem interna limitada ao que ainda cabe nesta pasta de primeiro nivel.
                let children = list(url, limit: budget.maxEntriesPerTopLevel - inTopLevel + 1)
                if children.failed { outcome.unreadable.append(relative) }
                stack.append(contentsOf: children.urls.reversed().map {
                    ($0, relative + "/" + $0.lastPathComponent, depth + 1)
                })
            }
        }
        return outcome
    }

    private func stopped(_ outcome: Outcome, at first: URL) -> Outcome {
        var result = outcome
        result.resumeAt = first.lastPathComponent
        return result
    }

    private enum Kind { case directory, file }

    /// Pacote conta como arquivo (nao se desce); link simbolico e nome cortado somem da varredura.
    private func kind(of url: URL) -> Kind? {
        guard !prunedNames.contains(url.lastPathComponent) else { return nil }
        let values = try? url.resourceValues(forKeys: Set(Self.keys))
        if values?.isSymbolicLink == true { return nil }
        guard values?.isDirectory == true else { return .file }
        return values?.isPackage == true ? .file : .directory
    }

    /// Filhos de uma pasta, lidos um a um ate `limit` (pasta gigante nao e materializada inteira).
    /// `failed`: a pasta nao pode ser listada (permissao, disco), diferente de pasta vazia.
    private func list(_ url: URL, limit: Int) -> (urls: [URL], failed: Bool) {
        var failed = false
        guard let enumerator = FileManager.default.enumerator(
            at: url, includingPropertiesForKeys: Self.keys, options: [.skipsSubdirectoryDescendants],
            errorHandler: { _, error in
                // Pasta que nao existe (base ausente, apagada durante a busca) e vazia, nao ilegivel.
                if (error as NSError).code != NSFileReadNoSuchFileError { failed = true }
                return true
            })
        else { return ([], true) }
        var urls: [URL] = []
        while urls.count < limit, let next = enumerator.nextObject() as? URL {
            urls.append(next)
        }
        return (urls, failed)
    }
}
