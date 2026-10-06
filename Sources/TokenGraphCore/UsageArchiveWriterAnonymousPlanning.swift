import Foundation
import SQLite3

extension UsageArchiveWriter {
    private struct AnonymousScope: Hashable {
        let tool: ToolID
        let fingerprint: String
        let sourcePath: String?
        let sessionID: String?
        let threadID: String?
        let turnID: String?
        let requestID: String?

        init(event: TokenEvent, fingerprint: String, includeSourcePath: Bool) {
            tool = event.tool
            self.fingerprint = fingerprint
            sourcePath = includeSourcePath ? event.metadata?.sourcePath : nil
            sessionID = event.metadata?.sessionID
            threadID = event.metadata?.threadID
            turnID = event.metadata?.turnID
            requestID = event.metadata?.requestID
        }
    }

    struct AnonymousPosition {
        let order: Int64
        let key: String
    }

    struct AnonymousCandidate {
        let identity: EventIdentity
        let event: TokenEvent
        let position: AnonymousPosition
    }

    func planAnonymousEvents() throws {
        guard latest || legacyImport != nil, let current else { return }
        let blocked = try blockedAnonymousKeys()
        var positions: [AnonymousScope: AnonymousPosition] = [:]
        var owners: [String: Int] = [:]
        var assignments: [Int: String] = [:]
        var fingerprints: [Int: String] = [:]
        var matchedFingerprints = Set<String>()
        for (order, event) in snapshot.events.enumerated() where event.sourceEventID == nil {
            try Task.checkCancellation()
            guard ContinuousClock.now < deadline else {
                throw UsageArchive.Failure.sqlite("Tempo limite ao planejar historico anonimo")
            }
            try validate(event)
            let fingerprint = try UsageIdentity.fingerprint(event)
            fingerprints[order] = fingerprint
            let scope = AnonymousScope(
                event: event, fingerprint: fingerprint, includeSourcePath: legacyImport == nil)
            let candidate = try anonymousCandidate(
                event, fingerprint: fingerprint, includeLegacy: true, lowerBound: positions[scope])
            if let candidate {
                positions[scope] = candidate.position
                assignments[order] = candidate.identity.key
                owners[candidate.identity.key] = order
                matchedFingerprints.insert(fingerprint)
            } else if matchedFingerprints.contains(fingerprint) {
                try reassignAnonymousEvent(
                    order, fingerprints: fingerprints, blocked: blocked, assignments: &assignments, owners: &owners)
            }
            let unmatched = assignments[order] == nil
            let key = assignments[order] ?? "\(event.tool.rawValue):hash:\(fingerprint):\(UUID().uuidString)"
            if unmatched { try recordRetiredAnonymousOverlap(event, key: key, fingerprint: fingerprint) }
            assignments[order] = key
            owners[key] = order
            UsageArchive.reset(current)
            UsageArchive.bindText(current, 1, key)
            sqlite3_bind_int(current, 2, event.metadata?.reconciledResidual == true ? 1 : 0)
            try UsageArchive.stepDone(database, current)
        }
        for (order, key) in assignments {
            guard let fingerprint = fingerprints[order] else { throw UsageArchive.Failure.invalidEvent }
            anonymousPlan[order] = EventIdentity(key: key, fingerprint: fingerprint)
        }
    }

    private func blockedAnonymousKeys() throws -> Set<String> {
        let existing = try UsageArchive.prepare(database, "SELECT event_key FROM current_keys")
        defer { sqlite3_finalize(existing) }
        var blocked = Set<String>()
        var result = sqlite3_step(existing)
        while result == SQLITE_ROW {
            try Task.checkCancellation()
            guard let key = UsageArchive.text(existing, 0) else { throw UsageArchive.Failure.invalidEvent }
            blocked.insert(key)
            result = sqlite3_step(existing)
        }
        guard result == SQLITE_DONE else { throw UsageArchive.databaseError(database) }
        return blocked
    }

