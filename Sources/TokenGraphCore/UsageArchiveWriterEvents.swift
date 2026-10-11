import Foundation
import SQLite3

extension UsageArchiveWriter {
    struct EventIdentity {
        let key: String
        let fingerprint: String
    }
    func appendEvents() throws {
        try planAnonymousEvents()
        var duplicateEvent: OpaquePointer?
        defer { sqlite3_finalize(duplicateEvent) }
        for (order, event) in snapshot.events.enumerated() where !reused.contains(order) {
            try Task.checkCancellation()
            guard ContinuousClock.now < deadline else {
                throw UsageArchive.Failure.timeout("Tempo limite ao gravar historico")
            }
            try validate(event)
            let normalized = normalizedModels[event.model] ?? Aggregation.normalizedModel(event.model)
            normalizedModels[event.model] = normalized
            let planned = anonymousPlan.removeValue(forKey: order)
            let fingerprint = try planned?.fingerprint ?? UsageIdentity.fingerprint(event, normalizedModel: normalized)
            let identifiedKey = event.sourceEventID.map { "\(event.tool.rawValue):id:\($0)" }
            if let key = identifiedKey, let earlier = identities[key], earlier != fingerprint {
                throw UsageArchive.Failure.duplicateIdentity(event.tool)
            }
            if let legacyImport, let identifiedKey,
                try UsageArchive.preserveLegacyConflict(
                    database, path: legacyImport.0,
                    identity: EventIdentity(key: identifiedKey, fingerprint: fingerprint), event: event,
                    encoder: encoder) {
                identities[identifiedKey] = fingerprint
                continue
            }
            if let key = identifiedKey, identities[key] != nil {
                try validateDuplicate(event, key: key, statement: &duplicateEvent)
                try UsageArchive.enrichUnknown(
                    database, statement: enrich, event: event,
                    identity: EventIdentity(key: key, fingerprint: fingerprint), encoder: encoder)
                duplicateIdentities = true
                continue
            }
            guard let key = identifiedKey ?? planned?.key else { throw UsageArchive.Failure.invalidEvent }
            let promoted: TokenEvent?
            if identifiedKey != nil {
                identities[key] = fingerprint
                promoted = try promoteIdentity(event, identity: EventIdentity(key: key, fingerprint: fingerprint))
            } else {
                promoted = nil
            }
            try insertEvent(event, identity: EventIdentity(key: key, fingerprint: fingerprint), order: order)
            if let promoted {
                try UsageArchive.enrichUnknown(
                    database, statement: enrich, event: promoted,
                    identity: EventIdentity(key: key, fingerprint: fingerprint), encoder: encoder)
            }
            try recordEventRelations(event, identity: EventIdentity(key: key, fingerprint: fingerprint))
        }
    }

    func validateDuplicate(_ event: TokenEvent, key: String, statement: inout OpaquePointer?) throws {
        if statement == nil {
            statement = try UsageArchive.prepare(database,
                "SELECT \(UsageArchive.eventColumns) FROM usage_events WHERE event_key=?")
        }
        guard let statement else { throw UsageArchive.Failure.invalidEvent }
        UsageArchive.reset(statement)
        UsageArchive.bindText(statement, 1, key)
        guard sqlite3_step(statement) == SQLITE_ROW else {
            try Task.checkCancellation()
            throw UsageArchive.databaseError(database)
        }
        var previous = try UsageArchive.readEvent(statement, decoder: decoder)
        UsageArchive.reset(statement)
        // O fingerprint ja confirmou aliases normalizados do mesmo modelo.
        previous.model = event.model
        do { try UsageIdentity.validateCopies(previous, event) } catch {
            throw UsageArchive.Failure.duplicateIdentity(event.tool)
        }
    }

    func validate(_ event: TokenEvent) throws {
        try UsageEventValidation.validate(event)
    }

    func promoteIdentity(_ event: TokenEvent, identity: EventIdentity) throws -> TokenEvent? {
        // Mensagens com identidade canonica aposentam copias somente pela prova declarada da fonte.
        if event.tool == .devin || event.tool == .minimax, UsageIdentity.hasMessageIdentity(event) { return nil }
        guard try hasAnonymousCounterpart(event.tool) else { return nil }
        if let coverLegacy, let retireAnonymousLegacy {
            try UsageArchive.coverAnonymousLegacy(
                database, candidate: coverLegacy, retire: retireAnonymousLegacy,
                event: event, identity: identity)
        }
        guard latest,
              let candidate = try anonymousCandidate(
                event, fingerprint: identity.fingerprint, identifiedKey: identity.key)
        else { return nil }
        UsageArchive.reset(promote)
        UsageArchive.bindText(promote, 1, identity.key)
        UsageArchive.bindText(promote, 2, candidate.identity.key)
        try UsageArchive.stepDone(database, promote)
        return candidate.event
    }

