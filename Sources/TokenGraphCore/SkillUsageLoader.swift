import Foundation

/// Contagem de invocacoes de skills do zcode: os rollouts (model-io-*.jsonl)
/// guardam os pares request/response do modelo; nas responses ha blocos
/// tool_use com name "Skill" cujo input traz o nome da skill. Este loader
/// percorre os rollouts e conta as chamadas por skill.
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

    private static let cacheLock = NSLock()
    nonisolated(unsafe) private static var cache: (key: String, stats: [SkillStat])?

    /// Snapshot da ultima leitura, valido enquanto os rollouts nao mudam.
    /// Permite ao export (que nao roda .task) desenhar sem parsear de novo.
    public static func cachedStats(
        root: URL = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".zcode/cli/rollout")
    ) -> [SkillStat]? {
        guard let key = stampKey(root: root) else { return [] }
        cacheLock.lock()
        defer { cacheLock.unlock() }
        return cache?.key == key ? cache?.stats : nil
    }

    private static func stampKey(root: URL) -> String? {
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: root, includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey]
        ) else { return nil }
        return files
            .filter { $0.lastPathComponent.hasPrefix("model-io-") && $0.pathExtension == "jsonl" }
            .map { file in
                let values = try? file.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
                let size = values?.fileSize ?? 0
                let mtime = values?.contentModificationDate?.timeIntervalSince1970 ?? 0
                return "\(file.lastPathComponent):\(size):\(mtime)"
            }
            .sorted()
            .joined(separator: "|")
    }

    /// Limite de bytes lidos por arquivo de rollout: alguns chegam a GB e
    /// a leitura completa travaria a UI; skills aparecem no inicio das
    /// trocas, 5 MB por arquivo captura o essencial com marge.
    private static let maxBytesPerFile: Int = 5 * 1024 * 1024

    public static func load(
        root: URL = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".zcode/cli/rollout")
    ) throws -> [SkillStat] {
        guard FileManager.default.fileExists(atPath: root.path) else { return [] }
        guard let key = stampKey(root: root) else { return [] }
        cacheLock.lock()
        if let cache, cache.key == key {
            cacheLock.unlock()
            return cache.stats
        }
        cacheLock.unlock()
        let files = try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix("model-io-") && $0.pathExtension == "jsonl" }
            .sorted { left, right in left.lastPathComponent < right.lastPathComponent }
        var counts: [String: Int] = [:]
        for file in files {
            // O mesmo tool_use reaparece embutido no historico de cada request
            // seguinte: sem dedup por id cada chamada conta centenas de vezes.
            var seen: Set<String> = []
            // Ler so o comeco (rollouts chegam a GB; FileHandle com limite).
            guard let handle = try? FileHandle(forReadingFrom: file) else { continue }
            defer { try? handle.close() }
            let data = (try? handle.read(upToCount: maxBytesPerFile)) ?? Data()
            var lines = data.split(separator: 0x0A, omittingEmptySubsequences: true)
            lines.removeAll { $0.count > 16 * 1024 * 1024 }
            for line in lines {
                guard let object = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any] else { continue }
                countSkillCalls(in: object, seen: &seen, into: &counts)
            }
        }
        let stats = counts
            .map { SkillStat(name: $0.key, calls: $0.value) }
            .sorted {
                if $0.calls != $1.calls { return $0.calls > $1.calls }
                return $0.name < $1.name
            }
        cacheLock.lock()
        cache = (key, stats)
        cacheLock.unlock()
        return stats
    }

    /// Percorre a estrutura do registro procurando tool_use de Skill e
    /// extraindo o nome (input.skill, input.command ou input.name).
    private static func countSkillCalls(in object: Any, seen: inout Set<String>, into counts: inout [String: Int]) {
        switch object {
        case let dict as [String: Any]:
            if dict["type"] as? String == "tool_use",
               dict["name"] as? String == "Skill",
               let input = dict["input"] as? [String: Any] {
                let callID = dict["id"] as? String
                if callID == nil || seen.insert(callID!).inserted {
                    let name = (input["skill"] ?? input["command"] ?? input["name"]) as? String ?? ""
                    let trimmed = name.trimmingCharacters(in: .whitespaces)
                    if !trimmed.isEmpty {
                        counts[trimmed, default: 0] += 1
                    }
                }
            }
            for value in dict.values {
                countSkillCalls(in: value, seen: &seen, into: &counts)
            }
        case let array as [Any]:
            for item in array {
                countSkillCalls(in: item, seen: &seen, into: &counts)
            }
        default:
            break
        }
    }
}
