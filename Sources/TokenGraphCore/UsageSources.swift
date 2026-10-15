import Foundation

// Compartilhado pelos carregadores e pelos stamps do cache.
enum UsageSources {
    /// Raizes cobertas por leitura, stamps e reutilizacao de cache.
    /// Cursor fica restrito ao banco da GUI; as demais somam as fontes
    /// customizadas definidas na janela de ferramentas.
    static func stampRoots(for tool: ToolID, custom: [URL] = []) -> [URL] {
        if tool == .cursor {
            return [AppPaths.cursorStateDatabase]
        }
        // Canonico primeiro e dedupe pelo caminho resolvido: origem declarada
        // dentro de outra ja coberta (ou repetida) contava o mesmo arquivo duas
        // vezes e dobrava o total da ferramenta.
        var vistos = Set<String>()
        var saida: [URL] = []
        for url in tool.sessionRoots + custom {
            let chave = url.resolvingSymlinksInPath().path
            // Repetida ou DENTRO de uma raiz ja vista: essa segunda leitura
            // somaria os mesmos arquivos. Origem que CONTEM uma raiz ja vista
            // (pai, ex.: `~/.omp` para a canonica `~/.omp/agent/sessions`) fica:
            // o conteudo fora da canonica existe e precisa ser lido — a
            // subarvore canonica e pulada na leitura por `coveredSubroots`.
            guard !vistos.contains(where: { $0 == chave || chave.hasPrefix($0 + "/") }) else { continue }
            vistos.insert(chave)
            saida.append(url)
        }
        return saida
    }

    /// Origens customizadas que a leitura canonica NAO cobre. Passa pelo mesmo
    /// dedupe de `stampRoots` (repetida, dentro ou acima de outra raiz) e depois
    /// descarta o que e a propria raiz canonica: sem isso a varredura generica,
    /// que e recursiva, leria de novo os arquivos ja lidos pelo carregador
    /// dedicado, dobrando o consumo — e o carimbo nunca veria essa leitura.
    static func extraRoots(for tool: ToolID, custom: [URL]) -> [URL] {
        let canonicas = Set(tool.sessionRoots.map { $0.resolvingSymlinksInPath().path })
        return stampRoots(for: tool, custom: custom).filter {
            !canonicas.contains($0.resolvingSymlinksInPath().path)
        }
    }

    /// Raizes canonicas que ficam DENTRO de uma origem extra: a leitura da origem
    /// pula essas subarvores, porque os mesmos arquivos ja vem pelo carregador
    /// dedicado (ler de novo contaria o mesmo consumo duas vezes).
    static func coveredSubroots(for tool: ToolID, custom: [URL]) -> [URL] {
        let extras = extraRoots(for: tool, custom: custom).map { $0.resolvingSymlinksInPath().path }
        return tool.sessionRoots.filter { canonica in
            let caminho = canonica.resolvingSymlinksInPath().path
            return extras.contains { extra in caminho != extra && caminho.hasPrefix(extra + "/") }
        }
    }

    static func excludedDirectories(for tool: ToolID) -> Set<String> {
        switch tool {
        case .claude, .codex, .piCLI, .qwen, .grok, .gemini, .zcode, .hermes, .opencode, .cursor:
            []
        default:
            ExtraJSONLLoader.excludedDirectories
        }
    }

    private static let extensionRegistry: [ToolID: Set<String>] = [
        .claude: ["jsonl"], .codex: ["jsonl", "zst"], .piCLI: ["jsonl"], .qwen: ["jsonl"], .grok: ["jsonl"],
        .gemini: ["json"], .agy: ["db"], .copilot: ["db", "jsonl"], .dsh: ["json", "jsonl", "zstd"],
        .zcode: ["jsonl", "sqlite"], .opencodex: ["jsonl"], .hermes: ["db"], .opencode: ["db", "json"],
        .devin: ["db", "vscdb"], .mimo: ["db"], .bito: ["db"], .cursor: ["vscdb"]
    ]

    static func extensions(for tool: ToolID) -> Set<String> {
        return extensionRegistry[tool] ?? ["json", "jsonl"]
    }

    static func accepts(_ file: URL, tool: ToolID, in root: URL) -> Bool {
        let ext = file.pathExtension.lowercased()
        guard extensions(for: tool).contains(ext) else { return false }
        let file = file.resolvingSymlinksInPath()
        let root = root.resolvingSymlinksInPath()
        guard file.path == root.path || file.path.hasPrefix(root.path + "/") else { return false }
        let relative = Array(file.pathComponents.dropFirst(root.pathComponents.count))
        return acceptsSource(file, tool: tool, relative: relative, root: root, ext: ext)
    }

