import Foundation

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

    struct StampEntry: Codable, Equatable {
        var size: Int64
        var mtime: TimeInterval
        /// Gravacao que ainda esta no -wal (sem checkpoint) tem de invalidar o
        /// cache: sem isso o painel de skills congela com a contagem antiga.
        /// Opcional para o cache antigo decodificar.
        var walSize: Int64?
        var walMtime: TimeInterval?
    }

    private struct SkillCache: Codable {
        /// Versao da regra de leitura (atual: 6, nome de skill so identificador):
        /// mudou a validacao, o cache antigo e
        /// descartado (2 = nomes com glob fora, 3 = Codex pela acao de leitura,
        /// 4 = modelo do Codex pela tabela threads, 5 = -wal no carimbo).
        var regra: Int?
        /// Stamps por fonte (id da fonte -> tamanho/mtime do banco). Opcional
        /// para o cache antigo (uma fonte so) decodificar sem quebrar.
        var stamps: [String: StampEntry]?
        var stamp: StampEntry?
        var events: [SkillEvent]
    }

    private static var cacheURL: URL { AppPaths.skillCacheFile }

    private static func loadCache() -> SkillCache {
        do {
            let data = try Data(contentsOf: cacheURL)
            return try JSONDecoder().decode(SkillCache.self, from: data)
        } catch CocoaError.fileReadNoSuchFile {
            return SkillCache(stamp: nil, events: [])
        } catch {
            // Cache ilegivel NAO pode virar "sem cache" em silencio: sem o log,
            // uma contagem antiga parecia atual.
            AppLog.loader.error("cache de skills ilegivel: \(error.localizedDescription, privacy: .public)")
            return SkillCache(stamp: nil, events: [])
        }
    }

    private static func saveCache(_ cache: SkillCache) {
        do {
            let data = try JSONEncoder().encode(cache)
            try data.write(to: cacheURL, options: .atomic)
        } catch {
            AppLog.loader.error("falha ao gravar o cache de skills: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Banco com versao no nome: vale o MAIOR numero, nao a maior string
    /// (`state_10` tem de vencer `state_9`, que a ordem lexicografica invertia).
    private static func maiorNumerado(em pasta: URL, prefixo: String) -> URL? {
        let arquivos = (try? FileManager.default.contentsOfDirectory(at: pasta, includingPropertiesForKeys: nil)) ?? []
        return arquivos
            .filter { $0.lastPathComponent.hasPrefix(prefixo) && $0.pathExtension == "sqlite" }
            .max { lhs, rhs in
                let numero = { (url: URL) -> Int in
                    Int(url.deletingPathExtension().lastPathComponent.dropFirst(prefixo.count)) ?? 0
                }
                return numero(lhs) < numero(rhs)
            }
    }

    /// Uma fonte de skills por banco estruturado. Todas as fontes usam o
    /// proprio indice da ferramenta (nada de varrer rollout gigante nem de
    /// adivinhar leitura de SKILL.md), com o campo do nome da skill e a data
    /// da chamada.
    private struct DatabaseSource {
        var id: String
        var tool: String
        /// Uma ferramenta pode ter mais de um banco (Devin CLI e CLI Next):
        /// todos entram na mesma fonte e no mesmo stamp combinado.
        var databases: [URL]
        var query: String
        /// Exige que a chamada seja uma LEITURA do SKILL.md (Codex): o caminho
        /// tambem aparece em grep e listagem, que nao sao uso de skill.
        var requiresRead = false
        /// Bancos que entram so no carimbo (nao na consulta): o modelo do Codex
        /// vem do state_N.sqlite, e o carimbo precisa acompanhar esse arquivo.
        var stampExtras: [URL] = []
        /// Modelo por thread quando ele mora em OUTRO banco da ferramenta
        /// (Codex: o item do historico nao guarda modelo, a tabela threads
        /// guarda). A coluna thread_id do item e a chave.
        var modelLookup: (() -> [String: String])?
    }

    /// Fontes de invocacao de skill: zcode, Devin (CLI e CLI Next, mesma
    /// colecao), mimocode e opencode. Nova fonte entra aqui; o cache por fonte
    /// guarda o stamp do banco e re-le so o que mudou.
    private static func sources() -> [DatabaseSource] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return [
            DatabaseSource(
                id: "zcode", tool: "zcode",
                databases: [home.appendingPathComponent(".zcode/cli/db/db.sqlite")],
                query: """
                    SELECT
                    p.time_created AS created_at,
                    json_extract(p.data, '$.state.input.skill') AS skill_name,
                    COALESCE(
                    (SELECT json_extract(ma.data, '$.modelId')
                    FROM message ma
                    WHERE ma.session_id = p.session_id
                    AND json_extract(ma.data, '$.modelId') IS NOT NULL
                    AND ma.time_created <= p.time_created
                    ORDER BY ma.time_created DESC LIMIT 1),
                    (SELECT json_extract(mu.data, '$.model.modelID')
                    FROM message mu
                    WHERE mu.session_id = p.session_id
                    AND json_extract(mu.data, '$.model.modelID') IS NOT NULL
                    AND mu.time_created <= p.time_created
                    ORDER BY mu.time_created DESC LIMIT 1),
                    ''
                    ) AS model_id
                    FROM part p
                    WHERE json_extract(p.data, '$.type') = 'tool'
                    AND json_extract(p.data, '$.tool') = 'Skill'
                    AND json_extract(p.data, '$.state.input.skill') IS NOT NULL
                    ORDER BY p.time_created
                    """),
            DatabaseSource(
                id: "devin", tool: "devin",
                databases: [
                    home.appendingPathComponent(".local/share/devin/cli/sessions.db"),
                    home.appendingPathComponent(".local/share/devin/cli-next/sessions.db"),
                ],
                query: """
                    SELECT
                    s.created_at AS created_at,
                    s.model AS model_id,
                    tc.tool_call_json AS payload
                    FROM tool_call_state tc
                    JOIN sessions s ON s.id = tc.session_id
                    WHERE tc.tool_call_json LIKE '%cognition.ai/inferenceToolName":"skill"%'
                    ORDER BY s.created_at
                    """),
            // Codex: o proprio indice do app (thread_history_N.sqlite) guarda
            // cada execucao de comando com commandActions tipadas, entao o uso
            // de skill e a acao de LEITURA do .../skills/<nome>/SKILL.md. A
            // regra foi validada contra os rollouts em 2026-09-29 (718 leituras
            // em 1.545 sessoes; grep/listagem e o eco da chamada ficam de fora).
            // Nao existe modelo na base do Codex: o evento sai sem modelo, e o
            // painel por modelo nao recebe rotulo inventado.
            DatabaseSource(
                id: "codex", tool: "codex",
                databases: codexThreadHistory(),
                query: """
                    SELECT
                    created_at_ms AS created_at,
                    item_json AS payload,
                    thread_id AS thread_id
                    FROM thread_items
                    WHERE item_type = 'commandExecution'
                    AND item_json LIKE '%"type":"read"%'
                    AND item_json LIKE '%SKILL.md%'
                    ORDER BY created_at_ms
                    """,
                requiresRead: true,
                stampExtras: codexStateDatabase().map { [$0] } ?? [],
                modelLookup: { codexThreadModels() }),
            DatabaseSource(
                id: "hermes", tool: "hermes",
                databases: [home.appendingPathComponent(".hermes/state.db")],
                query: """
                    SELECT
                    m.timestamp AS created_at,
                    COALESCE((SELECT su.model FROM session_model_usage su
                    WHERE su.session_id = m.session_id
                    ORDER BY su.api_call_count DESC LIMIT 1), '') AS model_id,
                    m.tool_calls AS payload
                    FROM messages m
                    WHERE m.tool_calls LIKE '%skill_view%'
                    ORDER BY m.timestamp
                    """),
            DatabaseSource(
                id: "mimocode", tool: "mimocode",
                databases: [home.appendingPathComponent(".local/share/mimocode/mimocode.db")],
                query: """
                    SELECT
                    p.time_created AS created_at,
                    json_extract(p.data, '$.state.input.name') AS skill_name,
                    COALESCE(
                    (SELECT json_extract(mu.data, '$.model.modelID')
                    FROM message mu
                    WHERE mu.session_id = p.session_id
                    AND json_extract(mu.data, '$.model.modelID') IS NOT NULL
                    AND mu.time_created <= p.time_created
                    ORDER BY mu.time_created DESC LIMIT 1),
                    (SELECT json_extract(mf.data, '$.model.modelID')
                    FROM message mf
                    WHERE mf.session_id = p.session_id
                    AND json_extract(mf.data, '$.model.modelID') IS NOT NULL
                    ORDER BY mf.time_created LIMIT 1),
                    ''
                    ) AS model_id
                    FROM part p
                    WHERE json_extract(p.data, '$.type') = 'tool'
                    AND json_extract(p.data, '$.tool') = 'skill'
                    AND json_extract(p.data, '$.state.input.name') IS NOT NULL
                    ORDER BY p.time_created
                    """),
            DatabaseSource(
                id: "opencode", tool: "opencode",
                databases: [home.appendingPathComponent(".local/share/opencode/opencode.db")],
                query: """
                    SELECT
                    p.time_created AS created_at,
                    json_extract(p.data, '$.state.input.name') AS skill_name,
                    COALESCE(
                    (SELECT json_extract(mu.data, '$.model.modelID')
                    FROM message mu
                    WHERE mu.session_id = p.session_id
                    AND json_extract(mu.data, '$.model.modelID') IS NOT NULL
                    AND mu.time_created <= p.time_created
                    ORDER BY mu.time_created DESC LIMIT 1),
                    (SELECT json_extract(mf.data, '$.model.modelID')
                    FROM message mf
                    WHERE mf.session_id = p.session_id
                    AND json_extract(mf.data, '$.model.modelID') IS NOT NULL
                    ORDER BY mf.time_created LIMIT 1),
                    ''
                    ) AS model_id
                    FROM part p
                    WHERE json_extract(p.data, '$.type') = 'tool'
                    AND json_extract(p.data, '$.tool') = 'skill'
                    AND json_extract(p.data, '$.state.input.name') IS NOT NULL
                    ORDER BY p.time_created
                    """),
        ]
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
    static func codexThreadModels() -> [String: String] {
        guard let banco = codexStateDatabase() else { return [:] }
        return threadModels(in: banco)
    }

    /// Mapa thread -> modelo de um banco do Codex. Linha sem modelo (ou com
    /// modelo vazio) fica de fora: o evento sai sem rotulo em vez de inventado.
    static func threadModels(in banco: URL) -> [String: String] {
        let linhas = (try? SQLite.query(
            banco, sql: "SELECT id, model FROM threads WHERE model IS NOT NULL AND model <> ''"))
            ?? []
        var modelos: [String: String] = [:]
        for linha in linhas {
            guard let id = linha["id"], !id.isEmpty,
                  let modelo = linha["model"], !modelo.isEmpty else { continue }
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
        var cache = loadCache()
        // 6: nome de skill so vale identificador (alfanumericos e . _ : -):
        // placeholder `<nome>` de texto de ajuda e caminho citado em transcricao
        // entravam como skill chamada. O cache antigo e descartado para a
        // contagem ruim sair da tela sem depender de nova gravacao da fonte.
        if cache.regra != 6 {
            cache = SkillCache(regra: 6, stamps: [:], stamp: nil, events: [])
        }
        if cache.stamps == nil { cache.stamps = [:] }
        var changed = false
        let sources = sources()
        for source in sources {
            let present = source.databases.filter { FileManager.default.fileExists(atPath: $0.path) }
            guard !present.isEmpty else {
                // Fonte removida do disco: descarta o que veio dela.
                if cache.stamps?[source.id] != nil {
                    cache.stamps?[source.id] = nil
                    cache.events.removeAll { $0.tool == source.tool }
                    changed = true
                }
                continue
            }
            let stamp = Self.stamp(for: present + source.stampExtras)
            if cache.stamps?[source.id] == stamp { continue }
            do {
                let events = try read(source, databases: present)
                cache.events.removeAll { $0.tool == source.tool }
                cache.events.append(contentsOf: events)
                cache.stamps?[source.id] = stamp
                changed = true
            } catch {
                AppLog.loader.error(
                    "skills: fonte \(source.id, privacy: .public) falhou: \(error.localizedDescription, privacy: .public)")
            }
        }
        for source in jsonlSources() {
            let presente = source.roots.contains { FileManager.default.fileExists(atPath: $0.path) }
            guard presente else { continue }
            let stamp = Self.stamp(for: source.roots)
            if cache.stamps?[source.id] == stamp { continue }
            if let events = try? readJSONL(source) {
                cache.events.removeAll { $0.tool == source.tool }
                cache.events.append(contentsOf: events)
                cache.stamps?[source.id] = stamp
                changed = true
            } else {
                AppLog.loader.notice("skills: fonte \(source.id, privacy: .public) falhou na leitura")
            }
        }
        // Fontes que sumiram do disco nao deixam evento orfao no cache.
        let ids = Set(sources.map(\.id))
        for id in (cache.stamps ?? [:]).keys where !ids.contains(id) {
            cache.stamps?[id] = nil
            changed = true
        }
        if changed { saveCache(cache) }
        return cache.events.sorted { $0.date < $1.date }
    }

    /// Stamp combinado das bases da fonte: soma dos tamanhos e maior mtime.
    static func stamp(for databases: [URL]) -> StampEntry {
        var size: Int64 = 0
        var mtime: TimeInterval = 0
        var walSize: Int64 = 0
        var walMtime: TimeInterval = 0
        for database in databases {
            if (try? database.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true {
                // Fonte por pasta: o stamp tem de olhar o conteudo, nao so o
                // mtime do diretorio (que nao muda quando um arquivo muda).
                let files = (try? FileWalker.filesChecked(in: database, extensions: ["jsonl"])) ?? []
                for file in files {
                    let values = try? file.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
                    size += Int64(values?.fileSize ?? 0)
                    mtime = max(mtime, values?.contentModificationDate?.timeIntervalSince1970 ?? 0)
                }
                continue
            }
            let values = try? database.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
            size += Int64(values?.fileSize ?? 0)
            mtime = max(mtime, values?.contentModificationDate?.timeIntervalSince1970 ?? 0)
            // Mesma regra do cache de tokens: o banco fica em WAL e a gravacao do
            // dia costuma ficar no arquivo ao lado.
            let wal = URL(fileURLWithPath: database.path + "-wal")
            let walValues = try? wal.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
            walSize += Int64(walValues?.fileSize ?? 0)
            walMtime = max(walMtime, walValues?.contentModificationDate?.timeIntervalSince1970 ?? 0)
        }
        return StampEntry(size: size, mtime: mtime, walSize: walSize, walMtime: walMtime)
    }

    /// Fonte por arquivos JSONL onde a invocacao e a LEITURA do SKILL.md
    /// (Cursor e omp nao tem tabela de skill). Dedupe pelo carimbo da chamada
    /// (skill + horario), porque o mesmo pedido aparece ecoado no historico.
    private struct JSONLSource {
        var id: String
        var tool: String
        var roots: [URL]
    }

    /// Fontes JSONL desligadas: na medicao de 2026-09-28 o Cursor casou 0
    /// chamadas (os transcripts apontam para ~/.cursor/skills-cursor, fora do
    /// padrao /skills/<nome>/SKILL.md) e o omp casou 453 contra ~104 validadas
    /// por dedupe, ou seja contava leitura repetida no historico. Regra so volta
    /// registrada depois de validada contra amostra conhecida.
    /// DESLIGADO de proposito: nenhum fonte JSONL passa pela validacao hoje.
    /// E o slot reservado para Cursor/omp, que exigem regra de leitura validada
    /// (o omp casou 453 contra ~104 reais por dedupe). Enquanto devolve vazio,
    /// `readJSONL` e o loop dele NAO executam — nao e caminho de producao.
    private static func jsonlSources() -> [JSONLSource] { [] }

    private static func readJSONL(_ source: JSONLSource) throws -> [SkillEvent] {
        var events: [SkillEvent] = []
        var vistos = Set<String>()
        for root in source.roots {
            let files = try FileWalker.filesChecked(in: root, extensions: ["jsonl"])
            for file in files {
                try FileWalker.forEachJSONL(in: file) { line in
                    guard line.contains("SKILL.md"), line.contains("skills/") else { return }
                    guard let name = skillPath(line), !name.isEmpty,
                          validSkillName(name) else { return }
                    guard let stamp = jsonlStamp(line) else { return }
                    let chave = "\(source.id)|\(name)|\(stamp)"
                    guard vistos.insert(chave).inserted else { return }
                    let date = jsonlDate(line) ?? Date()
                    let model = jsonlModel(line)
                    events.append(
                        SkillEvent(skill: name, model: model, date: date, tool: source.tool))
                }
            }
        }
        return events
    }

    /// Carimbo da chamada: id do tool call quando existe, senao o horario.
    private static func jsonlStamp(_ line: String) -> String? {
        guard let object = JSONValue.object(
            (try? JSONSerialization.jsonObject(with: Data(line.utf8))) ?? nil) else { return nil }
        for chave in ["toolCallId", "id", "callID"] {
            if let valor = JSONValue.string(object[chave]), !valor.isEmpty { return valor }
        }
        if let data = object["timestamp"] { return String(describing: data) }
        if let data = object["time"] { return String(describing: data) }
        return nil
    }

    private static func jsonlDate(_ line: String) -> Date? {
        guard let object = JSONValue.object(
            (try? JSONSerialization.jsonObject(with: Data(line.utf8))) ?? nil) else { return nil }
        for chave in ["timestamp", "time", "created_at", "date"] {
            if let date = JSONValue.date(object[chave]) { return date }
        }
        return nil
    }

    private static func jsonlModel(_ line: String) -> String {
        guard let object = JSONValue.object(
            (try? JSONSerialization.jsonObject(with: Data(line.utf8))) ?? nil) else { return "" }
        if let model = JSONValue.string(object["model"]) { return Aggregation.normalizedModel(model) }
        if let model = JSONValue.object(object["model"]),
           let nome = JSONValue.string(model["modelID"]) {
            return Aggregation.normalizedModel(nome)
        }
        return ""
    }

    private static func read(_ source: DatabaseSource, databases: [URL]) throws -> [SkillEvent] {
        let modelos = source.modelLookup?() ?? [:]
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
            let model = daLinha.isEmpty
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
    private static func skillName(row: [String: String]) -> String {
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

    public static func statsBySkill(_ events: [SkillEvent]) -> [SkillStat] {
        var counts: [String: Int] = [:]
        for event in events { counts[event.skill, default: 0] += 1 }
        return counts.map { SkillStat(name: $0.key, calls: $0.value) }
            .sorted { $0.calls > $1.calls || ($0.calls == $1.calls && $0.name < $1.name) }
    }

    public static func statsByTool(_ events: [SkillEvent]) -> [SkillStat] {
        var counts: [String: Int] = [:]
        for event in events { counts[event.tool, default: 0] += 1 }
        return counts.map { SkillStat(name: $0.key, calls: $0.value) }
            .sorted { $0.calls > $1.calls || ($0.calls == $1.calls && $0.name < $1.name) }
    }

    public static func statsByModel(_ events: [SkillEvent]) -> [SkillStat] {
        var counts: [String: Int] = [:]
        // Sem modelo conhecido nao entra: rotulo vazio virava barra sem nome no
        // painel, ao contrario de toda agregacao de modelo do app.
        for event in events where !event.model.isEmpty { counts[event.model, default: 0] += 1 }
        var normalizados: [String: Int] = [:]
        for (modelo, chamadas) in counts {
            let nome = Aggregation.normalizedModel(modelo)
            guard !nome.isEmpty else { continue }
            normalizados[nome, default: 0] += chamadas
        }
        return normalizados.map { SkillStat(name: $0.key, calls: $0.value) }
            .sorted { $0.calls > $1.calls || ($0.calls == $1.calls && $0.name < $1.name) }
    }

    public static func cachedEvents() -> [SkillEvent]? {
        let cache = loadCache()
        return cache.events.isEmpty ? nil : cache.events
    }
}
