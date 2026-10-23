import Foundation
#if canImport(Darwin)
    import Darwin
#elseif canImport(Glibc)
    import Glibc
#endif

/// Evento de invocacao de skill: qual skill, por qual modelo, quando e em
/// qual ferramenta. A ferramenta e a origem real da chamada (zcode, devin,
/// mimocode, opencode); o bundle da skill continua acessivel pelo prefixo.
public struct SkillEvent: Sendable, Equatable, Codable {
    public var skill: String
    public var model: String
    public var date: Date
    /// Ferramenta que invocou a skill.
    public var tool: String

    /// Bundle da skill quando o nome tem prefixo: superpowers:brainstorming.
    public var bundle: String {
        if let colon = skill.firstIndex(of: ":"),
            skill.distance(from: skill.startIndex, to: colon) <= 30 {
            return String(skill[..<colon])
        }
        return skill
    }

    public init(skill: String, model: String, date: Date, tool: String = "zcode") {
        self.skill = skill
        self.model = model
        self.date = date
        self.tool = tool
    }
}

/// Contagem de invocacoes de skills: le o db.sqlite do zcode (estruturado,
/// indexado, com modelo e timestamp por chamada — sem parsear GB de rollout).
/// Fonte: tabela part com type=tool tool=Skill; modelo da ultima msg user.
public enum SkillUsageLoader {
    public struct SkillStat: Identifiable, Sendable, Equatable {
        public var name: String
        public var calls: Int
        public var id: String { name }
        public init(name: String, calls: Int) {
            self.name = name
            self.calls = calls
        }
    }

    /// Mapa thread -> modelo do banco de estado do Codex (o item do historico
    /// nao guarda modelo; `thread_id` e a mesma chave nos dois). Linha sem modelo (ou com
    /// modelo vazio) fica de fora: o evento sai sem rotulo em vez de inventado.
    static func threadModels(in banco: URL) throws -> [String: String] {
        let linhas = try SQLite.withSnapshot(of: banco) { session in
            let columns = Set(try SQLite.query(session, sql: "PRAGMA table_info(threads)").compactMap { $0["name"] })
            guard columns.contains("model") else { return [[String: String]]() }
            return try SQLite.query(
                session, sql: "SELECT id, model FROM threads WHERE model IS NOT NULL AND model <> ''")
        }
        var modelos: [String: String] = [:]
        for linha in linhas {
            guard let id = linha["id"], !id.isEmpty,
                let modelo = linha["model"], !modelo.isEmpty
            else { continue }
            modelos[id] = Aggregation.normalizedModel(modelo)
        }
        return modelos
    }