    private static func acceptsSource(
        _ file: URL, tool: ToolID, relative: [String], root: URL, ext: String
    ) -> Bool {
        switch tool {
        case .qwen, .grok, .gemini:
            return acceptsChatTranscript(file, tool: tool, relative: relative, root: root)
        case .opencode:
            return (ext == "db" && relative.count == 1 && file.lastPathComponent.hasPrefix("opencode"))
                || (ext == "json" && relative.starts(with: ["storage", "message"]))
        case .copilot:
            if ext == "db" {
                return relative.count <= 1 && ["data.db", "session-store.db"].contains(file.lastPathComponent)
            }
            return file.lastPathComponent == "events.jsonl"
                && (relative.isEmpty || relative.count == 2 && root.lastPathComponent == "session-state"
                    || relative.count == 3 && relative.first == "session-state")
        case .agy, .dsh, .hermes, .zcode, .opencodex, .devin, .mimo, .cursor:
            return acceptsDatabase(file, tool: tool, relative: relative, ext: ext)
        case .codex:
            // O Codex comprime sessoes antigas em `.jsonl.zst`.
            return ext != "zst" || file.deletingPathExtension().pathExtension == "jsonl"
        case .claude, .piCLI:
            return true
        case .minimax:
            // Consumo so em arquivos `.jsonl` sob `sessions` (`messages.jsonl`, `snapshots/g*.jsonl`). O resto da pasta
            // (credenciais, catalogo de modelos, memoria) o app regrava o tempo todo e nao tem
            // tokens; contar isso como fonte fazia o MiniMax reler a cada recarga.
            // Origem customizada continua aceita pelo catalogo generico.
            if tool.sessionRoots.contains(where: { $0.resolvingSymlinksInPath().path == root.path }) {
                return ext == "jsonl" && relative.contains("sessions")
            }
            return ExtraJSONLLoader.isUsageFile(file, in: root)
        default:
            return ExtraJSONLLoader.isUsageFile(file, in: root)
        }
    }

    private static func acceptsDatabase(_ file: URL, tool: ToolID, relative: [String], ext: String) -> Bool {
        switch tool {
        case .agy:
            // O CLI do Antigravity le so o indice de conversas no topo da pasta
            // do CLI; os transcripts (fonte real do consumo) ficam em pasta
            // OCULTA e sao lidos direto pelo caminho, sem varredura.
            return relative.count == 1 && file.lastPathComponent == "conversation_summaries.db"
        case .dsh:
            return ext != "zstd" || file.deletingPathExtension().pathExtension == "jsonl"
        case .hermes:
            return file.lastPathComponent == "state.db" && relative.isEmpty
        case .zcode:
            return ext == "jsonl" || (relative.isEmpty && file.lastPathComponent == "db.sqlite")
        case .opencodex:
            return relative.count == 1 && file.lastPathComponent == "usage.jsonl"
        case .devin:
            // As raizes sao arquivos: o banco do CLI e os state.vscdb das GUIs.
            // Sem stamp valido aqui o cache reusa para sempre os eventos antigos.
            return relative.isEmpty
                && ((ext == "db" && file.lastPathComponent == "sessions.db")
                    || (ext == "vscdb" && file.lastPathComponent == "state.vscdb"))
        case .mimo:
            // Raiz ~/.local/share/mimocode com o banco do MiMoCode (CLI mimo
            // e Xiaomi MiMo AI compartilham o mesmo motor).
            return relative.count == 1 && file.lastPathComponent == "mimocode.db"
        case .cursor:
            return relative.isEmpty && file.lastPathComponent == "state.vscdb"
        default:
            return false
        }
    }

    /// Arquivos que nao sao fonte de consumo mas mudam o que o leitor produz: entram nos carimbos (a
    /// mudanca invalida o cache) e nunca na leitura. Grok: `summary.json` traz o `session_kind`
    /// (origem headless) ao lado do `updates.jsonl`.
    static func isStampedEvidence(_ file: URL, tool: ToolID) -> Bool {
        tool == .grok && file.lastPathComponent == "summary.json"
    }

    /// Transcripts de chat em raizes proprias (Qwen, Grok e Gemini).
    private static func acceptsChatTranscript(
        _ file: URL, tool: ToolID, relative: [String], root: URL
    ) -> Bool {
        switch tool {
        case .qwen:
            return (relative.first == "usage" && file.lastPathComponent.hasPrefix("token-usage-"))
                || (relative.count == 1 && file.lastPathComponent == "usage_record.jsonl")
                || (relative.first == "projects" && file.deletingLastPathComponent().lastPathComponent == "chats")
        case .grok:
            return root.lastPathComponent == "sessions" && file.lastPathComponent == "updates.jsonl"
        default:
            return (root.lastPathComponent == "tmp" || relative.first == "tmp")
                && file.deletingLastPathComponent().lastPathComponent == "chats"
                && file.lastPathComponent.hasPrefix("session-")
        }
    }
}