    func insertEvent(_ event: TokenEvent, identity: EventIdentity, order: Int) throws {
        let key = identity.key
        let fingerprint = identity.fingerprint
        UsageArchive.reset(insert)
        UsageArchive.bindText(insert, 1, key)
        UsageArchive.bindText(insert, 2, fingerprint)
        sqlite3_bind_double(insert, 3, event.date.timeIntervalSince1970)
        UsageArchive.bindText(insert, 4, event.tool.rawValue)
        UsageArchive.bindText(insert, 5, event.model)
        sqlite3_bind_int64(insert, 6, Int64(event.input))
        sqlite3_bind_int64(insert, 7, Int64(event.output))
        sqlite3_bind_int64(insert, 8, Int64(event.cache))
        sqlite3_bind_int64(insert, 9, Int64(event.total))
        UsageArchive.bindText(insert, 10, event.provider)
        UsageArchive.bindText(insert, 11, event.qualifiedModel)
        if let fallback = event.modelFallback {
            sqlite3_bind_int(insert, 12, fallback ? 1 : 0)
        } else {
            sqlite3_bind_null(insert, 12)
        }
        UsageArchive.bindText(insert, 13, event.sourceEventID)
        UsageArchive.bindText(
            insert, 14, try event.metadata.map { try UsageArchive.jsonString($0, encoder: encoder) })
        UsageArchive.bindText(insert, 15, latest ? generation : "historical")
        sqlite3_bind_int64(insert, 16, orderKeys[order])
        sqlite3_bind_double(insert, 17, event.date.timeIntervalSinceReferenceDate)
        let legacyTag = legacyImport?.0
        UsageArchive.bindText(insert, 18, legacyTag)
        UsageArchive.bindText(
            insert, 19, event.tool == .codex ? UsageIdentity.rolloutID(event.metadata?.sourcePath) : nil)
        sqlite3_bind_int(insert, 20, latest ? 1 : 0)
        try UsageArchive.stepValidatedEvent(database, insert, decoder: decoder)
    }

    func recordEventRelations(_ event: TokenEvent, identity: EventIdentity) throws {
        let key = identity.key
        let fingerprint = identity.fingerprint
        if legacyImport != nil, let scope = UsageIdentity.rolloutID(event.metadata?.sourcePath),
            options.retiredLegacyScopes.contains(scope) || options.unverifiedLegacyScopes.contains(scope) {
            let marker =
                options.unverifiedLegacyScopes.contains(scope)
                ? "unverified-legacy-rollout:" : "legacy-covered-rollout:"
            legacyRetirements.append((key, marker + scope))
        } else if legacyImport != nil, options.unverifiedLegacyFingerprints.contains(fingerprint) {
            legacyRetirements.append((key, "unverified-legacy-overlap:" + fingerprint))
        }
        if !latest {
            try UsageArchive.enrichUnknown(
                database, statement: enrich, event: event, identity: identity, encoder: encoder)
        }
        if let current {
            UsageArchive.reset(current)
            UsageArchive.bindText(current, 1, key)
            sqlite3_bind_int(current, 2, event.metadata?.reconciledResidual == true ? 1 : 0)
            try UsageArchive.stepDone(database, current)
        }
        if latest {
            let canonical = UsageIdentity.hasMessageIdentity(event)
            // Aposentar copias legadas so atinge linhas sem identidade (`source_event_id IS NULL`):
            // ferramenta sem nenhuma delas nao tem o que aposentar, e eram dezenas de milhares de
            // consultas vazias a cada gravacao.
            let legacyFingerprints = try hasAnonymousCounterpart(event.tool)
                ? event.metadata?.supersededLegacyFingerprints ?? [] : []
            for oldFingerprint in legacyFingerprints
            where oldFingerprint != fingerprint || ((event.tool == .devin || event.tool == .minimax) && canonical) {
                if event.tool == .minimax, canonical {
                    guard oldFingerprint == fingerprint, event.metadata?.sourcePath?.isEmpty == false else { continue }
                    for path in Set(event.metadata?.supersededLegacySourcePaths ?? []) where !path.isEmpty {
                        legacyReplacements.append(LegacyReplacement(
                            key: key, tool: event.tool.rawValue, path: path, fingerprint: oldFingerprint,
                            exactSourcePath: true))
                    }
                    continue
                }
                legacyReplacements.append(
                    LegacyReplacement(
                        key: key, tool: event.tool.rawValue, path: event.metadata?.sourcePath,
                        fingerprint: oldFingerprint))
            }
            for replaced in event.metadata?.supersededSourceEventIDs ?? []
            where replaced != event.sourceEventID {
                replacements.append(Replacement(key: key, tool: event.tool.rawValue, replaced: replaced))
            }
        }
    }
}

extension UsageArchiveWriter {
    /// Ferramentas que podem ter linha sem identidade para casar: as que ja tem no banco ou as que
    /// chegam sem identidade neste snapshot. Evento com identidade de outra ferramenta nao tem com
    /// quem casar, e as consultas de cobertura (que exigem `source_event_id IS NULL`) so custavam tempo.
    func prepareAnonymousTools() throws { _ = try hasAnonymousCounterpart(.codex) }

    func hasAnonymousCounterpart(_ tool: ToolID) throws -> Bool {
        if anonymousTools == nil {
            var tools = Set(snapshot.events.lazy.filter { $0.sourceEventID == nil }.map(\.tool))
            let statement = try UsageArchive.prepare(
                database, "SELECT DISTINCT tool FROM usage_events WHERE source_event_id IS NULL")
            defer { sqlite3_finalize(statement) }
            while true {
                let result = sqlite3_step(statement)
                if result == SQLITE_DONE { break }
                guard result == SQLITE_ROW else { throw UsageArchive.databaseError(database) }
                if let text = UsageArchive.text(statement, 0), let tool = ToolID(rawValue: text) { tools.insert(tool) }
            }
            anonymousTools = tools
        }
        return anonymousTools?.contains(tool) ?? true
    }
}
