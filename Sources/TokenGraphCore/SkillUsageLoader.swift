import Foundation

/// Evento de invocacao de skill: qual skill, por qual modelo, quando.
/// A ferramenta e derivada do prefixo do nome (superpowers:xxx = superpowers).
public struct SkillEvent: Sendable, Equatable, Codable {
    public var skill: String
    public var model: String
    public var date: Date

    public var tool: String {
        if let colon = skill.firstIndex(of: ":"),
           skill.distance(from: skill.startIndex, to: colon) <= 30 {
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

    private struct StampEntry: Codable {
        var size: Int64
        var mtime: TimeInterval
    }

    private struct SkillCache: Codable {
        var stamp: StampEntry?
        var events: [SkillEvent]
    }

    private static var cacheURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".tokengraph/skill-usage-cache.json")
    }

    private static func loadCache() -> SkillCache {
        guard let data = try? Data(contentsOf: cacheURL),
              let cache = try? JSONDecoder().decode(SkillCache.self, from: data) else {
            return SkillCache(stamp: nil, events: [])
        }
        return cache
    }

    private static func saveCache(_ cache: SkillCache) {
        if let data = try? JSONEncoder().encode(cache) {
            try? data.write(to: cacheURL, options: .atomic)
        }
    }

    /// Le as invocacoes de skill do db.sqlite do zcode. Snapshot consistente
    /// (WAL) para nao conflitar com o zcode em execucao; cache por stamp.
    public static func load(
        database: URL = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".zcode/cli/db/db.sqlite")
    ) throws -> [SkillEvent] {
        guard FileManager.default.fileExists(atPath: database.path) else { return [] }
        let values = try? database.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
        let stamp = StampEntry(
            size: Int64(values?.fileSize ?? 0),
            mtime: values?.contentModificationDate?.timeIntervalSince1970 ?? 0
        )
        var cache = loadCache()
        if let cached = cache.stamp, cached.size == stamp.size, cached.mtime == stamp.mtime {
            return cache.events
        }
        let events = try SQLite.withSnapshot(of: database, timeout: .seconds(30)) { snapshot in
            try querySkills(from: snapshot)
        }
        cache = SkillCache(stamp: stamp, events: events)
        saveCache(cache)
        return events
    }

    /// Query: part type=tool tool=Skill, modelo da ultima mensagem user da sessao.
    private static func querySkills(from database: URL) throws -> [SkillEvent] {
        let rows = try SQLite.query(database, sql: """
            SELECT
            p.time_created AS created_at,
            json_extract(p.data, '$.state.input.skill') AS skill_name,
            COALESCE(
            (SELECT json_extract(mu.data, '$.model.modelID')
            FROM message mu
            WHERE mu.session_id = p.session_id
            AND json_extract(mu.data, '$.role') = 'user'
            AND json_extract(mu.data, '$.model.modelID') IS NOT NULL
            AND mu.time_created <= p.time_created
            ORDER BY mu.time_created DESC LIMIT 1),
            '?'
            ) AS model_id
            FROM part p
            WHERE json_extract(p.data, '$.type') = 'tool'
            AND json_extract(p.data, '$.tool') = 'Skill'
            AND json_extract(p.data, '$.state.input.skill') IS NOT NULL
            ORDER BY p.time_created
            """)
        var events: [SkillEvent] = []
        for row in rows {
            guard let name = row["skill_name"], !name.isEmpty else { continue }
            let model = Aggregation.normalizedModel(row["model_id"] ?? "?")
            let date = DatabaseUsage.date(row["created_at"]) ?? Date()
            events.append(SkillEvent(skill: name, model: model, date: date))
        }
        return events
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
        for event in events { counts[event.model, default: 0] += 1 }
        return counts.map { SkillStat(name: $0.key, calls: $0.value) }
            .sorted { $0.calls > $1.calls || ($0.calls == $1.calls && $0.name < $1.name) }
    }

    public static func cachedEvents() -> [SkillEvent]? {
        let cache = loadCache()
        return cache.events.isEmpty ? nil : cache.events
    }
}
