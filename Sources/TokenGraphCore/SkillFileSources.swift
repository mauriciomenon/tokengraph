import Foundation

/// Fontes de skill em arquivos (JSONL e JSONL comprimido) lidas por arquivo: so
/// o arquivo cujo carimbo mudou e relido. As transcricoes do Claude passam de
/// 1 GB e mudam a cada minuto; reler a fonte inteira a cada carga nao cabe.
extension SkillUsageLoader {
    struct FileSkillSource: Sendable {
        var id: String
        var tool: String
        var roots: [URL]
        var extensions: Set<String>
        /// Linha sem nenhum destes textos nem vira `String` (filtro barato antes do JSON).
        var needles: [String] = []
        /// Arquivo que nao e transcricao (copias de historico, sidecars).
        var accepts: @Sendable (URL) -> Bool = { _ in true }
        /// Arquivos fora do alcance da varredura (pasta oculta do Antigravity).
        var listFiles: (@Sendable () -> [URL])?
        var parse: @Sendable (URL, FileSkillSource) throws -> [SkillEvent]
        /// Skills instaladas nesta maquina, para reconhecer skill injetada inteira (vazio em testes).
        var injection: SkillInjectionIndex = .empty
    }

    static func fileSources(injection: SkillInjectionIndex = .empty) -> [FileSkillSource] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        func pasta(_ caminho: String) -> URL { home.appendingPathComponent(caminho) }
        let mirrors = (try? FileManager.default.contentsOfDirectory(
            at: pasta(".cc-mirror"), includingPropertiesForKeys: nil)) ?? []
        return [
            FileSkillSource(
                id: "claude-jsonl", tool: ToolID.claude.rawValue, roots: [pasta(".claude/projects")],
                extensions: ["jsonl"], needles: claudeNeedles, parse: parseClaude, injection: injection),
            FileSkillSource(
                id: "ccmirror-jsonl", tool: ToolID.ccMirror.rawValue,
                roots: mirrors.map { $0.appendingPathComponent("config/projects") },
                extensions: ["jsonl"], needles: claudeNeedles, parse: parseClaude, injection: injection),
            FileSkillSource(
                id: "qoder-jsonl", tool: ToolID.qcoder.rawValue, roots: [pasta(".qoder/projects")],
                extensions: ["jsonl"], needles: claudeNeedles, parse: parseClaude, injection: injection),
            FileSkillSource(
                id: "copilot-jsonl", tool: ToolID.copilot.rawValue, roots: [pasta(".copilot/session-state")],
                extensions: ["jsonl"], needles: ["\"toolName\":\"skill\""], parse: parseCopilot),
            FileSkillSource(
                id: "grok-jsonl", tool: ToolID.grok.rawValue, roots: [pasta(".grok/sessions")],
                extensions: ["jsonl"], needles: ["SKILL.md"],
                accepts: { $0.lastPathComponent == "updates.jsonl" }, parse: parseGrok),
            FileSkillSource(
                id: "dsh-zstd", tool: ToolID.dsh.rawValue, roots: [pasta(".dsh/sessions")],
                extensions: ["zstd"], parse: parseDSH),
            FileSkillSource(
                id: "minimax-jsonl", tool: ToolID.minimax.rawValue, roots: [pasta(".minimax/v2/sessions")],
                extensions: ["jsonl"],
                accepts: { $0.lastPathComponent == "messages.jsonl" }, parse: parseMiniMax),
            FileSkillSource(
                id: "agy-jsonl", tool: ToolID.agy.rawValue, roots: [],
                extensions: ["jsonl"], needles: ["SKILL.md"],
                // O transcript fica em `.system_generated`, pasta oculta que a varredura pula.
                listFiles: { [brain = pasta(".gemini/antigravity-cli/brain")] in
                    let conversas = try? FileManager.default.contentsOfDirectory(
                        at: brain, includingPropertiesForKeys: nil)
                    return (conversas ?? [])
                        .map { $0.appendingPathComponent(".system_generated/logs/transcript_full.jsonl") }
                        .filter { FileManager.default.fileExists(atPath: $0.path) }
                },
                parse: parseAntigravity),
            FileSkillSource(
                id: "pi-jsonl", tool: ToolID.piCLI.rawValue, roots: [pasta(".pi/agent/sessions")],
                extensions: ["jsonl"], parse: parsePi, injection: injection),
            FileSkillSource(
                id: "omp-jsonl", tool: ToolID.omp.rawValue, roots: [pasta(".omp/agent/sessions")],
                extensions: ["jsonl"], parse: parsePi, injection: injection)
        ]
    }

    /// Chamada da ferramenta `Skill` e hook de inicio de sessao (Claude grava
    /// `hookEvent`, o Qoder `hookEventName`).
    static let claudeNeedles = [
        "\"name\":\"Skill\"", "\"hookEvent\":\"SessionStart\"", "\"hookEventName\":\"SessionStart\"",
        "\"hookName\":\"SessionStart"
    ]

    // MARK: - Nome da skill a partir do arquivo lido

    /// Nome da skill pelo caminho do SKILL.md lido: a pasta que contem o arquivo.
    /// Skill de plugin ganha o prefixo do plugin (`plugin:skill`), como o Claude
    /// e o Devin ja gravam: `.../plugins/cache/<loja>/<plugin>/<versao>/skills/<skill>/SKILL.md`
    /// e `.../installed-plugins/<plugin>-<hash>/skills/<skill>/SKILL.md`. Plugin que
    /// e a propria skill (SKILL.md na raiz da versao) fica so com o nome do plugin.
    static func skillName(fromSkillFile caminho: String) -> String? {
        let limpo = caminho.trimmingCharacters(in: CharacterSet(charactersIn: "\"' `"))
        guard limpo.hasSuffix("/SKILL.md") || limpo.hasSuffix("/skill.md") else { return nil }
        let partes = limpo.split(separator: "/").map(String.init).dropLast()
        guard var skill = partes.last else { return nil }
        // So arquivo dentro de uma pasta de skills (ou de plugin) e skill: um
        // SKILL.md solto num repositorio e documento, nao skill instalada.
        let pastaDeSkills = partes.dropLast().contains {
            $0.hasPrefix("skills") || $0 == "plugins" || $0 == "installed-plugins"
        }
        guard pastaDeSkills else { return nil }
        var plugin: String?
        if let cache = partes.lastIndex(of: "cache"), cache > 0, partes[cache - 1] == "plugins",
            partes.count > cache + 2 {
            plugin = partes[cache + 2]
            let versao = partes.count > cache + 3 ? partes[cache + 3] : ""
            if skill == versao { skill = plugin ?? skill }
        } else if let instalados = partes.lastIndex(of: "installed-plugins"), partes.count > instalados + 1 {
            let pasta = partes[instalados + 1]
            if let traco = pasta.lastIndex(of: "-") { plugin = String(pasta[..<traco]) } else { plugin = pasta }
        }
        let nome = plugin.map { $0 == skill ? skill : "\($0):\(skill)" } ?? skill
        return validSkillName(nome) ? nome : (validSkillName(skill) ? skill : nil)
    }

    /// Caminhos de SKILL.md citados num texto de comando (`cat a/SKILL.md b/SKILL.md`).
    static func skillFiles(inCommand comando: String) -> [String] {
        comando.split(whereSeparator: { $0 == " " || $0 == "\n" || $0 == ";" || $0 == "&" || $0 == "|" })
            .map { String($0).trimmingCharacters(in: CharacterSet(charactersIn: "\"'`()")) }
            .filter { $0.hasSuffix("/SKILL.md") }
    }

    // MARK: - Leitores por ferramenta

    static func object(_ line: String) -> [String: Any]? {
        JSONValue.object((try? JSONSerialization.jsonObject(with: Data(line.utf8))) ?? nil)
    }

    /// Argumentos de chamada: objeto ou texto JSON (DSH grava como texto).
    static func arguments(_ value: Any?) -> [String: Any]? {
        if let objeto = JSONValue.object(value) { return objeto }
        guard let texto = value as? String else { return nil }
        return object(texto)
    }

    private static func forEachLine(_ file: URL, _ source: FileSkillSource, _ body: (String) throws -> Void) throws {
        if file.pathExtension == "zstd" || file.pathExtension == "zst" {
            try ZstdJSONL.forEachLine(in: file, body)
        } else {
            try FileWalker.forEachJSONL(in: file, requiring: source.needles.map { Data($0.utf8) }, body)
        }
    }

    /// Claude Code (e formatos iguais: CC Mirror, Qoder): bloco `tool_use` com
    /// nome `Skill` na mensagem do assistente e skill injetada por hook de inicio
    /// de sessao (`hookInjection`). A lista de skills disponiveis (`skill_listing`)
    /// e a reinjecao apos compactar (`invoked_skills`) nao contam.
    static func parseClaude(_ file: URL, _ source: FileSkillSource) throws -> [SkillEvent] {
        var events: [SkillEvent] = []
        var vistos = Set<String>()
        var semModelo: [Int] = []
        try forEachLine(file, source) { line in
            guard let record = object(line), let date = JSONValue.date(record["timestamp"]) else { return }
            if let injecao = hookInjection(record, index: source.injection) {
                for name in injecao.skills {
                    let chave = (injecao.id ?? "\(date.timeIntervalSince1970)") + "|" + name
                    guard vistos.insert(chave).inserted else { continue }
                    semModelo.append(events.count)
                    events.append(SkillEvent(skill: name, model: "", date: date, tool: source.tool))
                }
                return
            }
            guard JSONValue.string(record["type"]) == "assistant",
                let message = JSONValue.object(record["message"]),
                let content = message["content"] as? [Any]
            else { return }
            let model = JSONValue.string(message["model"]).map(Aggregation.normalizedModel) ?? ""
            for item in content {
                guard let call = JSONValue.object(item), JSONValue.string(call["type"]) == "tool_use",
                    JSONValue.string(call["name"]) == "Skill",
                    let input = JSONValue.object(call["input"]),
                    let name = JSONValue.string(input["skill"]), validSkillName(name)
                else { continue }
                let chave = JSONValue.string(call["id"]) ?? "\(date.timeIntervalSince1970)|\(name)"
                guard vistos.insert(chave).inserted else { continue }
                events.append(SkillEvent(skill: name, model: model, date: date, tool: source.tool))
            }
        }
        try fillModels(of: &events, at: semModelo, file: file)
        return events
    }

    /// Copilot CLI: `tool.execution_start` da ferramenta `skill`.
    static func parseCopilot(_ file: URL, _ source: FileSkillSource) throws -> [SkillEvent] {
        var events: [SkillEvent] = []
        var vistos = Set<String>()
        try forEachLine(file, source) { line in
            guard let record = object(line), JSONValue.string(record["type"]) == "tool.execution_start",
                let data = JSONValue.object(record["data"]), JSONValue.string(data["toolName"]) == "skill",
                let argumentosDaChamada = arguments(data["arguments"]),
                let name = JSONValue.string(argumentosDaChamada["skill"]), validSkillName(name),
                let date = JSONValue.date(record["timestamp"])
            else { return }
            let chave = JSONValue.string(data["toolCallId"]) ?? "\(date.timeIntervalSince1970)|\(name)"
            guard vistos.insert(chave).inserted else { return }
            let model = JSONValue.string(data["model"]).map(Aggregation.normalizedModel) ?? ""
            events.append(SkillEvent(skill: name, model: model, date: date, tool: source.tool))
        }
        return events
    }

    /// Grok: nao tem ferramenta de skill; a skill entra quando o agente le o
    /// SKILL.md (`tool_call` com `rawInput.target_file`). O modelo vem do
    /// `chat_history.jsonl` da mesma sessao.
    static func parseGrok(_ file: URL, _ source: FileSkillSource) throws -> [SkillEvent] {
        var events: [SkillEvent] = []
        var vistos = Set<String>()
        var modelo: String?
        try forEachLine(file, source) { line in
            guard let record = object(line), let params = JSONValue.object(record["params"]),
                let update = JSONValue.object(params["update"]),
                JSONValue.string(update["sessionUpdate"]) == "tool_call",
                let raw = JSONValue.object(update["rawInput"]),
                let alvo = JSONValue.string(raw["target_file"]) ?? JSONValue.string(raw["path"]),
                let name = skillName(fromSkillFile: alvo),
                let date = JSONValue.date(record["timestamp"])
            else { return }
            let chave = JSONValue.string(update["toolCallId"]) ?? "\(date.timeIntervalSince1970)|\(name)"
            guard vistos.insert(chave).inserted else { return }
            if modelo == nil { modelo = grokModel(session: file.deletingLastPathComponent()) }
            events.append(SkillEvent(skill: name, model: modelo ?? "", date: date, tool: source.tool))
        }
        return events
    }

    private static func grokModel(session: URL) -> String {
        let historico = session.appendingPathComponent("chat_history.jsonl")
        var modelo = ""
        try? FileWalker.forEachJSONL(in: historico, requiring: [Data("model_id".utf8)]) { line in
            guard modelo.isEmpty, let record = object(line),
                let nome = JSONValue.string(record["model_id"]), !nome.isEmpty
            else { return }
            modelo = Aggregation.normalizedModel(nome)
        }
        return modelo
    }

    /// DSH: `tool/call` da ferramenta `skill`; o modelo vem do cabecalho do pedido.
    static func parseDSH(_ file: URL, _ source: FileSkillSource) throws -> [SkillEvent] {
        var events: [SkillEvent] = []
        var vistos = Set<String>()
        var modelo = ""
        try forEachLine(file, source) { line in
            guard let record = object(line), let data = JSONValue.object(record["data"]) else { return }
            let tipo = JSONValue.string(record["type"])
            if tipo == "request/header", let header = JSONValue.object(data["header"]),
                let config = JSONValue.object(header["config"]), let nome = JSONValue.string(config["model"]) {
                modelo = Aggregation.normalizedModel(nome)
                return
            }
            guard tipo == "tool/call", JSONValue.string(data["name"]) == "skill",
                let argumentosDaChamada = arguments(data["arguments"]),
                let name = JSONValue.string(argumentosDaChamada["name"]), validSkillName(name),
                let date = JSONValue.date(record["time"])
            else { return }
            let chave = JSONValue.string(data["callId"]) ?? "\(date.timeIntervalSince1970)|\(name)"
            guard vistos.insert(chave).inserted else { return }
            events.append(SkillEvent(skill: name, model: modelo, date: date, tool: source.tool))
        }
        return events
    }

    /// MiniMax: resultado da ferramenta `skill` com a skill encontrada.
    static func parseMiniMax(_ file: URL, _ source: FileSkillSource) throws -> [SkillEvent] {
        var events: [SkillEvent] = []
        var vistos = Set<String>()
        var modelo = ""
        try forEachLine(file, source) { line in
            guard let record = object(line), let message = JSONValue.object(record["message"]) else { return }
            if JSONValue.string(message["role"]) == "assistant", let nome = JSONValue.string(message["model"]) {
                modelo = Aggregation.normalizedModel(nome)
                return
            }
            guard JSONValue.string(message["role"]) == "toolResult",
                JSONValue.string(message["toolName"]) == "skill",
                let details = JSONValue.object(message["details"]), details["found"] as? Bool == true,
                let name = JSONValue.string(details["skill"]), validSkillName(name),
                let date = JSONValue.date(message["timestamp"])
            else { return }
            let chave = JSONValue.string(message["toolCallId"]) ?? "\(date.timeIntervalSince1970)|\(name)"
            guard vistos.insert(chave).inserted else { return }
            events.append(SkillEvent(skill: name, model: modelo, date: date, tool: source.tool))
        }
        return events
    }

    /// Antigravity CLI: leitura de SKILL.md (`view_file`/`read_file`). Sem modelo por passo.
    static func parseAntigravity(_ file: URL, _ source: FileSkillSource) throws -> [SkillEvent] {
        var events: [SkillEvent] = []
        var vistos = Set<String>()
        try forEachLine(file, source) { line in
            guard let record = object(line), let calls = record["tool_calls"] as? [Any],
                let date = JSONValue.date(record["created_at"])
            else { return }
            let passo = String(describing: record["step_index"] ?? date.timeIntervalSince1970)
            for item in calls {
                guard let call = JSONValue.object(item),
                    ["view_file", "read_file"].contains(JSONValue.string(call["name"]) ?? "")
                else { continue }
                let argumentos = arguments(call["args"]) ?? [:]
                let alvo = ["AbsolutePath", "absolute_path", "path", "file_path", "target_file"]
                    .lazy.compactMap { JSONValue.string(argumentos[$0]) }.first
                guard let alvo, let name = skillName(fromSkillFile: alvo),
                    vistos.insert("\(passo)|\(name)").inserted
                else { continue }
                events.append(SkillEvent(skill: name, model: "", date: date, tool: source.tool))
            }
        }
        return events
    }

    /// pi e omp: chamada `read` do SKILL.md (ou `skill://<nome>` no omp, sem
    /// subarquivo) e skill injetada inteira no prompt de sistema (o ponytail no
    /// pi), com o modelo do ultimo `model_change`. Listagem de pastas e catalogo
    /// no prompt nao contam.
    static func parsePi(_ file: URL, _ source: FileSkillSource) throws -> [SkillEvent] {
        var events: [SkillEvent] = []
        var vistos = Set<String>()
        var modeloAtual = ""
        // Filtro estrutural: mensagem de sistema passa inteira (a injecao pode nao citar nada).
        let marcas = ["SKILL.md", "skill://", "\"model_change\"", "\"role\":\"system\"", "\"role\": \"system\""]
        try forEachLine(file, source) { line in
            guard marcas.contains(where: line.contains), let record = object(line),
                let date = JSONValue.date(record["timestamp"])
            else { return }
            if JSONValue.string(record["type"]) == "model_change", let nome = JSONValue.string(record["modelId"]) {
                modeloAtual = Aggregation.normalizedModel(nome)
                return
            }
            guard JSONValue.string(record["type"]) == "message",
                let message = JSONValue.object(record["message"])
            else { return }
            if JSONValue.string(message["role"]) == "system" {
                let chave = JSONValue.string(record["id"]) ?? "\(date.timeIntervalSince1970)"
                events += systemInjections(message, index: source.injection)
                    .filter { vistos.insert(chave + "|" + $0).inserted }
                    .map { SkillEvent(skill: $0, model: modeloAtual, date: date, tool: source.tool) }
                return
            }
            guard let content = message["content"] as? [Any] else { return }
            let model = JSONValue.string(message["model"]).map(Aggregation.normalizedModel) ?? ""
            for item in content {
                guard let call = JSONValue.object(item), JSONValue.string(call["type"]) == "toolCall",
                    JSONValue.string(call["name"]) == "read",
                    let argumentos = arguments(call["arguments"]),
                    let caminho = JSONValue.string(argumentos["path"])
                else { continue }
                let name: String?
                if caminho.hasPrefix("skill://") {
                    let resto = String(caminho.dropFirst("skill://".count))
                    name = resto.contains("/") || !validSkillName(resto) ? nil : resto
                } else {
                    name = skillName(fromSkillFile: caminho)
                }
                guard let name else { continue }
                let chave = JSONValue.string(call["id"]) ?? "\(date.timeIntervalSince1970)|\(name)"
                guard vistos.insert(chave).inserted else { continue }
                events.append(SkillEvent(skill: name, model: model, date: date, tool: source.tool))
            }
        }
        return events
    }
}