    private func reassignAnonymousEvent(
        _ order: Int, fingerprints: [Int: String], blocked: Set<String>,
        assignments: inout [Int: String], owners: inout [String: Int]
    ) throws {
        let next: (Int, AnonymousPosition?) throws -> (key: String, cursor: AnonymousPosition)? = { index, after in
            guard let fingerprint = fingerprints[index] else { throw UsageArchive.Failure.invalidEvent }
            var position = after
            while true {
                try Task.checkCancellation()
                guard ContinuousClock.now < self.deadline else {
                    throw UsageArchive.Failure.sqlite("Tempo limite ao conciliar historico anonimo")
                }
                guard let candidate = try self.anonymousCandidate(
                    self.snapshot.events[index], fingerprint: fingerprint, includeLegacy: true,
                    lowerBound: position, allowPlanned: true) else { return nil }
                position = candidate.position
                if !blocked.contains(candidate.identity.key) { return (candidate.identity.key, candidate.position) }
            }
        }
        if let path = try UsageIdentity.reassignAnonymous(
            order, assignments: &assignments, owners: &owners, nextCandidate: next) {
            guard let current else { throw UsageArchive.Failure.invalidEvent }
            for (owner, key) in path {
                try Task.checkCancellation()
                guard ContinuousClock.now < deadline else {
                    throw UsageArchive.Failure.sqlite("Tempo limite ao reservar historico realocado")
                }
                UsageArchive.reset(current)
                UsageArchive.bindText(current, 1, key)
                sqlite3_bind_int(current, 2, snapshot.events[owner].metadata?.reconciledResidual == true ? 1 : 0)
                try UsageArchive.stepDone(database, current)
            }
        }
    }

    private func recordRetiredAnonymousOverlap(_ event: TokenEvent, key: String, fingerprint: String) throws {
        guard event.tool == .devin || event.tool == .minimax, let overlap = retiredSourceOverlap else { return }
        UsageArchive.reset(overlap)
        defer { UsageArchive.reset(overlap) }
        UsageArchive.bindText(overlap, 1, event.tool.rawValue)
        sqlite3_bind_double(overlap, 2, event.date.timeIntervalSince1970)
        UsageArchive.bindText(overlap, 3, fingerprint)
        UsageArchive.bindText(overlap, 4, try event.metadata.map { try UsageArchive.jsonString($0, encoder: encoder) })
        let result = sqlite3_step(overlap)
        guard result == SQLITE_ROW || result == SQLITE_DONE else { throw UsageArchive.databaseError(database) }
        if result == SQLITE_ROW { legacyRetirements.append((key, "unverified-legacy-overlap:" + key)) }
    }

    func anonymousCandidate(
        _ event: TokenEvent, fingerprint: String, identifiedKey: String? = nil, includeLegacy: Bool = false,
        lowerBound: AnonymousPosition? = nil, allowPlanned: Bool = false
    ) throws -> AnonymousCandidate? {
        guard let nativeCandidate else { return nil }
        UsageArchive.reset(nativeCandidate)
        defer { UsageArchive.reset(nativeCandidate) }
        UsageArchive.bindText(nativeCandidate, 1, event.tool.rawValue)
        UsageArchive.bindText(nativeCandidate, 2, fingerprint)
        sqlite3_bind_int(nativeCandidate, 3, includeLegacy ? 1 : 0)
        UsageArchive.bindText(nativeCandidate, 4, identifiedKey)
        sqlite3_bind_int64(nativeCandidate, 5, lowerBound?.order ?? Int64.min)
        UsageArchive.bindText(nativeCandidate, 6, lowerBound?.key ?? "")
        let metadata = try event.metadata.map { try UsageArchive.jsonString($0, encoder: encoder) }
        UsageArchive.bindText(nativeCandidate, 7, metadata)
        UsageArchive.bindText(nativeCandidate, 8, metadata)
        UsageArchive.bindText(nativeCandidate, 9, metadata)
        sqlite3_bind_int(nativeCandidate, 10, legacyImport == nil ? 0 : 1)
        sqlite3_bind_int(nativeCandidate, 11, allowPlanned ? 1 : 0)
        let result = sqlite3_step(nativeCandidate)
        if result == SQLITE_DONE { return nil }
        guard result == SQLITE_ROW else { throw UsageArchive.databaseError(database) }
        guard let key = UsageArchive.text(nativeCandidate, 13) else { throw UsageArchive.Failure.invalidEvent }
        let previous = try UsageArchive.readEvent(nativeCandidate, decoder: decoder)
        let position = AnonymousPosition(order: sqlite3_column_int64(nativeCandidate, 14), key: key)
        return AnonymousCandidate(
            identity: EventIdentity(key: key, fingerprint: fingerprint), event: previous, position: position)
    }
}
