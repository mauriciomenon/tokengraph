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

    /// Banco de historico do Codex: o nome carrega versao
    /// (thread_history_1.sqlite), entao a fonte pega a maior que existir.
    static func codexThreadHistory() -> [URL] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let pasta = home.appendingPathComponent(".codex")
        guard let escolhido = maiorNumerado(em: pasta, prefixo: "thread_history_") else { return [] }
        return [escolhido]
    }

    /// Banco de estado do Codex (nome com versao, como o do historico): e onde
    /// vive a coluna `model` por thread.
    static func codexStateDatabase() -> URL? {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let pasta = home.appendingPathComponent(".codex")
        return maiorNumerado(em: pasta, prefixo: "state_")
    }

    /// Modelo por thread do Codex. O item do historico nao guarda modelo; a
    /// tabela `threads` do banco de estado guarda (model selecionado da sessao),
    /// e o `thread_id` e a mesma chave nos dois bancos.
    static func codexThreadModels() throws -> [String: String] {
        guard let banco = codexStateDatabase() else { return [:] }
        return try threadModels(in: banco)
    }

    /// Mapa thread -> modelo de um banco do Codex. Linha sem modelo (ou com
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

    /// Item de execucao do Codex: nome da skill quando o comando LE o SKILL.md.
    /// A acao precisa estar tipada como leitura em `commandActions` e o caminho
    /// precisa ser .../skills/<nome>/SKILL.md; grep, listagem e o eco do comando
    /// no historico nao contam como uso.
    static func codexSkillName(itemJSON: String) -> String? {
        guard itemJSON.contains("SKILL.md") else { return nil }
        // O caminho tem de sair da ACAO tipada como leitura. A varredura do texto
        // inteiro (json_extract no payload) tambem achava o caminho citado dentro
        // do conteudo lido ou do proprio comando, o que virava uso de skill que
        // nunca foi invocada.
        if let data = itemJSON.data(using: .utf8),
            let objeto = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            if let acoes = objeto["commandActions"] as? [[String: Any]] {
                for acao in acoes where (acao["type"] as? String) == "read" {
                    for chave in ["path", "command"] {
                        if let texto = acao[chave] as? String, let nome = skillPath(texto) { return nome }
                    }
                }
                // Ha acoes tipadas e nenhuma le um SKILL.md: o texto veio do
                // conteudo (eco), nao de uma invocacao.
                return nil
            }
            if let comando = objeto["command"] as? String { return skillPath(comando) }
            return nil
        }
        return itemJSON.contains("\"type\":\"read\"") ? skillPath(itemJSON) : nil
    }

    /// Le as invocacoes de skill de todas as fontes conhecidas. Cada banco e
    /// lido por snapshot consistente (WAL) e cacheado pelo proprio stamp: so a
    /// fonte alterada e relida, e uma fonte ausente ou com erro nao derruba as
    /// outras.
    public static func load() throws -> [SkillEvent] {
        try load(cacheURL: cacheURL, sources: sources(), mirror: AppPaths.archiveFile)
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
            // O Hermes guarda copias da mesma mensagem (active=0/compacted=1):
            // sem dedupe a MESMA chamada entrava duas vezes na contagem.
            let chave = (row["created_at"] ?? "") + "|" + (row["payload"] ?? "")
            guard vistos.insert(chave).inserted else { continue }
            // Fonte cujo uso SO vale por acao tipada como leitura: o nome tem de
            // sair DELA. Antes `codexSkillName` era so o portao e o nome era
            // recalculado varrendo o `item_json` inteiro, entao um `ls` listando
            // varias skills contava a PRIMEIRA do texto e a leitura real se
            // perdia quando o primeiro caminho citado era invalido.
            let name: String
            if source.requiresRead {
                guard let daAcao = codexSkillName(itemJSON: row["payload"] ?? "") else { continue }
                name = daAcao
            } else {
                name = skillName(row: row)
            }
            guard !name.isEmpty, validSkillName(name) else { continue }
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
            guard let date = DatabaseUsage.date(row["created_at"]) else {
                AppLog.loader.notice(
                    "fonte de skill \(source.id, privacy: .public): linha sem data valida ignorada")
                continue
            }
            events.append(SkillEvent(skill: name, model: model, date: date, tool: source.tool))
        }
        return events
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
