import Foundation

/// Evento de invocacao de skill: qual skill, por qual modelo, quando.
/// A ferramenta e derivada do prefixo do nome (superpowers:xxx = superpowers).
public struct SkillEvent: Sendable, Equatable, Codable {
    public var skill: String
    public var model: String
    public var date: Date

    /// Ferramenta derivada do prefixo (superpowers:brainstorming -> superpowers;
    /// sem prefixo -> zcode, que e onde os skills vivem).
    public var tool: String {
        if let colon = skill.firstIndex(of: ":"), skill.distance(from: skill.startIndex, to: colon) <= 30 {
            return String(skill[..<colon])
        }
        return "zcode"
    }

    public init(skill: String, model: String, date: Date) {
        self.skill = skill
        self.model = model
        self.date = date
    }
}

/// Contagem de invocacoes de skills do zcode nos rollouts (model-io-*.jsonl).
/// Cada linha e um par request/response: o model.modelId traz o modelo e o
/// response.content contem blocos tool_use com name "Skill".
/// Cache persistente em ~/.tokengraph/skill-usage-cache.plist: a primeira
/// varredura e integral, as subsequentes so leem arquivos novos/alterados.
private struct SkillCache: Codable {
    var stamps: [String: (size: Int64, mtime: TimeInterval)]
    var events: [SkillEvent]

    enum CodingKeys: String, CodingKey {
        case stamps, events
    }