    /// Skills lidas por um item de execucao do Codex: o comando precisa LER o SKILL.md (acao tipada
    /// como leitura em `commandActions`, caminho .../skills/<nome>/SKILL.md); grep, listagem e o eco do
    /// comando no historico nao contam como uso. Um mesmo comando
    /// le 3 ou 4 SKILL.md (`cat a/SKILL.md b/SKILL.md`), e o Codex tipa esse
    /// `cat` como `unknown`: contar so a primeira leitura perdia metade do uso.
    static func codexSkillNames(itemJSON: String) -> [String] {
        guard itemJSON.contains("SKILL.md"),
            let data = itemJSON.data(using: .utf8),
            let objeto = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return [] }
        guard let acoes = objeto["commandActions"] as? [[String: Any]] else {
            return (objeto["command"] as? String).flatMap(skillPath).map { [$0] } ?? []
        }
        var nomes: [String] = []
        for acao in acoes {
            switch acao["type"] as? String {
            case "read":
                for chave in ["path", "command"] {
                    guard let texto = acao[chave] as? String else { continue }
                    if let nome = skillName(fromSkillFile: texto) ?? skillPath(texto) {
                        nomes.append(nome)
                        break
                    }
                }
            case "unknown":
                // Leitura por comando que o Codex nao tipou: cat/sed/head/tail/nl
                // de um ou mais SKILL.md. grep/ls continuam fora.
                guard let comando = acao["command"] as? String,
                    let primeiro = comando.split(separator: " ").first,
                    ["cat", "sed", "head", "tail", "nl"].contains(String(primeiro))
                else { continue }
                nomes += skillFiles(inCommand: comando).compactMap { skillName(fromSkillFile: $0) }
            default:
                continue
            }
        }
        var vistos = Set<String>()
        return nomes.filter { vistos.insert($0).inserted }
    }

    /// Le as invocacoes de skill de todas as fontes conhecidas. Cada banco e
    /// lido por snapshot consistente (WAL) e cacheado pelo proprio stamp: so a
    /// fonte alterada e relida, e uma fonte ausente ou com erro nao derruba as
    /// outras.
    public static func load() throws -> [SkillEvent] {
        // Leitura completa em andamento (minutos): devolve o cache que ja esta no
        // disco em vez de prender a carga normal na trava ate ela acabar.
        guard carga.try() else {
            return try loadCache(from: cacheURL, mirror: AppPaths.archiveFile).events.sorted { $0.date < $1.date }
        }
        defer { carga.unlock() }
        return try load(
            cacheURL: cacheURL, sources: sources(),
            fileSources: fileSources(injection: installedInjectionIndex()), mirror: AppPaths.archiveFile)
    }

    private static let indiceTrava = NSLock()
    nonisolated(unsafe) private static var indiceGuardado: (data: Date, marca: [String: Date], indice: SkillInjectionIndex)?
    nonisolated(unsafe) private static var pastasGuardadas: (data: Date, pastas: [URL])?

    /// Levantamento das skills instaladas (~2 s com milhares de SKILL.md). Refeito so quando as pastas de
    /// skills mudam (marca barata de datas de modificacao) ou a cada 6 h (SKILL.md editado no lugar nao
    /// muda a pasta), ou na hora com `fresh`. E montado no primeiro uso: recarga sem sessao nova a ler
    /// nao paga o levantamento.
    static func installedInjectionIndex(fresh: Bool = false, now: Date = Date()) -> SkillInjectionIndex {
        indiceTrava.lock()
        defer { indiceTrava.unlock() }
        let home = FileManager.default.homeDirectoryForCurrentUser
        // Achar as pastas de skills passa por ~/.claude/projects e afins (~0,5 s): a lista vale 6 h;
        // conferir as datas delas custa ~0,1 s.
        let pastas: [URL]
        if !fresh, let guardadas = pastasGuardadas, now >= guardadas.data,
            now.timeIntervalSince(guardadas.data) < 6 * 3_600 {
            pastas = guardadas.pastas
        } else {
            pastas = SkillInjectionIndex.containers(roots: SkillInjectionIndex.defaultRoots(home: home))
            pastasGuardadas = (now, pastas)
        }
        var marca = SkillInjectionIndex.fingerprint(containers: pastas)
        for config in [".pi/agent/settings.json", ".omp/agent/settings.json"] {
            let url = home.appendingPathComponent(config)
            marca[url.path] = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
        }
        if !fresh, let guardado = indiceGuardado, guardado.marca == marca,
            now >= guardado.data, now.timeIntervalSince(guardado.data) < 6 * 3_600 {
            return guardado.indice
        }
        let indice = SkillInjectionIndex.lazy {
            let inicio = Date()
            let montado = SkillInjectionIndex.installed(home: home)
            AppLog.loader.notice(
                """
                levantamento de skills: \(montado.skillCount, privacy: .public) skills em \
                \(Date().timeIntervalSince(inicio), privacy: .public) s
                """)
            return montado
        }
        indiceGuardado = (now, marca, indice)
        return indice
    }

    static func read(_ source: DatabaseSource, databases: [URL]) throws -> [SkillEvent] {
        let modelos = try source.modelLookup?() ?? [:]
        var rows: [[String: String]] = []
        for database in databases {
            let found = try SQLite.withSnapshot(of: database, timeout: .seconds(60)) { snapshot in
                try SQLite.query(snapshot, sql: source.query)
            }
            rows.append(contentsOf: found)
        }
        var events: [SkillEvent] = []
        var vistos = Set<String>()
        for row in rows {
            let names = source.extractNames?(row) ?? [skillName(row: row)]
            for name in names where !name.isEmpty && validSkillName(name) {
                // Identidade da chamada: `dedupe` quando a fonte tem (id da
                // chamada, ou thread+turno no Codex, onde reler a mesma skill no
                // turno nao e outro uso); senao data+payload. O Hermes guarda
                // copias da mesma mensagem (active=0/compacted=1).
                let base = row["dedupe"] ?? ((row["created_at"] ?? "") + "|" + (row["payload"] ?? ""))
                guard vistos.insert(base + "|" + name).inserted else { continue }
                if let event = event(name: name, row: row, source: source, modelos: modelos) {
                    events.append(event)
                }
            }
        }
        return events
    }

    private static func event(
        name: String, row: [String: String], source: DatabaseSource, modelos: [String: String]
    ) -> SkillEvent? {
        // Sem modelo conhecido fica vazio: rotulo inventado ("?") nao vai
        // para o grafico de modelos. Quando a ferramenta guarda o modelo em
        // outro banco (Codex), ele entra pela thread do item.
        let daLinha = row["model_id"] ?? ""
        let model =
            daLinha.isEmpty
            ? (modelos[row["thread_id"] ?? ""] ?? "")
            : Aggregation.normalizedModel(daLinha)
        // Sem data valida o evento NAO vira "agora": data inventada entra no
        // periodo corrente como se fosse de hoje. Os loaders de token
        // descartam e contam; aqui a linha e pulada e o motivo vai ao log.
        // Numero (segundos ou ms) ou texto ISO (Cursor).
        guard let date = DatabaseUsage.date(row["created_at"]) ?? JSONValue.date(row["created_at"]) else {
            AppLog.loader.notice(
                "fonte de skill \(source.id, privacy: .public): linha sem data valida ignorada")
            return nil
        }
        return SkillEvent(skill: name, model: model, date: date, tool: source.tool)
    }

    /// Nome da skill: coluna direta, JSON do Devin (rawInput.skill), comando do
    /// Codex que le skills/<nome>/SKILL.md ou tool_calls do hermes (skill_view).
    static func skillName(row: [String: String]) -> String {
        if let name = row["skill_name"], !name.isEmpty, validSkillName(name) { return name }
        guard let payload = row["payload"] else { return "" }
        if let name = skillPath(payload) { return name }
        let json = (try? JSONSerialization.jsonObject(with: Data(payload.utf8))) ?? nil
        if let object = JSONValue.object(json) {
            if let rawInput = JSONValue.object(object["rawInput"]),
                let name = JSONValue.string(rawInput["skill"]) {
                return name
            }
        }
        if let array = json as? [Any] {
            for entry in array {
                guard let call = JSONValue.object(entry),
                    let function = JSONValue.object(call["function"]),
                    JSONValue.string(function["name"]) == "skill_view",
                    let arguments = JSONValue.string(function["arguments"]),
                    let args = JSONValue.object(
                        (try? JSONSerialization.jsonObject(with: Data(arguments.utf8))) ?? nil)
                else { continue }
                for key in ["name", "skill", "path"] {
                    if let value = JSONValue.string(args[key]), !value.isEmpty {
                        return skillPath(value) ?? value
                    }
                }
            }
        }
        return ""
    }

    /// Nome de skill aceito: identificador de verdade, com pelo menos dois
    /// caracteres alfanumericos. So valem alfanumericos (inclui acentuadas) e
    /// `.`, `_`, `:`, `-`; qualquer outro caractere recusa o nome.
    ///
    /// A lista negra antiga (globs `*`, `?`, `[`) deixava passar placeholder de
    /// documentacao e texto citado: `.../skills/<nome>/SKILL.md` de um texto de
    /// ajuda entrava como uma skill chamada `<nome>`, e transcricao citando um
    /// caminho virava chamada de skill. `skill_view` do Hermes com "*" tambem
    /// aparecia como skill "*".
    static func validSkillName(_ name: String) -> Bool {
        let letras = name.filter { $0.isLetter || $0.isNumber }
        guard letras.count >= 2 else { return false }
        for caractere in name.unicodeScalars {
            if CharacterSet.alphanumerics.contains(caractere) { continue }
            if "._:-".unicodeScalars.contains(caractere) { continue }
            return false
        }
        return true
    }

    /// Nome da skill num caminho .../skills/<nome>/SKILL.md.
    static func skillPath(_ text: String) -> String? {
        guard let range = text.range(of: "/skills/") else { return nil }
        let rest = text[range.upperBound...]
        guard let end = rest.range(of: "/SKILL.md") else { return nil }
        let name = String(rest[..<end.lowerBound])
        guard !name.isEmpty, !name.contains("/"), validSkillName(name) else { return nil }
        return name
    }

    // MARK: - Agregacoes

}
