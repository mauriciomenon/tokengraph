import CryptoKit
import Foundation

/// Identidade do consumo preservada quando a origem ganha metadata.
enum UsageIdentity {
    private static let hexDigits = Array("0123456789abcdef".utf8)

    static func reassignAnonymous<Cursor>(
        _ root: Int, assignments: inout [Int: String], owners: inout [String: Int],
        nextCandidate: (Int, Cursor?) throws -> (key: String, cursor: Cursor)?
    ) throws -> [(index: Int, key: String)]? {
        var queue = [root]
        var visited = Set<String>()
        var predecessors: [Int: (index: Int, key: String)] = [:]
        var offset = 0
        while offset < queue.count {
            try Task.checkCancellation()
            var index = queue[offset]
            offset += 1
            var cursor: Cursor?
            while let candidate = try nextCandidate(index, cursor) {
                try Task.checkCancellation()
                cursor = candidate.cursor
                guard visited.insert(candidate.key).inserted else { continue }
                if let owner = owners[candidate.key] {
                    guard owner != root, predecessors[owner] == nil else { continue }
                    predecessors[owner] = (index, candidate.key)
                    queue.append(owner)
                } else {
                    assignments[index] = candidate.key
                    owners[candidate.key] = index
                    var path = [(index: index, key: candidate.key)]
                    while let predecessor = predecessors[index] {
                        index = predecessor.index
                        assignments[index] = predecessor.key
                        owners[predecessor.key] = index
                        path.append((index, predecessor.key))
                    }
                    return path
                }
            }
        }
        return nil
    }

    static func validateCopies(_ previous: TokenEvent, _ current: TokenEvent) throws {
        let preciseDates = previous.metadata?.timePrecision == "event" && current.metadata?.timePrecision == "event"
        let scopes = [
            (previous.metadata?.sessionID, current.metadata?.sessionID),
            (previous.metadata?.threadID, current.metadata?.threadID),
            (previous.metadata?.turnID, current.metadata?.turnID)
        ]
        let sameScope = [.codex, .claude].contains(current.tool) || scopes.allSatisfy {
            $0.0 == nil || $0.1 == nil || $0.0 == $0.1
        }
        let details = [
            (previous.metadata?.reasoningTokens, current.metadata?.reasoningTokens),
            (previous.metadata?.cacheReadTokens, current.metadata?.cacheReadTokens),
            (previous.metadata?.cacheWriteTokens, current.metadata?.cacheWriteTokens)
        ]
        let sameDetails = details.allSatisfy { $0.0 == nil || $0.1 == nil || $0.0 == $0.1 }
        let request = (previous.metadata?.requestID, current.metadata?.requestID)
        let sameRequest = request.0 == nil || request.1 == nil || request.0 == request.1
        guard previous.tool == current.tool, previous.input == current.input, previous.output == current.output,
              previous.cache == current.cache, previous.total == current.total,
              previous.model.isEmpty || current.model.isEmpty || previous.model == current.model,
              previous.provider == nil || current.provider == nil || previous.provider == current.provider,
              previous.qualifiedModel == nil || current.qualifiedModel == nil
                || previous.qualifiedModel == current.qualifiedModel,
              previous.modelFallback == nil || current.modelFallback == nil
                || previous.modelFallback == current.modelFallback,
              !preciseDates || previous.date == current.date, sameScope, sameDetails, sameRequest else {
            throw LoaderError.message("Data, modelo, escopo ou consumo divergente para a mesma identidade de origem.")
        }
    }

    static func hasMessageIdentity(_ event: TokenEvent) -> Bool {
        guard let session = event.metadata?.sessionID, !session.isEmpty, let identity = event.sourceEventID else {
            return false
        }
        let prefix = session + ":message:"
        return identity.hasPrefix(prefix) && identity.count > prefix.count
    }

    static func rolloutID(_ path: String?) -> String? {
        guard let path else { return nil }
        let file = URL(fileURLWithPath: path)
        let name = file.deletingPathExtension().lastPathComponent
        guard file.pathExtension.lowercased() == "jsonl", name.hasPrefix("rollout-"),
            let id = UUID(uuidString: String(name.suffix(36)))
        else { return nil }
        return id.uuidString.lowercased()
    }

    static func fingerprint(_ event: TokenEvent, normalizedModel: String? = nil) throws -> String {
        guard event.date.timeIntervalSinceReferenceDate.isFinite else {
            throw LoaderError.message("Data invalida na identidade do consumo.")
        }
        var payload = Data()
        payload.reserveCapacity(128)
        let numbers = [
            event.date.timeIntervalSinceReferenceDate.bitPattern,
            UInt64(bitPattern: Int64(event.input)), UInt64(bitPattern: Int64(event.output)),
            UInt64(bitPattern: Int64(event.cache)), UInt64(bitPattern: Int64(event.total))
        ]
        for number in numbers {
            var littleEndian = number.littleEndian
            withUnsafeBytes(of: &littleEndian) { payload.append(contentsOf: $0) }
        }
        for value in [event.tool.rawValue, normalizedModel ?? Aggregation.normalizedModel(event.model)] {
            var length = UInt64(value.utf8.count).littleEndian
            withUnsafeBytes(of: &length) { payload.append(contentsOf: $0) }
            payload.append(contentsOf: value.utf8)
        }
        let digest = SHA256.hash(data: payload)
        var hex: [UInt8] = []
        hex.reserveCapacity(64)
        for byte in digest {
            hex.append(hexDigits[Int(byte >> 4)])
            hex.append(hexDigits[Int(byte & 15)])
        }
        guard let fingerprint = String(bytes: hex, encoding: .utf8) else {
            throw UsageArchive.Failure.invalidEvent
        }
        return fingerprint
    }
}