    init() {
        stamps = [:]
        events = []
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        struct StampEntry: Codable {
        var size: Int64
        var mtime: TimeInterval
        }
        let raw = try container.decodeIfPresent([String: StampEntry].self, forKey: .stamps) ?? [:]
        stamps = raw.mapValues { (size: $0.size, mtime: $0.mtime) }
        events = try container.decodeIfPresent([SkillEvent].self, forKey: .events) ?? []
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        struct StampEntry: Codable {
        var size: Int64
        var mtime: TimeInterval
        }
        try container.encode(stamps.mapValues { StampEntry(size: $0.size, mtime: $0.mtime) }, forKey: .stamps)
        try container.encode(events, forKey: .events)
    }
    }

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

    // MARK: - Cache persistente

    private static var cacheURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".tokengraph/skill-usage-cache.plist")
    }

    private static func loadCache() -> SkillCache {
        guard let data = try? Data(contentsOf: cacheURL),
              let cache = try? PropertyListDecoder().decode(SkillCache.self, from: data) else {
            return SkillCache()
        }
        return cache
    }

    private static func saveCache(_ cache: SkillCache) {
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        if let data = try? encoder.encode(cache) {
            try? data.write(to: cacheURL, options: .atomic)
        }
    }

    // MARK: - Leitura incremental

    /// Le os rollouts e devolve todos os eventos de skill. Na primeira
    /// chamada varre tudo (pode demorar com GB); nas subsequentes so le
    /// arquivos novos ou alterados desde a ultima varredura (soft start).
    public static func load(
        root: URL = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".zcode/cli/rollout")
    ) throws -> [SkillEvent] {
        guard FileManager.default.fileExists(atPath: root.path) else { return [] }
        var cache = loadCache()
        let allFiles = try FileManager.default.contentsOfDirectory(
            at: root, includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey])
        let files = allFiles.filter {
            $0.lastPathComponent.hasPrefix("model-io-") && $0.pathExtension == "jsonl"
        }

        var changed = false
        var validStamps: Set<String> = []
        for file in files {
            let key = file.lastPathComponent
            validStamps.insert(key)
            let values = try? file.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
            let size = Int64(values?.fileSize ?? 0)
            let mtime = values?.contentModificationDate?.timeIntervalSince1970 ?? 0

            if let cached = cache.stamps[key], cached.size == size, cached.mtime == mtime {
                continue // arquivo inalterado: eventos ja estao no cache
            }
            // Arquivo novo ou alterado: descartar eventos antigos dele e re-ler.
            // (um arquivo regravado pode ter eventos removidos ou editados)
            let fileStamp = "\(key)|\(size)|\(String(format: "%.0f", mtime))"
            cache.events.removeAll { event in
                event.skill.hasPrefix(key.replacingOccurrences(of: "model-io-", with: ""))
            }
            let newEvents = try parseFile(file)
            cache.events.append(contentsOf: newEvents)
            cache.stamps[key] = (size, mtime)
            changed = true
            _ = fileStamp
        }

        // Remover stamps de arquivos que sairam do diretorio.
        let stale = Set(cache.stamps.keys).subtracting(validStamps)
        if !stale.isEmpty {
            for key in stale { cache.stamps.removeValue(forKey: key) }
            changed = true
        }

        if changed { saveCache(cache) }
        return cache.events
    }

    /// Le um arquivo de rollout e extrai eventos de skill com modelo.
    private static func parseFile(_ file: URL) throws -> [SkillEvent] {
        guard let handle = try? FileHandle(forReadingFrom: file) else { return [] }
        defer { try? handle.close() }
        // Ler o arquivo em chunks de 10 MB para nao estourar memoria.
        let chunkSize = 10 * 1024 * 1024
        var events: [SkillEvent] = []
        var seen = Set<String>()
        while let data = try? handle.read(upToCount: chunkSize), !data.isEmpty {
            var lines = data.split(separator: 0x0A, omittingEmptySubsequences: true)
            lines.removeAll { $0.count > 16 * 1024 * 1024 }
            for line in lines {
                guard let object = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any] else { continue }
                extractSkillEvents(from: object, seen: &seen, into: &events)
            }
        }
        return events
    }

    /// Extrai eventos de skill de um par request/response do rollout.
    private static func extractSkillEvents(
        from object: [String: Any], seen: inout Set<String>, into events: inout [SkillEvent]
    ) {
        guard let modelDict = object["model"] as? [String: Any],
              let modelName = modelDict["modelId"] as? String else { return }
        let timestamp = (object["completedAt"] as? Double) ?? 0
        let date = timestamp > 0 ? Date(timeIntervalSince1970: timestamp / 1000) : Date()
        guard let response = object["response"] as? [String: Any] else { return }
        walkContent(response, model: modelName, date: date, seen: &seen, into: &events)
    }

    private static func walkContent(
        _ content: Any, model: String, date: Date,
        seen: inout Set<String>, into events: inout [SkillEvent]
    ) {
        switch content {
        case let dict as [String: Any]:
            if dict["type"] as? String == "tool_use",
               dict["name"] as? String == "Skill",
               let input = dict["input"] as? [String: Any] {
                let callID = dict["id"] as? String ?? UUID().uuidString
                if seen.insert(callID).inserted {
                    let name = (input["skill"] ?? input["command"] ?? input["name"]) as? String ?? ""
                    let trimmed = name.trimmingCharacters(in: .whitespaces)
                    if !trimmed.isEmpty {
                        events.append(SkillEvent(skill: trimmed, model: modelName(normalized: model), date: date))
                    }
                }
            }
            for value in dict.values {
                walkContent(value, model: model, date: date, seen: &seen, into: &events)
            }
        case let array as [Any]:
            for item in array {
                walkContent(item, model: model, date: date, seen: &seen, into: &events)
            }
        default:
            break
        }
    }

    private static func modelName(normalized raw: String) -> String {
        Aggregation.normalizedModel(raw)
    }

    // MARK: - Agregacoes para os graficos

    /// Contagem por skill (grafico puro).
    public static func statsBySkill(_ events: [SkillEvent]) -> [SkillStat] {
        var counts: [String: Int] = [:]
        for event in events { counts[event.skill, default: 0] += 1 }
        return counts.map { SkillStat(name: $0.key, calls: $0.value) }
            .sorted { $0.calls > $1.calls || ($0.calls == $1.calls && $0.name < $1.name) }
    }

    /// Contagem por ferramenta (prefixo do nome da skill).
    public static func statsByTool(_ events: [SkillEvent]) -> [SkillStat] {
        var counts: [String: Int] = [:]
        for event in events { counts[event.tool, default: 0] += 1 }
        return counts.map { SkillStat(name: $0.key, calls: $0.value) }
            .sorted { $0.calls > $1.calls || ($0.calls == $1.calls && $0.name < $1.name) }
    }

    /// Contagem por modelo que invocou a skill.
    public static func statsByModel(_ events: [SkillEvent]) -> [SkillStat] {
        var counts: [String: Int] = [:]
        for event in events { counts[event.model, default: 0] += 1 }
        return counts.map { SkillStat(name: $0.key, calls: $0.value) }
            .sorted { $0.calls > $1.calls || ($0.calls == $1.calls && $0.name < $1.name) }
    }

    /// Ultimo snapshot carregado (para export sem re-parsear).
    public static func cachedEvents() -> [SkillEvent]? {
        let cache = loadCache()
        return cache.events.isEmpty ? nil : cache.events
    }
}
